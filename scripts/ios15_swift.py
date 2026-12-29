"""The parts of Swift 5.7 to 5.9 that iOS 15 lacks, from Apple's open sources: regular expressions (_StringProcessing and
RegexBuilder) and the recognition of characters and words in the standard library.

prepare() fetches and compiles them once, into build/ios15/swift; objects() names the results for the library's link.
"""
import hashlib
import inspect
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RELEASE = 'swift-6.4.2-RELEASE'
COMMIT_URL = 'https://github.com/swiftlang/swift-experimental-string-processing'
SOURCES = ROOT / 'build/ios15/src/regex'
SWIFT = ROOT / 'build/modern/swiftrt/swift-6.4.2'
SHIMS = ROOT / 'shims/older15/runtime'
OUTPUT = ROOT / 'build/ios15/swift'
NAMES = ('RegexParser.o', 'StringProcessing.o', 'RegexBuilder.o', 'RegexData.o', 'Characters.o', 'UnicodeTables.o', 'CharacterNames.o')

HEADER = '''#include <stdint.h>
#include <stdbool.h>
uint8_t _swift_stdlib_getGraphemeBreakProperty(uint32_t scalar);
uint8_t _swift_stdlib_getWordBreakProperty(uint32_t scalar);
_Bool _swift_stdlib_isExtendedPictographic(uint32_t scalar);
_Bool _swift_stdlib_isInCB_Consonant(uint32_t scalar);
'''


def run(*args, **more):
    subprocess.run([str(a) for a in args], check=True, **more)


def between(text, start, end=None):
    """From the line that starts with `start` up to the one that starts with `end`."""
    at = text.index('\n' + start) + 1
    return text[at:text.index('\n' + end, at) + 1 if end else len(text)]


def fetch():
    if not SOURCES.is_dir():
        SOURCES.parent.mkdir(parents=True, exist_ok=True)
        run('git', '-c', 'advice.detachedHead=false', 'clone', '-q', '--depth', '1', '-b', RELEASE, COMMIT_URL, SOURCES)


def characters(work):
    """Unicode._CharacterRecognizer and String._wordIndex(after:), cut out of the standard library."""
    core = SWIFT / 'stdlib/public/core'
    breaks = (core / 'StringGraphemeBreaking.swift').read_text()
    words = (core / 'StringWordBreaking.swift').read_text()
    properties = (core / 'UnicodeBreakProperty.swift').read_text()
    helpers = (core / 'UnicodeHelpers.swift').read_text()
    data = (core / 'UnicodeData.swift').read_text()
    at = data.index('  var _isExtendedPictographic: Bool {')
    pictographic = data[at:data.index('\n  }\n', at) + 5]
    text = ''.join((
        '// Cut out of %s by scripts/ios15_swift.py.\nimport EncoreUnicode\n' % RELEASE,
        properties[properties.index('extension Unicode {'):],
        'extension Unicode.Scalar {\n' + pictographic + '}\n',
        breaks[breaks.index('/// CR and LF are common'):breaks.index('extension _StringGuts {')],
        breaks[breaks.rindex('extension', 0, breaks.index('fileprivate var _isInCBConsonant')):breaks.index('extension _StringGuts {\n  // Returns the stride')],
        between(breaks, 'extension _GraphemeBreakingState {', '// Return true if there is an extended'),
        words[words.index('extension Unicode {'):words.index('extension String {')],
        (SHIMS / 'WordIndex16.swift').read_text()))
    text = re.sub(r'^@available\((?:SwiftStdlib|StdlibDeploymentTarget)[^\n]*\n|^\s+@available\((?:SwiftStdlib|StdlibDeploymentTarget)[^\n]*\n',
                  '', text, flags=re.M)
    # The SDK's own Swift has the same types, closed to everyone; these are ours.
    text = re.sub(r'\bUnicode\.(_CharacterRecognizer|_WordRecognizer|_RandomAccessWordRecognizer)', r'Unicode.EncoreCharacters::\1', text)
    text = text.replace('Range(_uncheckedBounds:', 'Range(uncheckedBounds:')
    text += '\n@inline(__always) private func _internalInvariant(_ condition: @autoclosure () -> Bool, _ message: StaticString = "") {}\n'
    (work / 'Characters.swift').write_text(text)
    module = work / 'unicode'
    module.mkdir(exist_ok=True)
    (module / 'EncoreUnicode.h').write_text(HEADER)
    (module / 'module.modulemap').write_text('module EncoreUnicode {\n  header "EncoreUnicode.h"\n  export *\n}\n')


def compilers():
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    swift = ['xcrun', 'swiftc', '-sdk', sdk, '-O', '-enable-upcoming-feature', 'ConciseMagicFile', '-whole-module-optimization', '-enable-library-evolution', '-parse-as-library',
             '-target-cpu', 'apple-a9', '-target', 'arm64-apple-macosx12.0', '-suppress-warnings', '-I', OUTPUT,
             '-Xfrontend', '-disable-availability-checking', '-Xfrontend', '-disable-autolink-frameworks',
             '-Xfrontend', '-disable-implicit-string-processing-module-import']
    clang = ['xcrun', 'clang', '-isysroot', sdk, '-target', 'arm64-apple-macosx12.0', '-mcpu=apple-a9', '-O2', '-fvisibility=hidden', '-c']
    return swift, clang


