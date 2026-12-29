#!/usr/bin/env python3
"""Build the unsupported-platform ContactProvider API and an isolated test."""
from hashlib import sha256
from pathlib import Path
import subprocess as sp
import sys
import tempfile

from apple_platform import target_platform
from client_linkage import client_linkage

ROOT = Path(__file__).resolve().parents[1]
IOS15 = '--ios15' in sys.argv[1:]
OUT = ROOT / ('build/ios15/19G71/contacts' if IOS15 else 'build/contacts')
LIB = 'ContactProvider'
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
            '-emit-object', ROOT / 'shims/contact-provider/Availability.swift', '-o', obj)
        import ios15_link
        ios15_link.link(work, lib, [obj], ROOT / 'build/ios15/19G71/tbds', ROOT / 'build/ios15/19G71/compat/EncoreApps16.dylib')
    else:
        run(*swift, '-target', 'arm64-apple-ios16.0-macabi', '-enable-library-evolution',
            '-module-name', LIB, '-emit-module', '-emit-module-path', work / (LIB + '.swiftmodule'),
            '-emit-library', ROOT / 'shims/contact-provider/Availability.swift',
            '-Xlinker', '-headerpad_max_install_names', '-Xlinker', '-install_name',
            '-Xlinker', '@loader_path/' + LIB, '-o', lib)
    test = work / 'contacts-client'
    run(*swift, '-target', 'arm64-apple-ios18.0-macabi', '-I', work,
        '-Xfrontend', '-disable-concrete-type-metadata-mangled-name-accessors',
        ROOT / 'tests/contact-provider/Client.swift', lib, '-o', test)
    run('install_name_tool', '-id', INSTALL, lib)
    if IOS15:
        run('install_name_tool', '-change', '/System/iOSSupport/usr/lib/EncoreApps16.dylib', '/usr/lib/EncoreApps16.dylib', lib)
    for path in [lib, test]:
        if IOS15 and path == lib:
            target_platform(path, device=True, minimum=0x0f0000)
        else:
            target_platform(path, device=True, preserve_minimum=True)
        run('codesign', '-fs', '-', path)
        run('codesign', '--verify', '--strict', path)
    links = client_linkage(test)
    imports = {e['name'] for e in links['entries'] if e['libpath'] == '@loader_path/' + LIB and not e['weak']}
    if not any('16domainIdentifier' in s for s in imports) or not any('19featureNotAvailable' in s for s in imports):
        raise ValueError(f'Expected both the throwing initializer and the unavailable error: {imports}')
    for path in [lib, test]:
        print(sha256(path.read_bytes()).hexdigest(), path.name)
        path.replace(OUT / path.name)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        build(Path(temp))
