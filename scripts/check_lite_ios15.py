"""Audit the iOS 15.6 reference library and companion libraries for missing imports and loads."""
from collections import Counter
from pathlib import Path
import re
import struct
import subprocess

from build_local_compat import ROOT, absent_imports, provider_declaration
from macho import lib_leaf

BUILD = ROOT / 'build/ios15/19G71'
out = BUILD / 'compat'
folder = BUILD / 'tbds'
if not (folder / 'SwiftUI.tbd').is_file():
    raise SystemExit('Missing iOS 15.6 declarations')
MAIN = out / 'EncoreApps16.dylib'
COMPANIONS = [
    BUILD / 'observation/libswiftObservation.dylib',
    BUILD / 'synchronization/libswiftSynchronization.dylib',
    BUILD / 'swift-darwin/libswift_errno.dylib',
    BUILD / 'swift-darwin/libswift_stdio.dylib',
    BUILD / 'swift-signal/libswift_signal.dylib',
    BUILD / 'image-playground/ImagePlayground',
    BUILD / 'contacts/ContactProvider',
]


def audit(path):
    listing = subprocess.check_output(['nm', '-m', path], text=True)
    missing = sorted(absent_imports(listing, folder, binary=path))
    providers = set(re.findall(r'\(undefined\) external \S+ \(from ([^)]*)\)', listing))
    unknown = sorted(lib for lib in providers if provider_declaration(folder, lib) is None)
    counts = Counter(line.rsplit(' ', 1)[1] for line in missing)
    summary = [f'{len(missing)} mandatory imports missing from known iOS 15.6 providers',
               *[f'{provider} {count}' for provider, count in counts.most_common()],
               'Providers without declarations (unchecked): ' + ', '.join(unknown)]

    # Every strong dependency must exist on iOS 15.6 or dyld rejects the dylib before binding symbols.
    data = path.read_bytes()
    ncmds = struct.unpack_from('<I', data, 16)[0]
    offset, absent_loads, minos = 32, [], None
    for _ in range(ncmds):
        command, size = struct.unpack_from('<II', data, offset)
        if command == 0x32:  # LC_BUILD_VERSION
            minos, = struct.unpack_from('<I', data, offset + 12)
        if command in (0xC, 0x8000001F, 0x80000023):  # load, re-export, upward; weak loads are optional
            start = offset + struct.unpack_from('<I', data, offset + 8)[0]
            library = data[start:data.index(b'\0', start)].decode()
            leaf = lib_leaf(library)
            if leaf not in ('EncoreApps16', Path(path).name) and provider_declaration(folder, leaf) is None:
                absent_loads.append(library)
        offset += size
    summary.append('Minimum OS: ' + (('%d.%d' % (minos >> 16, minos >> 8 & 0xff)) if minos is not None else 'missing'))
    summary.append('Strong loads absent from iOS 15.6: ' + (', '.join(absent_loads) or 'none'))
    return summary, missing, absent_loads, minos


def check(path, allow_missing=False):
    if not path.is_file():
        if allow_missing:
            return None
        raise SystemExit('Missing iOS 15.6 library: ' + str(path))
    summary, missing, absent_loads, minos = audit(path)
    print(path.relative_to(ROOT))
    print('\n'.join(summary))
    if absent_loads:
        raise SystemExit('Strong load commands absent from iOS 15.6 in %s: %s' % (path.name, ', '.join(absent_loads)))
    if minos is None or minos > 0x0f0600:
        raise SystemExit('Minimum OS is above iOS 15.6 in ' + path.name)
    if missing:
        raise SystemExit(f'{len(missing)} mandatory imports missing from iOS 15.6 in {path.name}: ' + ', '.join(missing))
    return summary, missing


main = check(MAIN)
(out / 'ios15-imports.txt').write_text('\n'.join(main[0] + [''] + main[1]) + '\n')
companion_lines = []
for path in COMPANIONS:
    result = check(path)
    companion_lines += [str(path.relative_to(ROOT))] + result[0] + [''] + result[1] + ['']
(BUILD / 'companion-imports.txt').write_text('\n'.join(companion_lines) + '\n')
