#!/usr/bin/env python3
"""Synthetic tests for the TrollStore pipeline: no device, no macOS, no real IPA.

Run from the repository root:  python3 -m unittest discover -s tests/trollstore -v
"""
import os
import plistlib
import struct
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / 'scripts'))

from scripts.trollstore import analyzer, detector, embedder, macho_info, rewriter, validator  # noqa: E402
from scripts.trollstore.ipa import IPAError, extract_ipa, pack_ipa  # noqa: E402
import macho  # noqa: E402

FOUNDATION = '/System/Library/Frameworks/Foundation.framework/Foundation'


def _align8(data):
    return data + b'\0' * (-len(data) % 8)


def _dylib_cmd(cmd, path):
    enc = path.encode() + b'\0'
    size = (24 + len(enc) + 7) & ~7
    return _align8(struct.pack('<IIIIII', cmd, size, 24, 0, 0, 0) + enc)


def _uleb(value):
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        out.append(byte | (0x80 if value else 0))
        if not value:
            return bytes(out)


def export_trie(names):
    """Minimal dyld export trie for a flat list of symbol names."""
    # Root with one child per name; each child is a terminal node.
    children = b''
    nodes = []
    offset = 0  # placeholder, computed below
    # First pass: sizes. Root = terminal(1) + count(1) + edges.
    edges = []
    for name in names:
        edges.append(name.encode() + b'\0')
    # Child node offsets depend on edge lengths incl. uleb offset; iterate.
    child_offsets = [0] * len(names)
    for _ in range(4):
        root_size = 2 + sum(len(e) + len(_uleb(o)) for e, o in zip(edges, child_offsets))
        pos = root_size
        for i in range(len(names)):
            child_offsets[i] = pos
            pos += 4  # terminal size, flags, address, child count
    root = b'\x00' + bytes([len(names)])
    for edge, child in zip(edges, child_offsets):
        root += edge + _uleb(child)
    trie = bytearray(root)
    for _name in names:
        trie += b'\x02\x00\x00\x00'  # terminal flags/address, no children
    return bytes(trie)


def make_macho(filetype=2, libraries=(FOUNDATION,), imports=(), cryptid=0,
               exports=(), install_name=None, header_pad=0x400):
    """Thin arm64 Mach-O with chained fixups (format 1) and header slack.

    imports: [(library_index_1based, name, weak)]"""
    cmds = b''
    # __TEXT segment with one section at 0x800: header room is 0x800.
    section = struct.pack('<16s16sQQIIIIIIII', b'__text', b'__TEXT',
                          0x100000800, 0x10, 0x800, 0, 0, 0, 0, 0, 0, 0)
    cmds += struct.pack('<II16sQQQQiiII', macho.LC_SEGMENT_64, 72 + 80, b'__TEXT',
                        0x100000000, 0x1000, 0, 0x1000, 7, 5, 1, 0) + section
    # __DATA_CONST with SG_READ_ONLY, cleared by the rewriter.
    cmds += struct.pack('<II16sQQQQiiII', macho.LC_SEGMENT_64, 72, b'__DATA_CONST',
                        0x100001000, 0x1000, 0x1000, 0x1000, 3, 3, 0, 0x10)
    if install_name:
        cmds += _dylib_cmd(0xD, install_name)
    for lib in libraries:
        cmds += _dylib_cmd(macho.LC_LOAD_DYLIB, lib)
    cmds += struct.pack('<IIIIII', 0x2C, 24, 0, 0x1000, cryptid, 0)  # encryption
    cmds += struct.pack('<IIIIII', 0x32, 24, 2, 17 << 16, 17 << 16, 0)  # build version
    fixups_at = header_pad
    symbols = b''
    entries = b''
    for libord, name, weak in imports:
        entries += struct.pack('<I', libord | (weak << 8) | (len(symbols) << 9))
        symbols += name.encode() + b'\0'
    imports_off = 28
    symbols_off = imports_off + len(entries)
    fixups = struct.pack('<7I', 1, 28, imports_off, symbols_off,
                         len(imports), 1, 0) + entries + symbols
    cmds += struct.pack('<IIII', macho.LC_DYLD_CHAINED_FIXUPS, 16, fixups_at, len(fixups))
    trie = export_trie(list(exports)) if exports else b''
    trie_at = fixups_at + len(fixups)
    if trie:
        cmds += struct.pack('<IIII', 0x80000033, 16, trie_at, len(trie))
    ncmds = 0
    off = 0
    while off < len(cmds):
        ncmds += 1
        off += struct.unpack_from('<I', cmds, off + 4)[0]
    header = struct.pack('<IIIIIIII', 0xFEEDFACF, 0x0100000C, 0, filetype,
                         ncmds, len(cmds), 0, 0)
    data = bytearray(0x2000)
    data[:32] = header
    data[32:32 + len(cmds)] = cmds
    data[fixups_at:fixups_at + len(fixups)] = fixups
    if trie:
        data[trie_at:trie_at + len(trie)] = trie
    return bytes(data)


