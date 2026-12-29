# iOS 15.6

Encore Lite is one package. On iOS 15.6, with a RootHide (`iphoneos-arm64e`) jailbreak, it runs alongside the iOS 16 and iOS 17 halves ([TWEAK.md](TWEAK.md)): apps that require iOS 16 to 18 can be downloaded from the App Store, decrypted on the phone, patched as they arrive, and brought up to date with each new version. The phone picks its own part as it runs ([System.h](../tweak/System.h), [Capabilities.h](../tweak/Capabilities.h)):

| | iOS 15.6 | iOS 16 | iOS 17 |
|---|---|---|---|
| what is different | [ios15/system.h](../tweak/ios15/system.h) | [ios16/system.h](../tweak/ios16/system.h) | [ios17/system.h](../tweak/ios17/system.h) |
| what is packed | [ios15/parts.py](../tweak/ios15/parts.py) | [ios16/parts.py](../tweak/ios16/parts.py) | [ios17/parts.py](../tweak/ios17/parts.py) |
| library | one, `shims/` and [older15](../shims/older15) | one, `shims/` | one for each of 17.0 to 17.3: `shims/` and [ios17/compat](../tweak/ios17/compat) |

The hooks and patcher are the same files across all three. The rootful and rootless packages have no iOS 15.6 half and refuse to install on Darwin 21. RootHide's package label is `iphoneos-arm64e`, though an A11 device still runs arm64 code.

It needs ElleKit 1.2 or later, AppSync Unified, `ldid` and `launchctl`. SpringBoard has to be restarted once after AppSync Unified is installed, or it refuses adapted apps because of their signature.

Not enabled on iOS 15.6 yet: the Encore Lite control app (`EncoreLite.app`), `EncoreStore` / decrypt.day downloads, IPA export, and the widget memory helper. `postinst` and `postrm` skip `uicache` and `widget-memory` on Darwin 21, and `encore-widget-memory` exits at once if started there.

## Tested

On an iPhone X with iOS 15.6 (build 19G71, RootHide):

- **App Store and decryption.** `EncoreInstaller` lets the App Store offer and install apps requiring iOS 17 or 18 (verified with Lightroom and another iOS 17/18 app). On-device FairPlay decryption runs through the vendored helper (launch fallback on RootHide, where direct mapping returns `EPERM`), decrypting both frameworks and extensions before rewriting.
- **Patching, launch gating and restore.** `encore-patch auto` adapts newly installed apps and updates patched apps when the package changes; `EncoreLaunch` holds unpatched newer apps with "Is Not Ready Yet" until patching finishes; `encore-patch restore` puts the original files back byte for byte.
- **Apps tried on the phone.**
  - SoundCloud (iOS 18.5): opens, signs in, loads the home screen and plays songs.
  - AIDA64 (iOS 16): opens; Home, Diagnostics, Network, More, display/resolution tests and My Device detail pages work. Its GPS screen waits on its own 25 m indoor accuracy gate rather than on a shim.
  - Amazon 27.21.2 (iOS 16): opens, browses product pages, reaches login and renders the Menu bottom bar.
  - Lightroom (iOS 18, App Store encrypted): downloads, decrypts 18 frameworks and 5 extensions, patches and reaches the login screen. Its `HomeScreenWidgetPhone` widget extension still crashes.
- **Probes and fixtures.** The loader probe ([diagnostics/loader-probe](../diagnostics/loader-probe)) loads `EncoreApps16.dylib` with `RTLD_NOW`; the typed compatibility fixture ([diagnostics/compat-fixture](../diagnostics/compat-fixture)) passes 18/18 Encore bindings across install, update and rollback swaps without touching an unrelated control app.

Not tested: any other chip or device, any other iOS 15 point release, rootful or rootless jailbreaks, TestFlight, the full unified package from `tweak/build.py` (testing used `scripts/build_ios15_test_package.py`), or signing into Lightroom.

That an app opens does not say that all of it works. Known limits and fallbacks:

