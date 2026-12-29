# Encore-Lite TrollStore Edition — progress

Updated: 2026-12-29. Base commit: `299a9d6605dbff9cf04c24a26c7b33092bcaa374`
(main, 0.5.7; originally audited at 45d16b3 / 0.5.5, rebased 2026-12-29,
synthetic tests re-run OK). Working branch: `trollstore-edition`, pushed to
the user's fork `Christine-Schultz/Encore-Lite`.
Development environment used so far: Linux x86_64, Python 3.12, NumPy 1.26.4.
No macOS, no Xcode, no iOS 16 dyld shared cache, no iOS device, no
`codesign`/`ldid` in this environment.

## Phase status

| Phase | Status |
|---|---|
| 0 Source audit + plan | Done: `docs/TROLLSTORE-IMPLEMENTATION-PLAN.md` |
| 1 Build EncoreApps16 | Done on user's Apple Silicon Mac (macOS 27.3.1) 2026-12-29: EncoreApps16.dylib arm64 14 MB, 2064 iOS 16 .tbd stubs, pipeline tests OK on Mac; SDK16.tsv, _cache_images.txt and the other provided libraries were not in that handoff — mac_collect.sh now builds/collects them, re-run pending |
| 2 IPA Analyzer | Real IPA analyzed 2026-12-29: com.facebook.hatch v21.0, MinimumOS 18.0, decrypted, 9 Mach-O (2 Watch fat, dropped), 10430 system imports: 8147 available on iOS 16, 799 implemented by EncoreApps16, 314 missing/unimplemented, 1163 unknown |
| 3 Missing-API detection (static) | Implemented + synthetic tests pass; real catalog/.tbd + real IPA NOT VERIFIED |
| 4 TrollStore IPA rewriter | Real IPA patched 2026-12-29: 7 Mach-O rewritten, 5 libraries embedded in Frameworks/e, MinimumOS 18.0 -> 16.6.1, structural verify OK; output unsigned (Linux, no codesign/ldid); libswiftObservation/errno/stdio/signal shims rebuilt locally with ld64.lld as re-export dylibs (Mac build of Observation failed on missing libSystem.B.dylib.tbd); unknown extension point com.apple.contact.provider.extension kept with warning |
| 5 TrollStore signing/install | Install VERIFIED on iPhone 12 Pro iOS 16.6.1 via TrollStore 2026-12-29 (unsigned output accepted); first launch crashed in dyld: Symbol not found __ZNSt13exception_ptr31__from_native_exception_pointerEPv (libc++.1.dylib has no iOS 16 .tbd, so it was classified unknown and not redirected although EncoreApps16 implements it). Detector/rewriter now force-redirect every compat-implemented symbol; re-patched output passed dyld, then crashed in app code (objc_retain SIGSEGV, FXAccessLibrary queue); proper Mac-built Observation/errno/stdio/signal shims did not change it. Upstream docs/RUNTIME.md states the Muse app (com.facebook.hatch) requires tweak-injection hooks for Swift runtime repairs and crashes at random places without them, so this app is not a valid hookless TrollStore test; launch verification needs a different app |
| 6 Real app on iOS 16.6.1 | NOT VERIFIED — no device |
| 7 Docs + CLI + tests | Docs and CLI done; device sections pending phase 5/6 |

## What was added

- `scripts/trollstore/` — `__init__.py`, `cli.py`, `ipa.py`, `analyzer.py`,
  `detector.py`, `rewriter.py`, `embedder.py`, `signer.py`, `validator.py`,
  `report.py`, `macho_info.py`. No existing core file was modified:
  `scripts/rewrite_app.py`, `scripts/macho.py`, `shims/`, `tweak/` unchanged.
- `tests/trollstore/test_trollstore.py` — 11 synthetic tests.
- `docs/TROLLSTORE.md`, `docs/TROLLSTORE-IMPLEMENTATION-PLAN.md`, this file.

Design in one line: rewrite each Mach-O with the existing core using the
canonical `/usr/lib/EncoreApps16.dylib` path, then relocate the provided
libraries into `Frameworks/e` with a Python port of the tweak export path's
`encore_move_libraries` / `encore_redirect_runtime` / `plainSigning`.

## Commands actually run and results

```sh
git clone --depth 1 https://github.com/px86-dev/Encore-Lite.git   # main @ 45d16b3
git checkout -b trollstore-edition
python3 -m unittest discover -s tests/trollstore -v               # 11 tests, OK
python3 -m compileall -q scripts/trollstore tests/trollstore      # OK
python3 -m scripts.trollstore.cli analyze --ipa <synthetic> ...   # rc=0, counts as expected
python3 -m scripts.trollstore.cli patch   --ipa <synthetic> --signer none ...  # rc=0
python3 -m scripts.trollstore.cli verify  --ipa <patched>         # rc=0 structural OK,
                                                                  # unsigned warning (no signer here)
```

