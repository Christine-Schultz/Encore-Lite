"""Check Foundation provider routing for an iOS 15.6 host."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import ios15_foundation


def stub(path, install_name, symbols):
    path.write_text("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-ios ]\ninstall-name: '%s'\nexports:\n"
                    "  - targets: [ arm64-ios ]\n    symbols: [ %s ]\n...\n"
                    % (install_name, ', '.join("'%s'" % s for s in symbols)))


LIBRARY = Path(__file__).resolve().parents[1] / 'build/ios15/19G71/compat/EncoreApps16.dylib'


class FoundationRoutingTests(unittest.TestCase):
    def test_routes_only_moved_symbols(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            old, new, work = root / 'old', root / 'new', root / 'work'
            old.mkdir()
            new.mkdir()
            stub(old / 'Foundation.tbd', '/System/Library/Frameworks/Foundation.framework/Foundation',
                 ['_old', '_moved'])
            stub(old / 'libswiftFoundation.dylib.tbd', '/usr/lib/swift/libswiftFoundation.dylib',
                 ['_moved', '_swiftonly'])
            stub(old / 'libobjc.A.dylib.tbd', '/usr/lib/libobjc.A.dylib', ['_objc_retain'])
            stub(old / 'CoreData.tbd', '/System/Library/Frameworks/CoreData.framework/CoreData',
                 ['_cd_old'])
            stub(old / 'libswiftCoreData.dylib.tbd', '/usr/lib/swift/libswiftCoreData.dylib',
                 ['_cd_old', '_cd_moved'])
            stub(old / 'libswiftCoreFoundation.dylib.tbd', '/usr/lib/swift/libswiftCoreFoundation.dylib',
                 ['_cf_old'])
            stub(old / 'libswiftCoreGraphics.dylib.tbd', '/usr/lib/swift/libswiftCoreGraphics.dylib',
                 ['_cg_old', '_cg_moved'])
            stub(old / 'CloudKit.tbd', '/System/Library/Frameworks/CloudKit.framework/CloudKit', ['_ck_old'])
            stub(old / 'libswiftCloudKit.dylib.tbd', '/usr/lib/swift/libswiftCloudKit.dylib', ['_ck_moved'])
            stub(new / 'Foundation.tbd', '/System/Library/Frameworks/Foundation.framework/Foundation',
                 ['_old', '_moved', '_newonly', '_objc_retain', '_objc_release_x1'])
            stub(new / 'CoreData.tbd', '/System/Library/Frameworks/CoreData.framework/CoreData',
                 ['_cd_old', '_cd_moved', '_objc_retain'])
            stub(new / 'CloudKit.tbd', '/System/Library/Frameworks/CloudKit.framework/CloudKit',
                 ['_ck_old', '_ck_moved', '_ck_new', '_objc_retain'])
            result = ios15_foundation.prepare_link_stubs(work, old, new)
            self.assertEqual(result['routed'], {'_swiftonly'})
            self.assertEqual(result['routed_coredata'], {'_cd_moved'})
            self.assertEqual(result['routed_cloudkit'], {'_ck_moved'})
            self.assertEqual(result['moved_coregraphics'], {'_cg_old', '_cg_moved'})
            foundation = (result['frameworks'] / 'Foundation.framework/Foundation.tbd').read_text()
            self.assertIn("'_moved'", foundation)
            self.assertIn("'_newonly'", foundation)
            self.assertNotIn("'_swiftonly'", foundation)
            self.assertNotIn("'_objc_retain'", foundation)
            self.assertNotIn("'_objc_release_x1'", foundation)
            coredata = (result['frameworks'] / 'CoreData.framework/CoreData.tbd').read_text()
            self.assertIn("'_cd_old'", coredata)
            self.assertNotIn("'_cd_moved'", coredata)
            self.assertNotIn("'_objc_retain'", coredata)
            overlay = result['overlay'].read_text()
            self.assertIn("'_swiftonly'", overlay)
            self.assertNotIn("'_moved'", overlay)
            self.assertIn("arm64-macos", foundation)
            self.assertIn('/usr/lib/swift/libswiftFoundation.dylib', overlay)
            self.assertIn('/usr/lib/swift/libswiftCoreData.dylib',
                          (result['coredata_overlay']).read_text())
            self.assertIn('/usr/lib/swift/libswiftCloudKit.dylib',
                          (result['cloudkit_overlay']).read_text())
            self.assertIn('_ck_moved', (result['cloudkit_overlay']).read_text())
            cloudkit = (result['frameworks'] / 'CloudKit.framework/CloudKit.tbd').read_text()
            self.assertIn("'_ck_old'", cloudkit)
            self.assertNotIn("'_ck_moved'", cloudkit)
            self.assertIn('/usr/lib/libicucore.A.dylib', (result['libraries'][-1]).read_text())
            icu = [p for p in result['libraries'] if p.name == 'libicucore.A.dylib.tbd'][0].read_text()
            self.assertIn("'_uloc_addLikelySubtags'", icu)
            self.assertIn("'_uloc_getISO3Country'", icu)
            self.assertIn("'_ucurr_forLocale'", icu)
            self.assertIn("'_uloc_minimizeSubtags'", icu)
            self.assertIn("'_uloc_toLanguageTag'", icu)


class UrlTrialTests(unittest.TestCase):
    def test_enum_case_tags_are_not_functions(self):
        import rewrite_app
        self.assertFalse(rewrite_app.plain_function_name(
            '_$s10Foundation3URLV13DirectoryHintO02isC0yA2EmFWC'))
        self.assertTrue(rewrite_app.plain_function_name(
            '_$s10Foundation3URLV13DirectoryHintOMa'))

    def test_url16_symbols_are_exported(self):
        symbols = set((Path(__file__).resolve().parents[1] / 'shims/mobile/foundation.txt').read_text().split())
        for symbol in ('_$s10Foundation3URLV13DirectoryHintOMa',
                       '_$s10Foundation3URLV13DirectoryHintO02isC0yA2EmFWC',
                       '_$s10Foundation3URLV8filePath13directoryHint10relativeToACSS_AC09DirectoryF0OACSgtcfC',
                       '_$s10Foundation3URLV6append10queryItemsySayAA12URLQueryItemVG_tF',
                       '_$s10Foundation3URLV9appending10queryItemsACSayAA12URLQueryItemVG_tF',
                       '_$s10Foundation3URLV9appending9component13directoryHintACx_AC09DirectoryF0OtSyRzlF',
                       '_$s10Foundation3URLV6append4path13directoryHintyx_AC09DirectoryF0OtSyRzlF'):
            self.assertIn(symbol, symbols)

    def test_locale_measurement_symbols_are_exported(self):
        symbols = set((Path(__file__).resolve().parents[1] / 'shims/mobile/foundation.txt').read_text().split())
        for symbol in ('_$s10Foundation6LocaleV17MeasurementSystemV2eeoiySbAE_AEtFZ',
                       '_$s10Foundation6LocaleV17MeasurementSystemV2ukAEvgZ',
                       '_$s10Foundation6LocaleV17MeasurementSystemV2usAEvgZ',
                       '_$s10Foundation6LocaleV17measurementSystemAC011MeasurementD0Vvg'):
            self.assertIn(symbol, symbols)

    @unittest.skipUnless(LIBRARY.is_file(), 'the iOS 15 library is not built')
    def test_the_library_has_what_apps_need_first(self):
        """One name of each part, in the library as it is built: not whether some text is in a source."""
        names = set(subprocess.check_output(['nm', '-gjU', LIBRARY], text=True).split())
        for part, name in {
                'NavigationStack': '_$s7SwiftUI15NavigationStackVMn', 'NavigationSplitView': '_$s7SwiftUI19NavigationSplitViewVMn',
                'conditional toolbar': '_$s7SwiftUI19_ConditionalContentVyxq_GAA07ToolbarD0A2aERzAaER_rlMc',
                'tint': '_$s7SwiftUI17EnvironmentValuesV4tintAA13AnyShapeStyleVSgvg', 'window for a value': '_$s7SwiftUI22PresentedWindowContentVMn',
                'editable list': '_$s7SwiftUI11EditActionsVMn', 'full screen cover for an item': '_$s7SwiftUI4ViewPAAE15fullScreenCover4item9onDismiss7contentQrAA7BindingVyqd__SgG_yycSgqd_0_qd__cts12IdentifiableRd__AaBRd_0_r0_lF',
                'Clock': '_$ss5ClockMp', 'ContinuousClock': '_$ss15ContinuousClockVMn', 'Duration': '_$ss8DurationVMn',
                'retain in another register': '_objc_retain_x11', 'accessory widgets': '_$s9WidgetKit0A6FamilyO17accessoryCircularyA2CmFWC',
                'for 15.0': '_swift_isUniquelyReferenced_nonNull', 'chart marks': '_$s6Charts9PointMarkVAA12ChartContentAAMc'}.items():
            self.assertIn(name, names, part)


if __name__ == '__main__':
    unittest.main()
