"""Foundation's durations as text and locales by components (iOS 16), for iOS 15: Apple's open sources of swift-foundation.

They are compiled into one object with Foundation's names. The SDK's Foundation declares the same types, so every mention of one
of them is written with this module's name; the pieces that need Foundation's private number styles are replaced by
shims/older15/foundation16/Support.swift. The ICU functions are the system's (libicucore).
"""
import hashlib
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RELEASE = 'swift-6.4.2-RELEASE'
SOURCES = ROOT / 'build/ios15/src/foundation'
ICU = ROOT / 'build/ios15/src/icu'
SHIMS = ROOT / 'shims/older15/foundation16'
OUTPUT = ROOT / 'build/ios15/foundation16'
MODULE = 'EncoreFoundation16'
FILES = ('FoundationInternationalization/Duration+Utils.swift', 'FoundationInternationalization/Formatting/Duration+Formatting.swift',
         'FoundationInternationalization/Formatting/Duration+TimeFormatStyle.swift',
         'FoundationInternationalization/Formatting/Duration+UnitsFormatStyle.swift',
         'FoundationEssentials/Locale/Locale+Components.swift', 'FoundationEssentials/Locale/Locale+Language.swift',
         'FoundationInternationalization/Locale/Locale+Components_ICU.swift',
         'FoundationInternationalization/ICU/ICU+Foundation.swift', 'FoundationInternationalization/ICU/ICU+Enumeration.swift',
         'FoundationInternationalization/ICU/ICU+Enums.swift')
TYPES = {'Duration': ('UnitsFormatStyle', 'TimeFormatStyle'),
         'Locale': ('Components', 'LanguageCode', 'Script', 'Region', 'Collation', 'Currency', 'NumberingSystem', 'Weekday', 'HourCycle',
                    'MeasurementSystem', 'Subdivision', 'Variant', 'Language', 'IdentifierType')}


def run(*args):
    subprocess.run([str(a) for a in args], check=True)


def fetch():
    for folder, repository, parts in (
            (SOURCES, 'swift-foundation', ['/Sources/FoundationEssentials/Locale/', '/Sources/FoundationEssentials/Formatting/',
                                           '/Sources/FoundationInternationalization/Formatting/', '/Sources/FoundationInternationalization/Locale/',
                                           '/Sources/FoundationInternationalization/ICU/', '/Sources/FoundationInternationalization/Duration+Utils.swift',
                                           '/Sources/FoundationInternationalization/String/', '/LICENSE.md']),
            (ICU, 'swift-foundation-icu', ['/icuSources/include/', '/LICENSE.md'])):
        if not folder.is_dir():
            folder.parent.mkdir(parents=True, exist_ok=True)
            run('git', '-c', 'advice.detachedHead=false', 'clone', '-q', '--depth', '1', '-b', RELEASE, '--filter=blob:none', '--sparse',
                'https://github.com/swiftlang/' + repository, folder)
            run('git', '-C', folder, 'sparse-checkout', 'set', '--no-cone', *parts)


def replaced(text, old, new):
    assert old in text, old
    return text.replace(old, new)


