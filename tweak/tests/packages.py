#!/usr/bin/env python3
"""The libraries in the finished packages belong together: each one finds what it needs in the EncoreApps16 it is installed with.

0.6.0 had iOS 15's companions beside iOS 16's EncoreApps16 (rootless, RootHide): every app with Synchronization stopped at launch.

  packages.py [PACKAGE ...]       default: the three of the version in package/control
"""
import io
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
TWEAK = HERE.parent
sys.path.insert(0, str(TWEAK))
from ios15 import parts as ios15  # noqa: E402
from ios16 import parts as ios16  # noqa: E402

NAME = 'EncoreApps16.dylib'
COMPANIONS = {p.name for p in ios16.LIBRARIES.values()} - {NAME}


def tool(*command):
    return subprocess.check_output([str(c) for c in command], text=True, stderr=subprocess.DEVNULL)


def unpack(deb, folder):
    data = deb.read_bytes()
    at = data.index(b'data.tar.xz')
    size = int(data[at + 48:at + 58])
    with tarfile.open(fileobj=io.BytesIO(data[at + 60:at + 60 + size]), mode='r:xz') as tar:
        for entry in tar:
            if entry.isfile() and Path(entry.name).name in COMPANIONS | {NAME}:
                out = folder / entry.name.lstrip('./')
                out.parent.mkdir(parents=True, exist_ok=True)
                out.write_bytes(tar.extractfile(entry).read())


def needs(library):
    """Names the library cannot start without that it looks for in EncoreApps16."""
    return {line.split(' external ')[1].split()[0] for line in tool('nm', '-m', library).splitlines()
            if '(from EncoreApps16)' in line and ' weak external ' not in line}


def uuid(library):
    return tool('dwarfdump', '--uuid', library).split()[1]


def check(deb):
    problems, looked = [], 0
    with tempfile.TemporaryDirectory() as t:
        folder = Path(t)
        unpack(deb, folder)
        libraries = [p for p in folder.rglob('*') if p.is_file()]
        for system, sources in (('15', ios15.LIBRARIES.values()), ('16', ios16.LIBRARIES.values())):
            mine = {p.name: p for p in libraries if (p.parent.name == '15') == (system == '15') and not p.parent.name.startswith('17')}
            exports = {line.split()[-1] for line in tool('nm', '-gU', mine[NAME]).splitlines() if line.strip()}
            for source in sources:
                label = '%s: iOS %s: %s' % (deb.name, system, source.name)
                if source.name not in mine:
                    problems.append(label + ' is not in the package')
                    continue
                looked += 1
                if uuid(mine[source.name]) != uuid(source):
                    problems.append(label + ' is not the one built for it')
                missing = needs(mine[source.name]) - exports
                if missing:
                    problems.append('%s needs what EncoreApps16 lacks: %s' % (label, ' '.join(sorted(missing)[:5])))
    return problems, looked


def main():
    version = next(line.split()[1] for line in (TWEAK / 'package/control').read_text().splitlines() if line.startswith('Version:'))
    debs = [Path(p) for p in sys.argv[1:]] or [TWEAK.parent / 'build/tweak' / ('dev.px86.encore-lite_%s_%s.deb' % (version, a))
                                              for a in ('iphoneos-arm', 'iphoneos-arm64', 'iphoneos-arm64e')]
    results = [check(d) for d in debs]
    problems = [p for found, _ in results for p in found]
    print('\n'.join(problems) or 'ok: %d libraries in %d packages' % (sum(n for _, n in results), len(debs)))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