Synthetic fixture: main executable + framework + widget extension, imports
covering available / implemented / unimplemented / unknown. Verified in the
output IPA: `_missingFunc` ordinal redirected to the embedded compat
library, `_unimplementedFunc` weak-linked, `__DATA_CONST` SG_READ_ONLY
cleared, per-depth `@loader_path/.../Frameworks/e/EncoreApps16.dylib`,
`MinimumOSVersion` 17.0 → 16.6.1 with `EncoreMinimumOSVersion` preserved,
`SC_Info` removed, re-patching idempotent, encrypted IPA rejected, FAT
reported, zip-slip rejected.

Original repository tests were not run: they need macOS/device/package
inputs (`tweak/tests/run_all.py`, `tests/mobile`, …). Regression status:
NOT VERIFIED, mitigated by not modifying any existing file.

## Problems found during implementation

- The repository already had an exported-IPA path in the tweak; the plan
  reuses its layout/signing decisions instead of inventing `@rpath` embedding.
- Export-trie parsing replaces `nm` so detection works off macOS.
- Classic-fixup images that load nothing provided/absent are left with a
  warning; others fail the patch by name (`--allow-skipped` overrides).

## Next steps (on the Apple Silicon Mac, then device)

```sh
# 0. No iOS 16 dyld cache yet? Fetch the upstream one (iPhone X, 16.7.16
#    20H392, arm64) from Apple's IPSW into build/ios16-cache/:
brew install blacktop/tap/ipsw
sh scripts/trollstore/fetch_ios16_cache.sh
# 1. Build the compat library (needs iOS 16 dyld cache + numbered subcaches)
python3 scripts/build_lite.py --cache /path/to/dyld_shared_cache_arm64
ls -l build/mobile/EncoreApps16.dylib
# 2. Generate/confirm static symbol sources
ls build/sdk/SDK16.tsv build/sdk131/ios16_tbds/_cache_images.txt
# 3. Collect the provided libraries into one directory, then:
python3 -m scripts.trollstore.cli analyze --ipa Input.ipa --compat-lib build/mobile/EncoreApps16.dylib
python3 -m scripts.trollstore.cli patch --ipa Input.ipa --output Output.ipa \
    --libraries <provided-libs-dir> --report patch-report.json
python3 -m scripts.trollstore.cli verify --ipa Output.ipa
# 4. Install Output.ipa with TrollStore on iOS 16.6.1, launch, collect crash logs.
```

Fork/push: the user forked px86-dev/Encore-Lite manually on 2026-12-29
(the GitHub connector cannot fork a repository outside its App
installation: 403). Branch `trollstore-edition` was created on the fork
from main@299a9d6 and the 16 added files pushed as commit
`c741aed1378e87814eb2bda93343d23c002a2c17`, verified by reading the branch
head and `scripts/trollstore/` listing back from GitHub.

Needed from the user to continue past this point: the Mac build outputs
(or access to that machine), a real decrypted test IPA with
MinimumOSVersion > 16, and TrollStore install/launch results or crash logs
from the iOS 16.6.1 device.

## Device verification update (2026-12-29)

- TrollStore install of unsigned patched output: VERIFIED
  (iPhone 12 Pro, iOS 16.6.1).
- com.facebook.hatch v21.0 (MinimumOS 18.0): dyld loading verified after
  force-redirecting all compat-implemented symbols; launch crashes in app
  code. Upstream docs/RUNTIME.md: this app needs tweak-injection hooks for
  Swift runtime repairs. TrollFools injection experiments: inline patching
  of dyld-cache code is BLOCKED in a TrollStore process (mprotect refused);
  a GOT-rebinding MSHookFunction was found and called by EncoreApps16 and
  patched most targets, but the crash site is unchanged (system-internal
  calls do not go through the app GOT). Not a valid hookless test.
- Phase 6 launch: VERIFIED with PasteNow 2.47 (app.pastenow.PasteNow,
  MinimumOS 17.6, decrypted): 6 Mach-O rewritten, 3 libraries embedded,
  MinimumOS lowered to 16.6.1, unsigned output installed via TrollStore
  and opened successfully on iPhone 12 Pro / iOS 16.6.1 (user report
  2026-12-29). Keyboard extension point com.apple.keyboard-service did
  not block installation.
- GOT hook library integrated into the pipeline (embedded in Frameworks/e,
  EncoreApps16 gains an LC_LOAD_DYLIB for it); PasteNow with embedded hook
  installs fine. Inline hook + dynamic-codesigning entitlement experiment
  (Mac ldid signing, mac_hatch_inline.sh): with the entitlement launchd
  refuses to open the app; without it HatchApp launches and crashes as
  before. All hook routes for com.facebook.hatch on TrollStore are
  exhausted; it remains a jailbreak-only app for Encore purposes.
- Static redirect experiment: swift_getExistentialTypeMetadata exported from
  EncoreApps16 and force-redirected (forced.txt); HatchApp still crashes at
  the identical site, so that repair is not (the only) cause. The remaining
  swift_reflectionMirror_recursiveChildMetadata repair is called from system
  frameworks and cannot be reached without inline hooks. TrollStore-side
  support is considered complete: pipeline verified end-to-end with
  PasteNow; hook-dependent apps (Muse/Claude/VirPulse) remain jailbreak-only.