def patched(name):
    text = (SOURCES / 'Sources' / name).read_text()
    text = re.sub(r'#if canImport\(FoundationEssentials\)\s*import FoundationEssentials\s*#endif', 'import Foundation', text)
    if not re.search(r'^import Foundation\b', text, re.M):
        text = 'import Foundation\n' + text
    text = re.sub(r'\bpackage (?=(?:static |mutating |final )*(?:var|let|func|struct|enum|init|extension|class|typealias)\b)', '', text)
    leaf = name.rsplit('/', 1)[-1]
    if leaf == 'Duration+UnitsFormatStyle.swift':
        # The number style: ours says only what a duration needs.
        at = text.index('        func _createNumberFormatStyle(')
        text = text[:at] + ('        func _createNumberFormatStyle(useFractionalLimitsIfAvailable: Bool) -> EncoreNumberStyle {\n'
                            '            EncoreNumberStyle(integers: valueLengthLimits, zeros: zeroValueUnitsDisplay.length,\n'
                            '                              fraction: useFractionalLimitsIfAvailable ? fractionalPartDisplay.minimumLength...max(fractionalPartDisplay.minimumLength, fractionalPartDisplay.maximumLength) : 0...0)\n'
                            '        }\n\n') + text[text.index('        func _formatFields(', at):]
        text = replaced(text, 'var numberFormatStyle: FloatingPointFormatStyle<Double>', 'var numberFormatStyle: EncoreNumberStyle')
        text = replaced(text, 'numberFormatStyle = numberFormatStyle.sign(strategy: .always(includingZero: true))', 'numberFormatStyle.sign = .always')
        text = replaced(text, 'numberFormatStyle = numberFormatStyle.sign(strategy: .never)', 'numberFormatStyle.sign = .never')
        text = text.replace('result._range(of: "{0}", anchored: false, backwards: true)!', 'result.range(of: "{0}", options: .backwards)!')
    if leaf == 'Duration+TimeFormatStyle.swift':
        text = replaced(text, 'let str = String(_utf16: bufferStart, count: Int(len))', 'let str = Optional(String(utf16CodeUnits: bufferStart, count: Int(len)))')
    text = text.replace('AttributeScopes.FoundationAttributes.DurationFieldAttribute', 'EncoreDurationField')
    text = re.sub(r'\.init\(\)\.durationField\((\w+)\)', r'.encoreDuration(\1)', text)
    text = text.replace('attrStr.durationField = durationField', 'attrStr[EncoreDurationField.self] = durationField')
    if leaf == 'ICU+Foundation.swift':
        text = text.replace('String(_utf16: buffer, count: Int(len))', 'String(utf16CodeUnits: buffer.baseAddress!, count: Int(len))')
        text = text.replace('String(_utf16: innerBuffer, count: Int(innerLen))', 'String(utf16CodeUnits: innerBuffer.baseAddress!, count: Int(innerLen))')
        text = text.replace('String(_utf16: ', 'String(encoreUTF16: ')
    if leaf == 'Duration+Formatting.swift':
        text = replaced(text, 'Self.TimeFormatStyle(pattern: .hourMinuteSecond)', 'TimeFormatStyle(pattern: TimeFormatStyle.Pattern.hourMinuteSecond)')
        text = replaced(text, 'TimeInterval(remainder)', 'Double(encoreSeconds: remainder)')
    # Within Locale.Language, Components are the language's; within Locale.LanguageCode, IdentifierType is the code's.
    text = re.sub(r'(?<![\w.:])Language\.Components\b', 'Locale.%s::Language.Components' % MODULE, text)
    if leaf == 'Locale+Components.swift':       # Calendar.Identifier cannot be encoded on iOS 15: Locales.swift does it by name
        text = replaced(text, 'public struct Components : Hashable, Codable, Sendable {', 'public struct Components : Hashable, Sendable {')
    if leaf == 'Locale+Language.swift':
        text = re.sub(r'(?<![\w.:])(?<!struct )Components(?=\()', 'Locale.%s::Language.Components' % MODULE, text)
    if leaf == 'Locale+Components_ICU.swift':
        text = text.replace('components: Components(identifier: identifier)', 'components: Locale.%s::Language.Components(identifier: identifier)' % MODULE)
        text = text.replace('func identifier(_ type: IdentifierType) -> String?', 'func identifier(_ type: Locale.%s::LanguageCode.IdentifierType) -> String?' % MODULE)
    for outer, inner in TYPES.items():
        for t in inner:
            full = '%s.%s::%s' % (outer, MODULE, t)
            text = re.sub(r'\b%s\.%s\b' % (outer, t), full, text)
            # A bare mention, which is not a member, a declaration, a string or a word of a comment.
            text = '\n'.join(line if line.lstrip().startswith('//') else
                             re.sub(r'(?<![\w.:"`])(?<!struct )(?<!enum )(?<!case )%s\b(?!")' % t, full, line) for line in text.split('\n'))
    return text


def prepare(force=False):
    fetch()
    stamp = OUTPUT / 'stamp'
    digest = hashlib.sha256(Path(__file__).read_bytes() + b''.join(p.read_bytes() for p in sorted(SHIMS.glob('*')))).hexdigest()
    if not force and stamp.exists() and stamp.read_text() == digest:
        return
    shutil.rmtree(OUTPUT, ignore_errors=True)
    (OUTPUT / 'src').mkdir(parents=True)
    for name in FILES:
        (OUTPUT / 'src' / name.rsplit('/', 1)[-1]).write_text(patched(name))
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    headers = ICU / 'icuSources/include'
    run('xcrun', 'swiftc', '-sdk', sdk, '-O', '-whole-module-optimization', '-enable-library-evolution', '-parse-as-library',
        '-target-cpu', 'apple-a9', '-target', 'arm64-apple-macosx12.0', '-suppress-warnings', '-Xfrontend', '-disable-availability-checking',
        '-I', headers / '_foundation_unicode', '-Xcc', '-DU_DISABLE_RENAMING=1', '-Xcc', '-I%s' % headers, '-module-name', MODULE,
        '-Xfrontend', '-module-abi-name', '-Xfrontend', 'Foundation', '-emit-object', *sorted((OUTPUT / 'src').glob('*.swift')),
        *sorted(SHIMS.glob('*.swift')), '-o', OUTPUT / 'Foundation16.o')
    stamp.write_text(digest)


def objects():
    prepare()
    return [OUTPUT / 'Foundation16.o']


if __name__ == '__main__':
    prepare(force='--force' in sys.argv)