def make_ipa(path, cryptid=0):
    with tempfile.TemporaryDirectory() as tmp:
        app = Path(tmp) / 'Payload' / 'Test.app'
        (app / 'Frameworks' / 'Foo.framework').mkdir(parents=True)
        (app / 'PlugIns' / 'Widget.appex').mkdir(parents=True)
        (app / 'SC_Info').mkdir()
        (app / 'SC_Info' / 'Manifest.plist').write_bytes(b'x')
        info = {'CFBundleIdentifier': 'com.example.test', 'CFBundleExecutable': 'Test',
                'CFBundleName': 'Test', 'MinimumOSVersion': '17.0',
                'CFBundleVersion': '1', 'CFBundleShortVersionString': '1.0'}
        (app / 'Info.plist').write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        main = make_macho(imports=[(1, '_existingFunc', 0), (1, '_missingFunc', 0),
                                   (1, '_unimplementedFunc', 0),
                                   (2, '_unknownFunc', 0)],
                          libraries=(FOUNDATION, '/usr/lib/libUnknown.dylib'),
                          cryptid=cryptid)
        (app / 'Test').write_bytes(main)
        os.chmod(app / 'Test', 0o755)
        foo_info = {'CFBundleIdentifier': 'com.example.test.foo',
                    'CFBundleExecutable': 'Foo', 'MinimumOSVersion': '17.0'}
        (app / 'Frameworks' / 'Foo.framework' / 'Info.plist').write_bytes(plistlib.dumps(foo_info))
        (app / 'Frameworks' / 'Foo.framework' / 'Foo').write_bytes(
            make_macho(filetype=6, imports=[(1, '_missingFunc', 0)]))
        widget_info = {'CFBundleIdentifier': 'com.example.test.widget',
                       'CFBundleExecutable': 'Widget', 'MinimumOSVersion': '17.0',
                       'NSExtension': {'NSExtensionPointIdentifier':
                                       'com.apple.widgetkit-extension'}}
        (app / 'PlugIns' / 'Widget.appex' / 'Info.plist').write_bytes(plistlib.dumps(widget_info))
        (app / 'PlugIns' / 'Widget.appex' / 'Widget').write_bytes(
            make_macho(imports=[(1, '_existingFunc', 0)]))
        pack_ipa(tmp, str(path))
    return path


def make_libraries(path):
    path.mkdir(parents=True, exist_ok=True)
    compat = make_macho(filetype=6, libraries=('/usr/lib/libSystem.B.dylib',),
                        install_name='/usr/lib/EncoreApps16.dylib',
                        exports=('_missingFunc', '_swift_getGenericMetadata',
                                 '_swift_getWitnessTable'))
    (path / 'EncoreApps16.dylib').write_bytes(compat)
    return path / 'EncoreApps16.dylib'


def make_symbol_sources(path):
    catalog = path / 'SDK16.tsv'
    catalog.write_text('%s\t_missingFunc\n' % FOUNDATION)
    tbds = path / 'ios16_tbds'
    tbds.mkdir()
    (tbds / 'Foundation.tbd').write_text('exports: _existingFunc\n')
    (tbds / '_cache_images.txt').write_text(FOUNDATION + '\n')
    return catalog, tbds


class TrollStoreTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.ipa = make_ipa(self.dir / 'Input.ipa')
        self.compat = make_libraries(self.dir / 'libraries')
        self.catalog, self.tbds = make_symbol_sources(self.dir)

    def tearDown(self):
        self.tmp.cleanup()

    def patch(self, ipa=None, output=None, **kwargs):
        kwargs.setdefault('signer_name', 'none')
        return rewriter.patch_ipa(str(ipa or self.ipa),
                                  str(output or self.dir / 'Output.ipa'),
                                  libraries_dir=str(self.dir / 'libraries'),
                                  catalog=str(self.catalog), tbds=str(self.tbds),
                                  **kwargs)

    def test_analyze(self):
        analysis = analyzer.analyze_ipa(str(self.ipa))
        self.assertEqual(analysis['bundle_id'], 'com.example.test')
        self.assertEqual(analysis['minimum_os'], '17.0')
        self.assertEqual(analysis['summary']['macho_count'], 3)
        self.assertEqual(analysis['summary']['encrypted'], [])
        roles = {m['path']: m['role'] for m in analysis['machos']}
        self.assertEqual(roles['Test'], 'main-executable')
        self.assertEqual(roles['PlugIns/Widget.appex/Widget'], 'extension-executable')
        main = next(m for m in analysis['machos'] if m['path'] == 'Test')
        self.assertTrue(main['chained_fixups'])
        self.assertEqual(len(main['imports']), 4)
        self.assertGreater(main['header_slack'], 0)

    def test_detector_categories(self):
        analysis = analyzer.analyze_ipa(str(self.ipa))
        result = detector.detect(analysis, str(self.catalog), str(self.tbds),
                                 str(self.compat))
        summary = result['summary']
        self.assertEqual(summary['available_ios16'], 1)
        self.assertEqual(summary['implemented_by_encore'], 1)
        self.assertEqual(summary['missing_unimplemented'], 1)
        self.assertEqual(summary['unknown'], 1)

    def test_export_trie(self):
        self.assertEqual(macho_info.export_trie_symbols(self.compat.read_bytes()),
                         {'_missingFunc', '_swift_getGenericMetadata',
                          '_swift_getWitnessTable'})

    def test_patch_and_verify(self):
        report = self.patch()
        self.assertEqual(report['embedded'], ['Frameworks/e/EncoreApps16.dylib'])
        self.assertTrue(any('EncoreUIKit16' in w for w in report['warnings']))
        result = validator.verify_ipa(str(self.dir / 'Output.ipa'))
        self.assertTrue(result['ok'], result['checks'])
        analysis = result['analysis']
        self.assertEqual(analysis['minimum_os'], '16.6.1')
        self.assertEqual(analysis['encore_minimum_os'], '17.0')
        main = next(m for m in analysis['machos'] if m['path'] == 'Test')
        loads = [lib['path'] for lib in main['libraries']]
        self.assertIn('@loader_path/Frameworks/e/EncoreApps16.dylib', loads)
        self.assertNotIn('/usr/lib/EncoreApps16.dylib', loads)
        imports = {e['name']: e for e in main['imports']}
        compat_ord = loads.index('@loader_path/Frameworks/e/EncoreApps16.dylib') + 1
        self.assertEqual(imports['_missingFunc']['ordinal'], compat_ord)
        self.assertTrue(imports['_unimplementedFunc']['weak'])
        self.assertFalse(main['data_const_read_only'])
        widget = next(m for m in analysis['machos']
                      if m['path'] == 'PlugIns/Widget.appex/Widget')
        self.assertIn('@loader_path/../../Frameworks/e/EncoreApps16.dylib',
                      [lib['path'] for lib in widget['libraries']])
        with zipfile.ZipFile(self.dir / 'Output.ipa') as z:
            self.assertFalse(any('SC_Info' in n for n in z.namelist()))

    def test_patch_is_idempotent(self):
        self.patch()
        second = self.dir / 'Output2.ipa'
        self.patch(ipa=self.dir / 'Output.ipa', output=second)
        analysis = analyzer.analyze_ipa(str(second))
        for image in analysis['machos']:
            loads = [lib['path'] for lib in image['libraries']
                     if lib['path'] and lib['path'].endswith('/EncoreApps16.dylib')
                     and not lib['id']]
            self.assertLessEqual(len(loads), 1, image['path'])
        self.assertTrue(validator.verify_ipa(str(second))['ok'])

    def test_encrypted_ipa_rejected(self):
        encrypted = make_ipa(self.dir / 'Encrypted.ipa', cryptid=1)
        analysis = analyzer.analyze_ipa(str(encrypted))
        self.assertTrue(analysis['summary']['encrypted'])
        with self.assertRaises(rewriter.PatchError):
            self.patch(ipa=encrypted)

    def test_fat_macho_reported(self):
        fat = struct.pack('>II', 0xCAFEBABE, 1) + struct.pack('>IIIII', 0x0100000C, 0, 48, 100, 0)
        described = macho_info.describe(fat + b'\0' * 100, 'Fat')
        self.assertEqual(described['kind'], 'fat')
        self.assertFalse(described['supported'])

    def test_zip_slip_rejected(self):
        evil = self.dir / 'Evil.ipa'
        with zipfile.ZipFile(evil, 'w') as z:
            z.writestr('../evil', 'x')
            z.writestr('Payload/Test.app/Info.plist', b'x')
        with self.assertRaises(IPAError):
            extract_ipa(str(evil), str(self.dir / 'out'))

    def test_move_libraries_header_room(self):
        data = make_macho(header_pad=0x400)
        moved, names = macho_info.move_libraries(
            data, {FOUNDATION: '@loader_path/Frameworks/e/Foundation'})
        self.assertEqual(names, {FOUNDATION})
        self.assertIn('@loader_path/Frameworks/e/Foundation',
                      [lib['path'] for lib in macho_info.describe(moved)['libraries']])
        with self.assertRaises(ValueError):
            macho_info.move_libraries(data, {FOUNDATION: '@loader_path/' + 'x' * 4096})

    def test_embedded_paths_by_depth(self):
        self.assertEqual(embedder.embedded_paths('Test')[embedder.COMPAT],
                         '@loader_path/Frameworks/e/EncoreApps16.dylib')
        self.assertEqual(
            embedder.embedded_paths('PlugIns/W.appex/W')[embedder.COMPAT],
            '@loader_path/../../Frameworks/e/EncoreApps16.dylib')
        self.assertEqual(
            embedder.embedded_paths('Frameworks/F.framework/F')[embedder.COMPAT],
            '@loader_path/../../Frameworks/e/EncoreApps16.dylib')

    def test_missing_compat_library_is_clear_error(self):
        with self.assertRaises(rewriter.PatchError) as ctx:
            rewriter.patch_ipa(str(self.ipa), str(self.dir / 'O.ipa'),
                               libraries_dir=str(self.dir / 'nope'),
                               catalog=str(self.catalog), tbds=str(self.tbds),
                               signer_name='none')
        self.assertIn('build_lite.py', str(ctx.exception))


if __name__ == '__main__':
    unittest.main()
