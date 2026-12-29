#!/usr/bin/env python3
"""Both rewriters rename the same imports, and EncoreApps16 has every name they are renamed to. A missing one is NULL in every app that uses
it, and nothing else notices. Needs the library (scripts/build_mobile.py)."""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
import rewrite_app  # noqa: E402

ELSEWHERE = {'_encore_availability_check'}      # only in EncoreModern16
IOS15 = {'_$encoreSupportedFamilies'}           # only in the library for iOS 15, which only the patcher on the phone uses


def main():
    source = (ROOT / 'tweak/patcher/rewrite.cpp').read_text()
    table = source[source.index('kRenamed = {'):]
    native = dict(re.findall(r'\{"([^"]+)",\s*"([^"]+)"\}', table[:table.index('\n};')]))
    both = {old: new for old, new in native.items() if new not in IOS15}
    assert both == rewrite_app.RENAMED_IMPORTS, set(both.items()) ^ set(rewrite_app.RENAMED_IMPORTS.items())
    names = lambda library: set(subprocess.check_output(['nm', '-gjU', ROOT / library], text=True).split())
    missing = set(both.values()) - names('build/mobile/EncoreApps16.dylib') - ELSEWHERE
    ios15 = ROOT / 'build/ios15/19G71/compat/EncoreApps16.dylib'
    if ios15.is_file():
        missing |= set(native.values()) - names(ios15) - ELSEWHERE
    assert not missing, 'EncoreApps16 lacks ' + ', '.join(sorted(missing))
    print(f'{len(native)} renamed imports, all in EncoreApps16')


if __name__ == '__main__':
    main()