- Apps that require iOS 26 cannot be decrypted (FairPlay v4/v5 only, as on iOS 16).
- Frameworks absent on iOS 15.6 (`AppIntents`, `Charts`, `CoreTransferable`) are left out of the iOS 15 build profile.
- Several iOS 16+ SwiftUI modifiers are load-safe identity or simplified stand-ins rather than full implementations: shader effects, Search token overloads, `TimeDataSource` timers, `MeshGradient.colorSpace`, `_OverlayPreferenceModifier`, `UIHostingController.sizingOptions`, and the presentation/toolbar/glass modifiers in [Ios15Presentation.swift](../shims/missing/swiftui/Ios15Presentation.swift).
- `WidgetFamily.accessoryCircular` and `accessoryRectangular` map onto `systemSmall` and `systemMedium` ([WidgetFamily.c](../shims/older15/runtime/WidgetFamily.c)).

## What differs from iOS 16

- **Capability gates.** [Capabilities.h](../tweak/Capabilities.h) and [ios15/system.h](../tweak/ios15/system.h) enable patching, automatic patching, launch gating, App Store installer hooks and on-device decryption on 15.6 while keeping store/decrypt.day, export and widget memory off. The minor version (`15.6`, Darwin `21.6.*`) is the gate, not a build-number allowlist.
- **Swift overlays and Foundation seam.** Many symbols that iOS 16 moved into `Foundation.framework`, `CoreData`, `CoreGraphics` and `CloudKit` still live in `/usr/lib/swift/libswift*.dylib` on iOS 15.6. [ios15_foundation.py](../scripts/ios15_foundation.py) routes those at link time, and the rewriter's `--prefer-host` mode routes moved symbols to the host's own overlays before `EncoreApps16` (avoiding recursion in `Array._bridgeToObjectiveC`, which [compat.c](../shims/runtime/compat.c) also resolves from `libswiftFoundation.dylib`).
- **iOS 16 runtime and Foundation backports.** [shims/older15](../shims/older15) supplies what iOS 16 added to the standard library and Foundation: `Swift.Duration`, `Clock` / `ContinuousClock`, minimal `_StringProcessing` (`Regex`, backed by `NSRegularExpression`), `Locale` component types (using `libicucore` for expansion and minimization), `LocalizedStringResource`, `URL` file-path and `DirectoryHint` APIs, `AttributedString` run boundaries and key defaults, `Duration` format styles, `WidgetFamily` accessory fallbacks, and the ARM64 `objc_retain_x*` / `objc_release_x*` / `objc_claimAutoreleasedReturnValue` register thunks ([ObjCRetainThunks.s](../shims/older15/runtime/ObjCRetainThunks.s)).
- **iOS 16+ SwiftUI shims.** [Ios16.swift](../shims/missing/swiftui/Ios16.swift), [Ios16Conditional.swift](../shims/missing/swiftui/Ios16Conditional.swift), [Ios15ToolbarBridge.swift](../shims/missing/swiftui/Ios15ToolbarBridge.swift), [Ios15OverlayPreference.swift](../shims/missing/swiftui/Ios15OverlayPreference.swift), [Ios15GeometryAction.swift](../shims/missing/swiftui/Ios15GeometryAction.swift) and [Ios15Presentation.swift](../shims/missing/swiftui/Ios15Presentation.swift) cover `NavigationStack` / `NavigationPath`, `NavigationSplitView`, `LabeledContent`, `ToolbarPlacement`, `_ConditionalContent: ToolbarContent` forwarding, `UIHostingController.sizingOptions`, `_OverlayPreferenceModifier`, `_GeometryActionModifier`, and presentation/toolbar view modifiers. [forced.txt](../shims/mobile/forced.txt) routes iOS 15.6's private four-parameter `NavigationStack` and `fullScreenCover(item:)` to the compat library.
- **Companion libraries and probe safety.** [ios15/parts.py](../tweak/ios15/parts.py) packages `EncoreApps16.dylib` and the seven companion libraries (`libswiftObservation`, `libswiftSynchronization`, `libswift_errno`, `libswift_stdio`, `libswift_signal`, `ImagePlayground`, `ContactProvider`) under `/usr/lib/encore-lite/15.6/`, built for min iOS 15.6. `encore-patch probe` reads packaged libraries' exports directly from disk instead of calling `dlopen` on them, so re-exports of `EncoreApps16` cannot deadlock the patcher.
- **Device binaries built against iPhoneOS 15.6.** [tweak/build.py](../tweak/build.py) compiles RootHide binaries and [build_decrypt_helper.sh](../scripts/build_decrypt_helper.sh) `--ios15` directly against the iPhoneOS SDK with deployment target 15.6 (rather than Catalyst), so ARC does not reference libobjc register thunks absent on 15.6.
- **Resilient protocol requirements and hooks.** Protocol requirement descriptors added after iOS 15.6 are weak-linked to NULL ([macho.py](../scripts/macho.py)) or exported as absolute NULL ([AttributedStringKeyDescriptors.s](../shims/older15/foundation/AttributedStringKeyDescriptors.s)) so iOS 15's Swift runtime skips them. Extended-existential runtime entry points in [lookup.cpp](../scripts/modern/swiftrt/proto/lookup.cpp) are resolved with `dlsym`. [ElleKit.h](../shims/common/ElleKit.h) checks that `MSHookFunction` lies in an executable Mach-O segment before calling it.

