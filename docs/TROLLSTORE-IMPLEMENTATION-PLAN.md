# Encore-Lite TrollStore Edition — implementation plan

Base: `px86-dev/Encore-Lite` main, commit `45d16b318bd9a456edacd2f6c94522c17086477b` (0.5.5).
Target: iOS 16.6.1, A12–A16, decrypted IPA in, TrollStore install, no jailbreak,
macOS Apple Silicon CLI first. Phase 1 is EncoreApps16 only: no iOS 17, no
EncoreModern16 / iOS 27 SwiftUI, no GUI, no FairPlay decryption.

## Phase 0 audit findings

### What already exists and is reused unchanged

- `scripts/rewrite_app.py` (1108 lines) is the app-agnostic Mach-O/bundle
  rewriter: clears `SG_READ_ONLY` on `__DATA_CONST`, appends
  `LC_LOAD_DYLIB <compat path>`, redirects imports that iOS 16 lacks and the
  compat library exports (provider-exact catalog `build/sdk/SDK16.tsv`, iOS 16
  `.tbd` export lists, Swift overlay handling, forced symbols), weak-links
  unimplemented missing imports and protocol requirement descriptors,
  installs zero-returning stand-ins for stub-only core-framework functions,
  and re-signs nested bundles bottom-up. It already rejects encrypted
  binaries and already re-runs idempotently against a newer compat library.
- `scripts/macho.py` parses chained-fixup imports (formats 1–3) and
  re-export trie entries, and patches import ordinals / weak bits.
- The tweak's C++ patcher (`tweak/patcher/`) is a port of the same rewriter
  plus the parts the Mac pipeline lacked: embedding the provided libraries
  in the app (`Frameworks/encore-lite`, short form `Frameworks/e`),
  per-binary `@loader_path` relocation with header-room checks
  (`encore_move_libraries`, 16 KB executable header limit), the
  parameter-pack runtime redirect (`encore_redirect_runtime`), and
  "Export Patched IPA" (`makeStandalone`): libraries in real folder
  `Frameworks/e`, `MinimumOSVersion` lowered with the original kept in
  `EncoreMinimumOSVersion`, `SC_Info`/`Watch`/unknown extensions removed,
  ad-hoc signing with the app's own entitlements minus the jailbreak set
  (`plainSigning`, because TrollStore refuses some of those), expecting
  TrollStore to re-sign.
- `tweak/tests/standalone.py` already defines the structural contract for an
  exported IPA. `docs/TWEAK.md` states it has **not** run on a phone without
  a jailbreak, nor with TrollStore or a certificate: NOT VERIFIED.

### Jailbreak dependencies that must not leak into the TrollStore pipeline

- `scripts/rewrite_installed.py`: `local/takeover/phone` SSH bridge,
  on-device decryption (`task_for_pid` / `mach_vm_read` /
  `third_party/ipadecrypt-helper`), the `diagnostics/ios-imports.c --all`
  probe and `symbol-check` helper on the phone, deployment, ownership and
  backup/rollback on the device. None of this is used by the new pipeline;
  input is an already-decrypted IPA.
- Canonical compat path `/usr/lib/EncoreApps16.dylib` and the other provided
  libraries (`tweak/ios16/system.h` `kProvided16`: EncoreApps16,
  libswiftObservation, libswiftSynchronization, libswift_errno/_stdio/_signal,
  ImagePlayground, ContactProvider). On TrollStore these must be embedded.
- Jailbreak entitlements (`platform-application`, `get-task-allow`,
  `run-unsigned-code`, `com.apple.private.skip-library-validation`) added by
  `scripts/macho.py:read_entitlements` / `signingFor`. The export path
  strips them; the TrollStore pipeline does the same.
- AppSync Unified / ElleKit assumptions: exported apps get no function
  hooks. The runtime redirect and import-level forced symbols are the
  no-hook substitutes; smaller repairs that need hooks stay missing
  (`shims/mobile/HookNotice.c`).

### Architecture of the new pipeline (`scripts/trollstore/`)

