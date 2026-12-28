# iOS 15.6 development

The first target is iPhone X (arm64) on iOS 15.6, verified on build 19G71.
The runtime gate is the minor version 15.6 (Darwin 21.6.* for
`iphoneos-arm64e`), not a build-number allowlist. RootHide's package label is
`iphoneos-arm64e`; the A11 device still runs arm64 code.

## Independent checks

Run these from the repository root with Python 3, NumPy and Clang.

```sh
mkdir -p build/ios15
clang -Wall -Werror tests/uikit/Eligibility.c -o build/ios15/eligibility
build/ios15/eligibility
python3 tests/ios15_cache.py
python3 tests/ios15_selectors.py
python3 tests/ios15_foundation.py
python3 scripts/build_mobile.py --check-inputs
```

The last command checks that all 30 baseline object inputs have source files
and that the Dispatch module map and header exist. The Lite build uses the
[published sources](https://github.com/px86-dev/Encore-Lite/commit/683f7d25244071bde33cc106e910f774ebb966b1).
Only the legacy local and Modern builds still need private objects.

## macOS checks

With Xcode selected, run `python3 scripts/build_uikit.py --probes` and
`bash tweak/app/build_app.sh` (requires ldid). The plug-in retains the upstream
filename for now. On iOS 15.6 through 15.x it registers missing methods for
third-party apps targeting iOS 16 or later. The orientation fallback requests
a global rotation check because iOS 15 lacks per-controller invalidation.
Use the scoped probes filter for device tests. The iOS 15 probe tests exclusion
by deployment target and the iOS 26 probe tests exclusion by bundle filter.

`bash scripts/ios15_baseline.sh` downloads the 5.78 GB iPhone X restore archive,
checks its SHA-256, and mounts its system volume read-only. Allow space for both
the archive and extracted disk image. Generated declarations go under
`build/ios15/19G71/tbds`, separate from upstream iOS 16 inputs.

## Lite reference build

Use an Apple silicon Mac with Xcode 27, NumPy, and Homebrew Opus.
From a clean checkout, prepare both sets of declarations and build the library.

```sh
bash scripts/ios15_baseline.sh 19G71
bash scripts/ios15_baseline.sh 20H19
python3 scripts/build_lite.py --ios15 --prepared
python3 scripts/check_lite_ios15.py
```

The second command extracts iOS 16.7 declarations from the iPhone X system
cryptex. The library links against those declarations. The report compares
mandatory imports with iOS 15.6 and lists providers it could not check.
This is a lower bound on compatibility gaps. It does not test runtime behavior,
Objective-C selectors, or Swift type layouts.

The private workflow caches generated declarations for each OS separately.
It retains `EncoreApps16.dylib`, `ios15-imports.txt` and
`ios15-foundation-report.txt` as a reference artifact for seven days after a
successful build. The restore images are discarded.

## Unified upstream integration

The iOS 15.6 work now lives beside upstream's iOS 16 and iOS 17 halves on one
branch, based on upstream 0.5.5 (`45d16b3`). `tweak/System.h` registers
`kSystem15` for 15.6 with explicit capability bits. Patching, automatic
patching, launch gating and the App Store installer hooks are enabled on 15.6;
the shared hooks, patcher and control app keep their existing iOS 16/17
behavior.

- `scripts/build_mobile.py --ios15` builds
  `build/ios15/19G71/compat/EncoreApps16.dylib` with min OS 15.6 and
  `--prefer-host` overlay routing. `check_lite_ios15.py` reports zero missing
  mandatory imports and zero absent strong loads; the default iOS 16 build
  still builds unchanged.
- `tweak/ios15/parts.py` packages the 15.6 library and tables under
  `/usr/lib/encore-lite/15.6` and `/usr/share/encore-lite/15.6` for
  `iphoneos-arm64e`. Package firmware metadata accepts 15.6 only on RootHide;
  encrypted input is enabled with the vendored helper in `ios15test42`;
  EncoreStore/decrypt.day downloads, export, control app and widget capacity
  remain disabled until ported. On Darwin 21 the widget helper exits immediately
  (with a non-restarting launchd job), `postinst` loads the patch daemon and
  restarts the installer and App Store services to load `EncoreInstaller`, and
  `postinst`/`postrm` skip `uicache` because there is no control app yet.
  `ios15test41` packages and enables the App Store installer hooks for 15.6.
- On iOS 15.6 there is no allowlist: every third-party app is discovered and
  listed, launch gating holds the fixture and any app that asks for a newer iOS
  until it is patched, and failure reporting covers those apps. Export is
  refused before any mutation. SpringBoard hooks require the exact verified
  encodings (`v@:@@@@@` and `v@:@@@?`).
- `tweak/Capabilities.h` admits all third-party apps on supported systems;
  only `dev.px86.encorecompatpatched` remains specially handled for its forced
  update path. Earlier trial entries (Amazon 27.21.2, GitHub 1.289.0,
  SoundCloud 9.3.0 and AIDA64 1117) are historical and no longer gate
  discovery. AIDA64 preflight
  found a 5.9 MB bundle with no extensions, 3 unencrypted arm64 binaries, and
  bundled `GoogleMobileAds` (older classic-fixup format, left as is) and
  `UserMessagingPlatform` frameworks. Its main binary needed iOS 16 SwiftUI
  shims (`NavigationStack`/`NavigationPath`, `NavigationSplitView`,
  `LabeledContent`, `ToolbarPlacement`, toolbar/navigation modifiers,
  `EnvironmentValues.tint`, `UIViewRepresentable` `sizeThatFits`,
  `ToolbarContent.sharedBackgroundVisibility`, and
  `ToolbarContentBuilder.buildEither`), plus `Locale.measurementSystem` and
  StoreKit `RequestReviewAction`. The `_ConditionalContent: ToolbarContent`
  conformance is compiled from a layout-compatible stand-in
  (`Ios16Conditional.swift`) whose conformance descriptor is renamed to
  SwiftUI's symbol and points at SwiftUI's real `_ConditionalContent` type
  descriptor. iOS 15.6's SwiftUI also exports a private four-generic-parameter
  `NavigationStack` type descriptor and metadata accessor with the same
  symbols as the SDK's two-parameter type; `shims/mobile/forced.txt` routes
  both symbols to the compat library so rewritten apps use the iOS 16 ABI.
  The offline host rewrite reported 294 redirected imports, 3 weak imports
  and 0 stand-ins for AIDA64 (`CGFloat` metadata is supplied by the iOS 15.6
  CoreGraphics overlay re-export; the remaining weak symbols are protocol
  requirement descriptors and `_objc_retain_x11`).
- The Amazon 27.21.2 (`com.amazon.Amazon`, build `910926.0`) trial was
  restored after an earlier unstable attempt: patching its 130 binaries and 7
  unsupported extensions exposed missing Swift/Foundation ABI pieces
  (`Array._bridgeToObjectiveC` recursion, `URL.DirectoryHint`,
  Locale/LocalizedStringResource). Those fixes remain in the shared iOS 15
  library and rewriter. All three saved crash reports from that attempt share
  the same `com.apple.widgetkit.calloutQueue` stack at Amazon `+0x2c8cf8`,
  which dereferences the imported `WidgetFamily.accessoryCircular` case
  value; the next instruction dereferences `accessoryRectangular`. Both were
  originally strong imports that the rewriter weak-linked after the previous
  device import probe showed them unresolved, and the generic missing-data
  fallback excludes Swift symbols. `shims/older15/runtime/WidgetFamily.c` now
  exports both symbols in the iOS 15.6 library and fills them from the native
  `WidgetFamily.systemSmall` and `systemMedium` case words. The iOS 15.6
  library passes `check_lite_ios15.py` with zero missing mandatory imports and
  minos 15.6 (SHA-256
  `2429f8ec64ce4476adcfad6dcbc87ffa0d2d1910dcd75ff544dc2de68651f5ad`,
  18389 exports). The offline host rewrite reports 130 files, 0 sign failures,
  183 Encore-bound imports in Amazon's main executable, and both WidgetKit
  symbols strongly bound to Encore. Test16 allows only the exact Amazon build;
  device validation is still pending, and the seven extensions (four WidgetKit
  extensions plus iOS 16/17 extensions) remain untested.
- `scripts/build_ios15_test_package.py` builds a deterministic minimal RootHide
  test package (`dev.px86.encore-lite` version `0.5.5-ios15test9`) from the
  current patcher, launch hook and iOS 15 library, without needing the missing
  iOS 16/17 build inputs. It is only a device test aid, not the release package.
  Device binaries with `minimum` set (the RootHide package and this builder) are
  compiled directly against the iPhoneOS SDK and deployment target, not the
  Catalyst side; the earlier `0.5.5-ios15test1` build used Catalyst and failed
  to start on 15.6 because it imported `_objc_release_x19`.

Device results with the package built from the rebased tree
(`0.5.5-ios15test2`, `scripts/build_ios15_test_package.py`) on iPhone X iOS 15.6
(19G71):

- The patcher daemon auto-patched the 1.7 (8) fixture: 52 redirected, 0 weak,
  0 stand-ins, embedded `Frameworks/encore-lite/EncoreApps16.dylib`
  (`def29cee...`), PASS 18/18 bindings, installation UUID
  `975ECA99-08E9-4352-94AF-F2FE907B4132`.
- `encore-patch restore` restored the kept original executable byte-for-byte
  (`291dc109...`), removed the embedded library and `_TrollStoreLite`, removed
  the record, set the persistent skip and published the fixture in `left`; the
  unrelated `EncoreProbe15` hash `3e4070c6...` stayed unchanged.
- With the skip and launch state cleared and the fixture pending, opening it
  showed "Is Not Ready Yet" and did not start the app (launch count stayed at
  10, no crash report).
- Reloading the daemon re-patched the fixture (52 redirected, 0 weak,
  0 stand-ins), cleared the pending launch state and recreated `_TrollStoreLite`;
  the next launch started the app (launch count 11) and the control hash stayed
  unchanged.

The earlier temporary package `0.5.4-ios15test2` was built before the 0.5.5
rebase and showed the same fixture behavior; the failures above it came from
the superseded Catalyst-built `0.5.5-ios15test1` package.

The full upstream package build still needs the iOS 17 reference caches and
other optional components (App Store installer/decryption/control app) on its
build host. The fixture-scoped RootHide package is built separately for device
testing.

## Foundation compatibility

`scripts/ios15_foundation.py` builds link-time stubs so Foundation imports are
bound to the library that actually provides them on iOS 15.6: Foundation for
the framework symbols, and `/usr/lib/swift/libswiftFoundation.dylib` for the
666 Swift overlay symbols that the modern SDK links into Foundation.framework.
This removed 666 of the original 785 missing Foundation imports without
changing code.

The genuine iOS 16 Foundation additions are compiled into the seam from
`shims/older15/foundation/`: Locale component types (`Locale.Language`,
`Locale.Region`, `Locale.Weekday` and the other code wrappers),
`LocalizedStringResource`, `AttributedString.AttributeRunBoundaries`,
the three `AttributedStringKey` default properties, and the
`Duration.TimeFormatStyle` / `Duration.UnitsFormatStyle` base types. Locale
identifier expansion/minimization uses ICU through a `libicucore.A.dylib` link
stub in `scripts/ios15_foundation.py`. The filter methods in
`AttributedStringViews.swift` avoid the new key requirements on this host;
`AttributedStringKeyDescriptors.s` exports those requirement descriptors as
NULL so the Swift runtime skips them instead of aborting on descriptors outside
iOS 15.6's protocol requirement array.

`shims/older15/runtime/Duration16.swift` backports `Swift.Duration` with the
upstream layout and Codable format. The extended-existential runtime calls are
avoided (SwiftData opens the backing existential generically; Foundation
descriptions omit the expression on iOS 15; the type-name decoder resolves the
runtime functions with `dlsym`).

`shims/older15/runtime/ObjCRetainThunks.s` supplies the `objc_retain_x*` /
`objc_release_x*` register thunks and `objc_claimAutoreleasedReturnValue` that
Catalyst-built ARC code references but iOS 15.6's libobjc does not export.
CoreData and the CoreGraphics `CGFloat` symbols are routed to
`libswiftCoreData.dylib` and `libswiftCoreGraphics.dylib` by
`scripts/ios15_foundation.py`. `scripts/build_ios16_tbds.py` now also extracts
libSystem, libc++, libobjc and libicucore declarations, and provider lookup
resolves versioned library names and unions duplicate declarations.

The library now has **zero mandatory imports missing from the iOS 15.6
providers**: the last 103 SwiftUI imports were removed by replacing the widget
margin `Layout` with `GeometryReader`, gating iOS 16-only shim sections, and
using iOS 15-safe fallbacks for `ImageRenderer`, `PresentationDetent`,
`NavigationSplitView`, `ControlGroup`, `SpatialTapGesture`, Search tokens,
shared geometry observation, `TextField` axis, `ScrollDismissesKeyboardMode`
and related helpers. Foundation, libswiftCore, CoreData, CoreGraphics, MapKit,
StoreKit, WidgetKit, CoreFoundation and libswift_Concurrency are also at zero.
The iOS 15 build profile gates out AppIntents, Charts, CoreTransferable and
StringProcessing shims and replaces StringProcessing overloads (`contains`,
`replacing`) with iOS 15-safe calls.

New protocol-requirement descriptors and default implementations added after
iOS 15.6 (`EnvironmentKey._valuesEqual`, `ToolbarContent._makeToolbarContent`,
`UIViewRepresentable.sizeThatFits`, `Shape.sizeThatFits` and UIKit's
`UIContentView.supports(_:)`) are weak-linked to NULL in `scripts/macho.py`;
iOS 15's Swift runtime skips NULL resilient witness requirements, while newer
systems bind the real symbols. `EncoreEmptyStateView` implements
`UIContentView.supports(_:)` explicitly, and `Path` boolean operations have
iOS 15 fallbacks instead of calling iOS 16 CoreGraphics overlay symbols. The
built dylib carries `minos 15.6`. `check_lite_ios15.py` now also resolves
ordinal-zero (`this-image`) imports against the dylib's re-exported libraries
and fails on any missing mandatory import, any strong absent load, or a
minimum OS above 15.6.

Known iOS 15 fallbacks: shader effects display their content unchanged, Search
token overloads ignore tokens, `TimeDataSource` timers format once, the
`MeshGradient` `colorSpace` property is omitted while its initializer keeps the
SDK ABI alias, and iOS 16-only SwiftUI initializers/helpers listed above are
absent or simplified. These are load-safe degradations, not verified parity.

## Loader probe app

The `lite` workflow builds `EncoreLoaderProbe.ipa` (and `.app.zip`) with
`scripts/build_loader_probe.py` after linking the library. The app is built for
iOS 15.6, embeds the current `EncoreApps16.dylib`, calls `dlopen(RTLD_NOW)` at
launch, checks representative SwiftUI shim exports and two UIKit shim methods,
shows PASS/FAIL on screen, and presents the system share sheet automatically.
It also writes `Documents/EncoreLoaderProbe.plist` and `.json`.

Install it with TrollStore or AppSync Unified, or unzip the IPA and put
`Payload/EncoreLoaderProbe.app` in `/Applications`, then run `uicache`. On
RootHide, place `_TrollStoreLite` beside the app if the installer did not.
`build/loader-probe/probe-info.txt` records the embedded dylib SHA-256.

## Typed compatibility fixture

`scripts/build_compat_fixture.py` builds
`build/compat-fixture/EncoreCompatFixture.ipa`. The SwiftUI fixture is compiled
with an iOS 16 deployment target and test-only link stubs that bind its shim
imports to the embedded `EncoreApps16.dylib`; other imports link against the
19G71 provider declarations. It exercises `Locale.Region`
equality/hash/Set/Codable, URL `percentEncoded` components, UIKit list
configuration/control/scroll shims, and a SwiftUI `@State` counter, and opens
the system share sheet automatically.

On iPhone X iOS 15.6 (19G71), `EncoreCompatFixture` reported PASS with 18/18
test imports bound to `EncoreApps16.dylib`, all checks passing, and the SwiftUI
counter updating from 0 to 2 while tapping Increment. Three clean cold launches
passed (the second report showed PID 31296, launch 2; a third launch also
worked), completing the typed-app milestone.

The fixture also exposed and fixed two missing shims: the iOS 16 optional
`Font.system(size:weight:design:)` SwiftUI overload and
`UIControl.performPrimaryAction`; `Locale.Region`'s Hashable/Codable
conformances are now exported by the library.

## Offline patcher and patched fixture

`scripts/build_fixture_ordinary.py` builds the fixture as an ordinary,
unencrypted iOS 16 app with no test-only Encore linkage.
`scripts/patch_app_ios15.py` runs `scripts/rewrite_app.py` against the 19G71
provider declarations, preferring iOS 15.6 Swift overlays when they still
export a moved symbol, routing `shims/mobile/forced.txt` wrappers through
`EncoreApps16.dylib`, lowering the Mach-O and Info.plist minimum OS to 15.6,
preserving entitlements with a `codesign` fallback when `ldid` is absent, and
auditing mandatory imports and loads. `scripts/build_patched_fixture.py`
embeds the dylib and packages the patched IPA.

For the ordinary fixture the patcher reroutes 48 imports: 31 bind to
`EncoreApps16.dylib` (including the 18 runtime binding checks, the SwiftUI font
overload, Swift 6 runtime lookup wrappers and ObjC retain/release thunks), 17
bind to `/usr/lib/swift/libswiftFoundation.dylib`, and the build reports 0
mandatory missing imports and 0 absent strong loads. The optional weak
`libswiftSpatial`/`libswiftXPC` loads remain unresolved on 15.6 by design.

The first patched build exposed a watchdog hang (`0x8badf00d`): the NSArray
bridge was routed to Encore on 15.6 and recursed because the original bridge
lives in `libswiftFoundation`, not Foundation.framework. Preferring the iOS
15.6 overlay for moved symbols fixed it; Swift runtime mangled-name wrappers
stay forced to Encore. The rebuilt patched fixture (`Encore Patched Fixture`,
bundle `dev.px86.encorecompatpatched`, version 1.1/2) reported PASS on an
iPhone X with iOS 15.6 (19G71): PID 31462, launch 5, 18/18 bindings to
`EncoreApps16.dylib`, all checks passing, and SwiftUI state reaching 10.
This completes the offline patcher milestone without test-only linkage.

## Fixture lifecycle and jailbreak hook fix

The selector, newer-selector and constant tables were regenerated with the
Xcode 26.5 SDK (the constant generator now builds its reader for the host Mac
architecture), merging the previous Xcode 27 coverage so no newer-SDK entries
were lost.

`scripts/build_fixture_lifecycle.py` builds A (v1.2/3, revision A), B
(v1.3/4, revision B) and R (v1.4/5, revision A) as signed IPAs, retains
immutable originals and manifests, and tests five guards before publishing:
other bundle ID, malformed metadata, encrypted input, already-patched input
and exact original-bundle restoration. The live report now includes revision,
version, build, persistent installation UUID, launch count and PID.

On iPhone X iOS 15.6, normal TrollStore installed A over the previous patched
fixture, then B over A, then R over B without deleting: A reported PASS launch
1, B PASS launch 2 and R PASS launch 3, all with installation UUID
`975ECA99-08E9-4352-94AF-F2FE907B4132`, revision transitions A -> B -> A and
18/18 Encore bindings. The unrelated EncoreProbe15 control kept its hash
`3e4070c6...`, UUID `62E720E2-...`, version 1.0 (2), 52 methods, zero Encore
methods and zero Encore images before and after the swaps.

Jailbroken mode initially crashed fixture A during dyld initializers
(`EXC_BAD_ACCESS`/`SIGBUS` in `MSHookFunction`): the jailbreak's exported
`MSHookFunction` resolved into a non-executable data segment.
`shims/common/ElleKit.h` now validates that the pointer lies in an executable
Mach-O segment before enabling hooks, and the fixed library passed the A/B/R
lifecycle above.

The C++ host patcher (`tweak/build.py --host`) now builds without cache inputs
and was ported with `--prefer-host` and `/usr/lib/` provider coverage; on the
ordinary fixture it matches Python: 234 imports, 52 redirects, 0 weak, the
NSArray bridge on `libswiftFoundation.dylib` and Swift runtime wrappers on
Encore.

## Remaining work

The iOS 15.6 library, shared host selection/capability gates, patcher, RootHide
package layout and SpringBoard launch gating are integrated and accepted on the
fixture with the package built from the rebased tree. `0.5.5-ios15test8` patched AIDA64 (`293 redirected, 3 weak,
0 stand-ins`), but AIDA64 crashed at startup while resolving
`DashboardView.Body`: system SwiftUI 15.6's private four-parameter
`NavigationStack` descriptor won the symbol bind and rejected the app's
two generic arguments. `0.5.5-ios15test9` forces the two `NavigationStack`
symbols to the compat library; install it, restore/recreate AIDA64's patch
record if the daemon keeps the old rewrite, verify the new redirect, and test
launch/navigation/lifecycle/restore.

With test9 installed, AIDA64 launches and its Home, Diagnostics, Network and
More tab roots render, but navigation crashes in `AGGraphGetInputValue` via
`LayoutProxy.layoutComputer.getter` / `StackLayout` while UIKit sizes the
SwiftUI toolbar hosting view inside `_UITAMICAdaptorView`. The crash root
matches the old `_ConditionalContent: ToolbarContent` shim's replacement
`HStack`/`ForEach`/`AnyView` hierarchy. `0.5.5-ios15test10` replaces that
reconstruction with typed forwarding through the boxed content's native
`_makeContent`, using the existing `_GraphValue` projection helper:
`EncoreToolbarItemsContent` holds a boxed `ToolbarContent`, and both the
conditional conformance and `LimitedAvailabilityToolbarContent` forward the
original graph inputs and resolved item list. The bridge file is compiled
into both SwiftUI shim modules for iOS 15 only. Test10 also adds the missing
`_objc_retain_x11` ARC thunk found on AIDA64's interstitial presentation path
(the offline rewrite now redirects 295 imports and binds 119 to Encore).
With test10 installed, AIDA64's Screen Diagnostics sheet appears and Done
dismisses it cleanly, but tapping any display test closes the sheet without
showing the test screen, sometimes crashes, and the resolution test always
crashes. Two test10 crash reports show `AGGraphGetInputValue` /
`LayoutProxy` / `StackLayout` during `UIPresentationController
runTransitionForCurrentState`.

`0.5.5-ios15test11` forces SwiftUI's `fullScreenCover(item:onDismiss:content:)`
function and result-type descriptor to Encore and defers presentation until
no presented view controller is presenting or dismissing, then presents
through the system's `isPresented` overload. The offline AIDA64 rewrite now
redirects 297 imports and binds 121 to Encore, with both `fullScreenCover`
symbols strongly bound to the compat library. The library builds for iOS
15.6 with `check_lite_ios15.py` reporting zero missing mandatory imports and
minos 15.6 (SHA-256 `0a914809e4a5e0f5a2a949000c2638af4169fe3c4d23db7c0567feeb6c2a2c67`,
18387 exports), and the ordinary iOS 16 build also succeeds (SHA-256
`3396a0844857a01779634cda04a112ded44f38f2a83d285d4dd8c30befdf500a`,
21002 exports). On test11, AIDA64's display and resolution tests open, but
every My Device category button pushes a page with only a back button (blank
body), and Diagnostics > GPS stays on "Waiting for GPS" after location access
is allowed. `0.5.5-ios15test12` makes the navigation destination registry an
observable `@StateObject` injected into each navigation stack host, so a pushed
value resolves its registered destination after the stack updates. On test12,
My Device detail pages still render blank and GPS still shows "Waiting for
GPS", while the diagnostic log shows `CLLocationManager` delivering location
updates to `CoreLocationGPSProvider`. On test13, the provider's `onEvent` closure is set
and location updates arrive, but the navigation registry has no registered
destination. `0.5.5-ios15test14` registers destinations while `NavigationStack`
evaluates its root closure, avoiding the custom environment value that
`navigationDestination(for:)` did not receive on iOS 15.6; it also logs
location accuracy/timestamp details for the GPS screen. On test14, the My
Device category pages render their detail rows. The GPS log shows fresh
CoreLocation fixes (for example latitude 31.030, longitude 31.376) with
horizontal accuracy 35-38.3 m, while AIDA64's built-in configuration rejects
fixes above 25 m (`horizontalAccuracyMaximum = 25.0`; its other defaults are
`speedAccuracyMaximum = 2.5` and `sampleAgeMaximum = 5.0`), so the GPS screen
stays waiting on that test device's low-accuracy indoor fixes rather than on
an iOS 15 shim failure. `0.5.5-ios15test15` removes the temporary
diagnostics. The library still passes `check_lite_ios15.py` with zero missing
imports and minos 15.6. AIDA64's display, resolution and My Device category
tests work; GPS stays on its own accuracy gate. `0.5.5-ios15test16` adds the
iOS 15 WidgetKit accessory-family fallbacks and switches the exact trial
allowlist from AIDA64 to Amazon 27.21.2 (`com.amazon.Amazon`, build
`910926.0`). The offline host rewrite confirms both WidgetKit symbols resolve
strongly to Encore. The test16 package is SHA-256
`af468106d4ddd043af5ebb132707580a3b1081e3105238961805738dcac89fd6`.
On the device, Amazon 27.21.2 opens and reaches product pages, but login
crashes with an uncaught `NSUnknownKeyException` from
`-[NSObject setValue:forKey:]`. Its `ExtensionAuthKit` category
`-[UIBarButtonItem(MAPAppearance) ai_disableSharedBackground]` checks
`setHidesSharedBackground:`, then sets `hidesSharedBackground` through KVC.
`UIKitSelectors.m` adds missing UIKit selectors with stand-in setters, but
its `typeEncoding` returned `v@:` for object, integer and BOOL setters instead
of `v@:@`, `v@:q` and `v@:B`; KVC validates the method signature and rejects
the malformed setter. `0.5.5-ios15test17` fixes the shared setter type
encodings for all generated UIKit stand-ins, with regression coverage in
`tests/uikit/SelectorCompletions.m`. The test17 library passes
`check_lite_ios15.py` with zero missing mandatory imports and minos 15.6
(SHA-256 `6f2095e9e8ab78aa9e70137d874fceba2ec79b76b28ddaaf81363337ad8dadcd`,
18389 exports); the test17 package SHA-256 is
`2a96ebd27e5ab2e057aa9678af66af02b01d637a506f39dcf97249d8afd88132`.
A temporary Amazon Menu bottom-tab-bar diagnostic build, `0.5.5-ios15test18`, hooked
UIKit visibility callbacks and wrote `Documents/encore-diag.log` in the
patched app, but its recursive snapshot block crashed at startup
(`Amazon-2026-12-28-121338.ips` / `121340.ips`). `0.5.5-ios15test19` fixes
that recursion and adds screen/flags/hidden probes; its library SHA-256 is
`ad122ced399d56b400cb3a7849d38081b1f4dcd34932e782637e99e772e312fe` and its
package SHA-256 is
`01f99788cfe4751c7dbc0002b53df2e66c47e78626e0ff6ad16e1c29ad79af33`.
The Menu bottom bar appeared normally once on test19; `0.5.5-ios15test20`
removed the diagnostic hooks again and repackaged the clean test17 library.
On the device, test20 showed the Menu bottom bar normally across repeated
opens, so the earlier disappearance was transient or timing-sensitive and no
shared shim change was made for it. The test20 package SHA-256 is
`42998abf32cc1bb23f58fe3d589e084f699c49f617efb00af0db03f7d5357049`.
`0.5.5-ios15test21` packages the first iOS 17/18 API library (20,534 exports)
with package SHA-256
`5b3eebeef08de892f0e5a705d72174b9ab4af80f9ff7c1219e85ac8d00f06a13`; it has
not been installed or validated on the device.
The first iOS 17/18 API porting pass (WP0 and WP2) reconnects the shared
type-name decoder to the iOS 15 library, enables `JobPriority` (reading the
flags byte at offset 8 in the executor job), and enables `EncoreNewer`,
`EncoreSyncEngine`, Accelerate's `$NEWLAPACK` aliases and the `MemoryResource`
shim against the iOS 15.6 declarations. CloudKit Swift overlay symbols are
routed to `libswiftCloudKit.dylib` on iOS 15. The iOS 15.6 library first exported 20,523 symbols (up from 18,389) with
SHA-256 `8940b65781246579be0fdda8cf5032e8013c73f92b2a04fc3c2d028d6de889d9`.
A follow-up enabled SwiftUI's `popoverCore` aliases, `Storefront.currency`
with ICU region lookup (and region-based `Locale.currency` in the Foundation
seam), and HealthKitUI's `healthDataAccessRequest` with an iOS 15
`requestAuthorization` fallback for per-object requests. The library now
exports 20,534 symbols with SHA-256
`26cceb808953e3be7f816cb941a69b610aa805d973a0d0fea42906f393c96a72`;
`check_lite_ios15.py` reports zero missing mandatory imports and minos 15.6.
The ordinary iOS 16 build was re-verified after these changes (SHA-256
`06ea59ca2ee9dd91601bfff41bcfad0c4b5eaf5e341e3592168ce1ef39ad4c36`,
21,002 exports). 875 symbols of the iOS 16 library are still missing from the
iOS 15 build, mostly `AppIntents`, `Charts`, `EncoreIntents`, `SwiftUI` and
`CoreTransferable` APIs whose frameworks are absent on iOS 15.6.

WP1 adds the iOS 15.6 companion libraries under `build/ios15/19G71/`:
`libswiftObservation.dylib` (35 Observation re-exports from EncoreApps16),
`libswiftSynchronization.dylib` (24 mutex and 10 atomic exports; linked to
EncoreApps16 for `Swift.Duration` metadata), `libswift_errno.dylib`,
`libswift_stdio.dylib`, `libswift_signal.dylib`, `ImagePlayground` and
`ContactProvider`. ImagePlayground and ContactProvider route Foundation Swift
overlay symbols to `libswiftFoundation.dylib` and link EncoreApps16 for the
missing libobjc thunks and coroutine frame allocator. All eight libraries
(including EncoreApps16) pass `check_lite_ios15.py` with zero missing
mandatory imports and minos 15.6, and the A9 instruction audit reports no
newer instructions. `split-overlays.txt` is now backed by the shipped split
libraries. `0.5.5-ios15test22` packages all eight libraries under
`/usr/lib/encore-lite/15.6/` with side-by-side `@loader_path` dependencies
and package SHA-256
`e5f24b66c10732974ca2fb5c16db5bb4ee346231cf42b7c204c6949d9f488145`. It was
installed on the device; the Amazon update worker blocked after writing
`findings.tsv`: `probe` dlopen'd a
provided companion library, which loaded EncoreApps16 into the patcher and
deadlocked. The live kernel jetsam limit was 1200 MB (the launchd blueprint
showed 6 MB), so this was not a memory freeze. `0.5.5-ios15test24` makes
`probe` read provided libraries' exports from their files instead of dlopening
them (resolving `@loader_path` re-exports to the packaged EncoreApps16), with
package SHA-256
`880e95e3c966df9827ff791d143a1786dcbc40f25678932caf7df5ea52bc21cb`. A shadow
copy of its patcher ran `probe` against Amazon on the device, completing with
741 findings in under 8 seconds. Test24 was installed and updated Amazon
cleanly (`128 files changed`, status `patched`, no failures); the Amazon 27.21.2
app then worked on device. `0.5.5-ios15test25` adds the GitHub 1.289.0 and
SoundCloud 9.3.0 exact trial builds, with package SHA-256
`7cd1ea079537d7a86018f465d1862fdb11d66e127c0262ce833938e917114e25`; neither
app has been installed or validated on device yet. Both decrypted IPAs were
checked locally: 68 and 73 Mach-O files respectively, none still encrypted.
No device validation of the new APIs or companion libraries has been performed
yet; remaining work is the absent-framework APIs and WP3 offline rewrite audit.

Test40 shimmed iOS 16+ SwiftUI presentation and toolbar view modifiers
(`presentationDetents`, `presentationDragIndicator`, `toolbarRole`,
`scrollIndicators`, `scrollDismissesKeyboard`, `searchToolbarBehavior`,
`underline`, `glassEffect`); SoundCloud 9.3.0 launches, shows its home screen
and plays songs on the device with it. `0.5.5-ios15test41` removes the iOS 15
trial allowlist, makes launch gating and failure reporting app-agnostic, enables
`ELCapInstaller` and packages `EncoreInstaller` for App Store/appstored/installd
compatibility. It also removes the temporary test37 metadata diagnostics from
`shims/runtime/compat.c`. On the device, the App Store offered and installed
Lightroom 27.x, and the patcher then failed on its encrypted
`AdobeCreativeSDKAssetModel` framework because decryption was still disabled.

`0.5.5-ios15test42` enables `ELCapEncrypted` and packages the vendored
ipadecrypt helper built for min iOS 15.6 at `/usr/libexec/encore-lite/decrypt`.
`scripts/build_decrypt_helper.sh --ios15` builds it and
`scripts/build_ios15_test_package.py` runs that build automatically. The helper
links only libSystem and libz and passes the iOS 15.6 import/minos audit.
Device decryption is pending validation.

Later enable and verify the remaining shared package features for 15.6
(control app, EncoreStore/decrypt.day, export and widgets), validate decryption
on the device, and run the full unified package build where the iOS 17
reference inputs are available.