## Building it

Independent checks run from the repository root with Python 3, NumPy and Clang (no Apple SDK needed):

```
clang -Wall -Werror tests/uikit/Eligibility.c -o /tmp/eligibility && /tmp/eligibility
python3 tests/ios15_baseline.py
python3 tests/ios15_cache.py
python3 tests/ios15_selectors.py
python3 tests/ios15_foundation.py
python3 scripts/build_mobile.py --check-inputs
```

On an Apple silicon Mac with Xcode, `ldid`, `ipsw`, Homebrew Opus (`brew install opus`) and Python 3 with NumPy:

```
bash scripts/ios15_baseline.sh 19G71                         extract iOS 15.6 declarations into build/ios15/19G71/tbds
bash scripts/ios15_baseline.sh 20H19                         extract iOS 16.7 declarations used to link the library
python3 scripts/build_lite.py --ios15 --prepared             build build/ios15/19G71/compat/EncoreApps16.dylib (min OS 15.6)
python3 scripts/build_observation.py --ios15                 companion libraries (same --ios15 flag for synchronization,
python3 scripts/build_synchronization.py --ios15               image_playground, contact_provider, and the swift-darwin /
python3 scripts/build_image_playground.py --ios15              swift-signal build.sh scripts)
python3 scripts/build_contact_provider.py --ios15
bash shims/swift-darwin/build.sh build/ios15/19G71/tbds 15.0 build/ios15/19G71/swift-darwin
bash shims/swift-signal/build.sh build/ios15/19G71/tbds 15.0 build/ios15/19G71/swift-signal
python3 scripts/check_lite_ios15.py                          verify min OS 15.6 and zero missing mandatory imports
bash scripts/build_decrypt_helper.sh --ios15                 build build/ios15/19G71/decrypt/ipadecrypt-helper-arm64
```

Then assemble the package and run the Mac-side checks:

```
python3 tweak/build.py                                       unified packages (also needs the iOS 16 and 17 inputs)
python3 scripts/build_ios15_test_package.py                  iOS 15.6-only RootHide test package without iOS 16/17 inputs
python3 tweak/tests/system15.py                              host selection and capability gates
python3 tweak/tests/fixture_waiting.py                       iOS 15.6 launch gating
python3 tweak/tests/firmware.py                              package dependencies and preinst/postinst/postrm scripts
python3 tweak/tests/state.py                                 patcher state and isolation cases
```

Device test apps can be built separately when debugging on a phone: `scripts/build_loader_probe.py` (`EncoreLoaderProbe.ipa`), `scripts/build_compat_fixture.py` (`EncoreCompatFixture.ipa`), `scripts/build_patched_fixture.py` (offline-patched fixture via `scripts/patch_app_ios15.py`), and `scripts/build_fixture_lifecycle.py` (install/update/rollback guards).