| Module | Responsibility |
|---|---|
| `ipa.py` | Safe extraction (zip-slip, symlink escape) and repacking preserving exec bits/symlinks. Input IPA never modified. |
| `macho_info.py` | Mach-O description (arch, cryptid, chained fixups, rpaths, header slack, imports via `scripts/macho.py`), export-trie parsing (replaces `nm`), Python ports of `encore_move_libraries` / header size+room / `encore_redirect_runtime`, entitlements extraction from `LC_CODE_SIGNATURE`. |
| `analyzer.py` | Payload/*.app validation, Info.plist, recursive Mach-O scan with roles (main/framework/extension/watch/embedded), encrypted/unsupported reporting. |
| `detector.py` | Static missing-API detection (scheme A below). |
| `embedder.py` | `Frameworks/e` layout, per-depth `@loader_path` paths, short `@rpath/e` form when the header would exceed room/16 KB, normalization of already-embedded paths for idempotent re-runs. |
| `rewriter.py` | Patch orchestration: validate → strip seals/Watch → `rewrite_app.rewrite_macho` per image with canonical compat path → runtime redirect → relocate to embedded paths → embed referenced provided libraries (+ EncoreUIKit16 if supplied) → lower MinimumOSVersion → sign → repack. |
| `signer.py` | Ad-hoc signing (codesign on macOS, ldid elsewhere), plain entitlements, nested bundles bottom-up, `codesign --verify --strict --deep`. |
| `validator.py` | Structural verification of the output IPA. |
| `report.py`, `cli.py` | `analyze` / `patch` / `report` / `verify` commands. |

Key design choice: rewrite with the canonical `/usr/lib/EncoreApps16.dylib`
path first (so all of `rewrite_app.py`'s provider logic, re-run handling and
forced/overlay logic applies unchanged), then relocate load commands to
embedded paths with the ported `move_libraries`, exactly as the on-device
export does. No core algorithm was modified.

### Symbol detection without a jailbreak (phase 3)

Scheme A (implemented): iOS 16 `.tbd` export lists are ground truth for what
a provider exports; `SDK16.tsv` catalog and absent-framework detection mark
known-missing; the compat library's export trie plus re-exported Swift
overlay symbols mark implemented; overlay-only symbols are their own
category. Anything without evidence is `unknown`, never silently treated as
missing. Scheme B (TrollStore diagnostic app) and C (hybrid) remain future
work; the static detector's `unknown` bucket is where device probing would
add information. Note `.tbd` lists are known incomplete (the device parity
test exists because of this), so `missing_unimplemented` can contain false
positives that get weak-linked — same trade-off the Mac pipeline already
makes, and the reason a real-device run is still required.

### Signing / TrollStore (phase 5)

Output state matches the on-device export: ad-hoc signature, app's own
entitlements minus jailbreak keys, libraries unsigned-entitlement, nested
bundles sealed bottom-up, no provisioning profile, bundle ID unchanged.
TrollStore re-signs on install via its CoreTrust bypass. This is a
hypothesis inherited from the export path, **NOT VERIFIED** on TrollStore.
Open questions for device testing: entitlements TrollStore preserves or
rejects (app groups, keychain groups, associated domains), extension-point
acceptance on 16.6.1, whether `Frameworks/e` dylibs load under the app's
sandbox/library-validation policy without `skip-library-validation`.

### Risks

- Header slack: adding the compat load command plus longer embedded paths
  can exceed header room or the 16 KB executable limit; short paths mitigate,
  some binaries will still fail and are reported, not silently skipped.
- Classic-fixup (`LC_DYLD_INFO`) images are not rewritten in phase 1; benign
  ones (loading nothing provided/absent) are left with a warning, others
  fail the patch unless `--allow-skipped`.
- FAT/arm64e images are reported unsupported in phase 1.
- Weak-linked unimplemented APIs allow launch but crash if called; stand-ins
  only cover stub-only core-framework functions.
- No hooks without a jailbreak: some apps will still end at launch
  (documented in `docs/TWEAK.md` for exported IPAs).

## Test plan

- Synthetic unit tests (`tests/trollstore/`): analyzer, detector categories,
  export trie, patch+verify end to end, idempotent re-patch, encrypted IPA
  rejection, FAT reporting, zip-slip rejection, header-room failure,
  embedded paths by depth, missing compat library error.
- Regression: original repository tests that can run off-device; the rest
  need macOS/device inputs and are listed as NOT VERIFIED in
  `docs/TROLLSTORE-PROGRESS.md`.
- Device: build EncoreApps16 on Apple Silicon, patch a real decrypted IPA
  with MinimumOSVersion > 16, install via TrollStore on iOS 16.6.1, launch,
  collect dyld/crash logs. Not done yet.
