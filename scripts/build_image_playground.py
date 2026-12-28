#!/usr/bin/env python3
"""Build the unsupported-platform ImagePlayground API and an isolated test."""
from hashlib import sha256
from pathlib import Path
import subprocess as sp
import sys
import tempfile

from apple_platform import target_platform
from client_linkage import client_linkage

ROOT = Path(__file__).resolve().parents[1]
IOS15 = '--ios15' in sys.argv[1:]
OUT = ROOT / ('build/ios15/19G71/image-playground' if IOS15 else 'build/image-playground')
LIB = 'ImagePlayground'
INSTALL = f'/System/Library/Frameworks/{LIB}.framework/{LIB}'


def run(*args):
    sp.run(args, check=True)


def build(work):
    sdk = Path(sp.check_output(['xcrun', '--show-sdk-path'], text=True).strip())
    support = sdk / 'System/iOSSupport'
    swift = ['swiftc', '-sdk', sdk, '-F', support / 'System/Library/Frameworks',
             '-I', support / 'usr/include', '-target-cpu', 'apple-a9', '-no-stdlib-rpath',
             '-O', '-whole-module-optimization', '-parse-as-library']
    lib = work / LIB
    if IOS15:
        obj = work / (LIB + '.o')
        run(*swift, '-target', 'arm64-apple-ios16.0-macabi', '-enable-library-evolution',
            '-module-name', LIB, '-emit-module', '-emit-module-path', work / (LIB + '.swiftmodule'),
            '-emit-object', *sorted((ROOT / 'shims/image-playground').glob('*.swift')), '-o', obj)
        import ios15_link
        ios15_link.link(work, lib, [obj], ROOT / 'build/ios15/19G71/tbds', ROOT / 'build/ios15/19G71/compat/EncoreApps16.dylib')
    else:
        run(*swift, '-target', 'arm64-apple-ios16.0-macabi', '-enable-library-evolution',
            '-module-name', LIB, '-emit-module', '-emit-module-path', work / (LIB + '.swiftmodule'),
            '-emit-library', *sorted((ROOT / 'shims/image-playground').glob('*.swift')),
            '-Xlinker', '-headerpad_max_install_names', '-Xlinker', '-install_name',
            '-Xlinker', '@loader_path/' + LIB, '-o', lib)
    test = work / 'playground-client'
    run(*swift, '-target', 'arm64-apple-ios16.0-macabi', '-I', work,
        '-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
        ROOT / 'tests/image-playground/Client.swift', lib, '-o', test)
    run('install_name_tool', '-id', INSTALL, lib)
    if IOS15:
        run('install_name_tool', '-change', '/System/iOSSupport/usr/lib/EncoreApps16.dylib', '/usr/lib/EncoreApps16.dylib', lib)
    for path in [lib, test]:
        if IOS15 and path == lib:
            target_platform(path, device=True, minimum=0x0f0600)
        else:
            target_platform(path, device=True, preserve_minimum=True)
        run('codesign', '-fs', '-', path)
        run('codesign', '--verify', '--strict', path)
    links = client_linkage(test)
    imports = {e['name'] for e in links['entries'] if e['libpath'] == '@loader_path/' + LIB and not e['weak']}
    required = set((ROOT / 'tests/image-playground/required.txt').read_text().split())
    exports = set(sp.check_output(['nm', '-gjU', lib], text=True).split())
    # A client can lower the key path directly to the getter without
    # retaining a separate property descriptor import.
    references = {s for s in required if not s.endswith('vpMV')}
    if not required <= exports or not references <= imports:
        raise ValueError(f'Missing API exports {required - exports}, untested references {references - imports}')
    for path in [lib, test]:
        print(sha256(path.read_bytes()).hexdigest(), path.name)
        path.replace(OUT / path.name)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        build(Path(temp))
