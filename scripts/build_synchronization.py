#!/usr/bin/env python3
"""Build the iOS 16 Synchronization library and independent iOS 18 clients."""
from hashlib import sha256
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from apple_platform import target_platform


ROOT = Path(__file__).resolve().parents[1]
IOS15 = '--ios15' in sys.argv[1:]
SOURCES = ROOT / 'shims/synchronization'
TESTS = ROOT / 'tests/synchronization'
OUTPUT = ROOT / ('build/ios15/19G71/synchronization' if IOS15 else 'build/synchronization')
NAME = 'libswiftSynchronization.dylib'
INSTALL = '/usr/lib/swift/' + NAME
CATALYST = '/System/iOSSupport' + INSTALL
MINIMUM = 0x0f0600 if IOS15 else None


def read(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True)


def validate(path, expected, minimum=None):
    target_platform(path, device=True, preserve_minimum=minimum is None, minimum=minimum)
    run('codesign', '-f', '-s', '-', path)
    run('codesign', '--verify', '--strict', path)
    deps = [line.strip().split()[0] for line in read('otool', '-L', path).splitlines()[1:]]
    if deps[0] != expected or any('/iOSSupport/' in dep for dep in deps):
        raise ValueError(f'Unexpected dependencies for {path}: {deps}')
    if path.name == NAME:
        # iOS 15.6's libswiftCore lacks Swift.Duration, which the Duration conformance needs; EncoreApps16 supplies it there.
        expected_deps = {'/usr/lib/libSystem.B.dylib', '/usr/lib/swift/libswiftCore.dylib',
                         '/usr/lib/swift/libswiftDarwin.dylib'}
        if IOS15:
            expected_deps.add('/usr/lib/EncoreApps16.dylib')
        if set(deps[1:]) != expected_deps:
            raise ValueError(deps)
        exports = set(read('nm', '-gjU', path).splitlines())
        for group in ('mutex', 'atomic'):
            required = set((SOURCES / f'{group}-exports.txt').read_text().splitlines())
            if required - exports:
                raise ValueError(f'Missing {group} symbols: {sorted(required - exports)}')
            print(f'{group} exports verified: {len(required)} of {len(required)}')


def build(work):
    sdk = read('xcrun', '--show-sdk-path')
    swift = ['swiftc', '-sdk', sdk, '-target-cpu', 'apple-a9', '-no-stdlib-rpath']
    compile_flags = ['-O', '-whole-module-optimization', '-parse-as-library', '-emit-object']
    lib_flags = [*swift, '-target', 'arm64-apple-ios16.0-macabi', '-module-name', 'Synchronization']
    test_flags = [*swift, '-target', 'arm64-apple-ios18.0-macabi']
    lib = work / NAME
    run(*lib_flags, *compile_flags, '-enable-library-evolution', '-enable-experimental-feature',
        'StaticExclusiveOnly', '-enable-experimental-feature', 'RawLayout', '-enable-experimental-feature', 'BuiltinModule',
        *sorted(SOURCES.glob('*.swift')), ROOT / 'shims/missing/runtime/AtomicInt.swift', '-o', work / 'lib.o')
    if IOS15:
        tbds = Path(os.environ.get('ENCORE_IOS15_TBDS', str(ROOT / 'build/ios15/19G71/tbds')))
        def catalyst_tbd(source, name):
            path = work / name
            path.write_text(source.read_text().replace('arm64-ios', 'arm64-maccatalyst'))
            return path
        stub = work / 'EncoreApps16.tbd'
        stub.write_text("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-maccatalyst ]\n"
                        "install-name: '/System/iOSSupport/usr/lib/EncoreApps16.dylib'\nexports:\n  - targets: [ arm64-maccatalyst ]\n"
                        "    symbols: [ '_$ss8DurationVMn' ]\n...\n")
        # iOS 15.6's libswiftDarwin does not declare Swift's autolink force-load marker; the reference stays weak.
        darwin = work / 'libswiftDarwin.tbd'
        darwin.write_text("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-maccatalyst ]\n"
                          "install-name: '/usr/lib/swift/libswiftDarwin.dylib'\nexports:\n  - targets: [ arm64-maccatalyst ]\n"
                          "    symbols: [ '__swift_FORCE_LOAD_$_swift_Builtin_float' ]\n...\n")
        system = catalyst_tbd(tbds / 'libSystem.B.dylib.tbd', 'libSystem.B.dylib.tbd')
        core = catalyst_tbd(tbds / 'libswiftCore.dylib.tbd', 'libswiftCore.dylib.tbd')
        run('xcrun', 'ld', '-dylib', '-arch', 'arm64', '-platform_version', 'macCatalyst', '16.0',
            read('xcrun', '--show-sdk-version'), '-install_name', CATALYST, '-ignore_auto_link', '-o', lib,
            work / 'lib.o', system, core, '-weak_library', darwin, stub)
    else:
        run(*lib_flags, '-emit-library', work / 'lib.o', '-Xlinker', '-install_name',
            '-Xlinker', CATALYST, '-o', lib)
    # Use only the SDK module to compile this client. The A11 lacks LDAPR.
    run(*test_flags, *compile_flags, '-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
        TESTS / 'Client.swift', '-o', work / 'client.o')
    run('clang', '-isysroot', sdk, '-target', 'arm64-apple-ios18.0-macabi', '-mcpu=apple-a9',
        '-Wall', '-Werror', '-O2', '-c', TESTS / 'Runner.c', '-o', work / 'runner.o')
    test = work / 'test-sync'
    run(*test_flags, work / 'client.o', work / 'runner.o', lib, '-o', test)
    # Only the test clients differ. Both exercise identical library bytes.
    deployed = work / 'test-installed'
    shutil.copy2(test, deployed)
    for path, dest in [(test, '@loader_path/' + NAME), (deployed, INSTALL)]:
        run('install_name_tool', '-change', CATALYST, dest, path)
        validate(path, dest)
    if IOS15:
        run('install_name_tool', '-change', '/System/iOSSupport/usr/lib/EncoreApps16.dylib',
            '/usr/lib/EncoreApps16.dylib', lib)
    run('install_name_tool', '-id', INSTALL, lib)
    validate(lib, INSTALL, MINIMUM)
    for path in (lib, test, deployed):
        print(sha256(path.read_bytes()).hexdigest(), path.name)
        path.replace(OUTPUT / path.name)


if __name__ == '__main__':
    OUTPUT.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT) as folder:
        build(Path(folder))
