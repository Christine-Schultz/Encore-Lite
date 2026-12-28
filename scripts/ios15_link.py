"""Link iOS 15.6 companion dylibs from Catalyst objects against the iOS 15.6 declarations."""
import subprocess
from pathlib import Path

from ios15_foundation import read_symbols

LIBRARIES = (
    'libSystem.B.dylib.tbd', 'libobjc.A.dylib.tbd', 'libswiftCore.dylib.tbd', 'libswiftDarwin.dylib.tbd',
    'libswiftFoundation.dylib.tbd', 'Foundation.tbd', 'SwiftUI.tbd', 'UIKit.tbd',
    'libswiftObjectiveC.dylib.tbd', 'libswift_Concurrency.dylib.tbd', 'Contacts.tbd', 'CoreGraphics.tbd', 'PencilKit.tbd',
)
FORCE = '__swift_FORCE_LOAD_$_'
ENCORE = '/System/iOSSupport/usr/lib/EncoreApps16.dylib'
REAL_ENCORE = '/usr/lib/EncoreApps16.dylib'


def link(work, output, objects, tbds, compat, libraries=LIBRARIES):
    work, output, tbds = Path(work), Path(output), Path(tbds)
    folder = work / 'ios15-link'
    folder.mkdir(exist_ok=True)
    known, copied = set(), []
    for name in libraries:
        tbd = folder / name
        tbd.write_text((tbds / name).read_text().replace('arm64-ios', 'arm64-maccatalyst'))
        copied.append(tbd)
        known |= read_symbols(tbd)
    undefined = set()
    for obj in objects:
        undefined.update(subprocess.check_output(['nm', '-ju', obj], text=True).split())
    markers, routed = {}, []
    for symbol in sorted(undefined - known):
        if symbol.startswith('_objc_msgSend$'):      # selector stubs synthesized by ld
            continue
        if symbol.startswith(FORCE):
            markers[symbol] = symbol[len(FORCE):]
        else:
            routed.append(symbol)
    if routed:
        exports = set(subprocess.check_output(['nm', '-gjU', compat], text=True).splitlines())
        missing = [symbol for symbol in routed if symbol not in exports]
        if missing:
            raise ValueError('Symbols provided by neither iOS 15.6 nor EncoreApps16: ' + ', '.join(missing))
    stubs = []
    if routed:
        stub = folder / 'EncoreApps16.tbd'
        stub.write_text(
            "--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-maccatalyst ]\n"
            f"install-name: '{ENCORE}'\nexports:\n  - targets: [ arm64-maccatalyst ]\n"
            "    symbols: [ %s ]\n...\n" % ', '.join("'%s'" % s for s in routed))
        stubs.append(stub)
    weak = []
    for symbol, module in sorted(markers.items()):
        stub = folder / ('marker-' + module + '.tbd')
        stub.write_text(
            "--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-maccatalyst ]\n"
            f"install-name: '/usr/lib/swift/lib{module}.dylib'\nexports:\n  - targets: [ arm64-maccatalyst ]\n"
            "    symbols: [ '%s' ]\n...\n" % symbol)
        weak += ['-weak_library', str(stub)]
    version = subprocess.check_output(['xcrun', '--show-sdk-version'], text=True).strip()
    subprocess.run([
        'xcrun', 'ld', '-dylib', '-arch', 'arm64', '-platform_version', 'macCatalyst', '16.0', version,
        '-install_name', '@loader_path/' + output.name, '-headerpad_max_install_names', '-ignore_auto_link',
        '-o', str(output), *[str(o) for o in objects], *[str(p) for p in copied], *weak, *[str(p) for p in stubs],
    ], check=True)