def regular_expressions(swift, clang):
    # The C half, with one more function: a character's composed form, which Apple's code asks the iOS 16 standard library for.
    c = OUTPUT / 'cunicode'
    c.mkdir(exist_ok=True)
    header = (SOURCES / 'Sources/_CUnicode/include/UnicodeData.h').read_text()
    (c / 'UnicodeData.h').write_text(header.replace('#endif // SWIFT_STDLIB_SHIMS_UNICODEDATA_H',
                                                    'uint32_t _encore_single_nfc(const uint8_t *utf8, intptr_t count);\n#endif'))
    (c / 'module.modulemap').write_text('module _CUnicode {\n  header "UnicodeData.h"\n  export *\n}\n')
    copy = OUTPUT / 'src'
    shutil.rmtree(copy, ignore_errors=True)
    shutil.copytree(SOURCES / 'Sources', copy, ignore=shutil.ignore_patterns('*.docc', 'RegexBenchmark', 'Exercises', 'RegexTester'))
    composed = copy / '_StringProcessing/Unicode/NFC.swift'
    text = composed.read_text()
    old = ('    var nfcIter = String(self)._nfc.makeIterator()\n'
           '    guard let scalar = nfcIter.next(), nfcIter.next() == nil else { return nil }\n    return scalar')
    assert old in text
    text = text.replace(old, '    var text = String(self)\n'
                             '    return text.withUTF8 { UnicodeScalar(_encore_single_nfc($0.baseAddress, $0.count)) }')
    composed.write_text(text.replace('\nimport Swift\n', '\nimport Swift\ninternal import _CUnicode\n', 1))

    def module(name, folder, *more):
        run(*swift, *more, '-DRESILIENT_LIBRARIES', '-module-name', name, '-emit-module', '-emit-module-path', OUTPUT / (name + '.swiftmodule'),
            '-emit-object', *sorted((copy / folder).rglob('*.swift')), '-o', OUTPUT / (folder.lstrip('_') + '.o'))
    module('_RegexParser', '_RegexParser')
    module('_StringProcessing', '_StringProcessing', '-I', c)
    module('RegexBuilder', 'RegexBuilder')
    for source in ('UnicodeData.c', 'UnicodeScalarProps.c'):
        run(*clang, '-I', c, '-I', copy / '_CUnicode', copy / '_CUnicode' / source, '-o', OUTPUT / (source + '.part'))
    run(*clang, SHIMS / 'SingleNFC.c', '-o', OUTPUT / 'SingleNFC.part')
    run('ld', '-r', '-keep_private_externs', '-arch', 'arm64', *(OUTPUT / n for n in ('UnicodeData.c.part', 'UnicodeScalarProps.c.part', 'SingleNFC.part')),
        '-o', OUTPUT / 'RegexData.o')


def unicode(swift, clang):
    characters(OUTPUT)
    run(*swift, '-module-name', 'EncoreCharacters', '-Xfrontend', '-module-abi-name', '-Xfrontend', 'Swift', '-I', OUTPUT / 'unicode',
        '-emit-object', OUTPUT / 'Characters.swift', '-o', OUTPUT / 'Characters.o')
    # The standard library declares these itself; for a module of the same name they are in an extension, "sE" in a name.
    ours = subprocess.check_output(['nm', '-gjU', str(OUTPUT / 'Characters.o')], text=True).split()
    pairs = [(re.sub(r'^(_\$s(?:s7UnicodeO|SS|Ss))sE', r'\1', n), n) for n in ours if re.match(r'_\$s(?:s7UnicodeO|SS|Ss)sE', n)]
    (OUTPUT / 'names.s').write_text(''.join('.globl %s\n.set %s, %s\n' % (new, new, old) for new, old in pairs))
    run(*clang, OUTPUT / 'names.s', '-o', OUTPUT / 'CharacterNames.o')
    parts = []
    for source in ('UnicodeData', 'UnicodeGrapheme', 'UnicodeWord', 'UnicodeEmoji'):
        parts.append(OUTPUT / (source + '.cpp.part'))
        run('xcrun', 'clang++', '-std=c++17', *clang[2:], '-fno-exceptions', '-fno-rtti', '-DSWIFT_STDLIB_ENABLE_UNICODE_DATA=1',
            '-DswiftCore_EXPORTS', '-I', SWIFT / 'include', '-I', SWIFT / 'stdlib/public/SwiftShims', '-I', SWIFT / 'stdlib/include',
            SWIFT / 'stdlib/public/stubs/Unicode' / (source + '.cpp'), '-o', parts[-1])
    run('ld', '-r', '-keep_private_externs', '-arch', 'arm64', *parts, '-o', OUTPUT / 'UnicodeTables.o')


def prepare(force=False):
    fetch()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for names, sources, build in ((NAMES[:4], [SHIMS / 'SingleNFC.c'], regular_expressions), (NAMES[4:], [SHIMS / 'WordIndex16.swift'], unicode)):
        stamp = OUTPUT / (build.__name__ + '.stamp')
        digest = hashlib.sha256(inspect.getsource(build).encode() + b''.join(p.read_bytes() for p in sources)).hexdigest()
        if force or not stamp.exists() or stamp.read_text() != digest or not all((OUTPUT / n).exists() for n in names):
            build(*compilers())
            stamp.write_text(digest)


def objects():
    prepare()
    return [OUTPUT / name for name in NAMES]


if __name__ == '__main__':
    prepare(force='--force' in sys.argv)
    print(*objects(), sep='\n')
