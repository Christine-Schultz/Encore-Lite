# Encore-Lite TrollStore Edition — progress

Updated: 2026-12-29. Base commit: `45d16b318bd9a456edacd2f6c94522c17086477b`
(main, 0.5.5). Working branch: `trollstore-edition`.
Development environment used so far: Linux x86_64, Python 3.12, NumPy 1.26.4.
No macOS, no Xcode, no iOS 16 dyld shared cache, no iOS device, no
`codesign`/`ldid` in this environment.

## Phase status

| Phase | Status |
|---|---|
| 0 Source audit + plan | Done: `docs/TROLLSTORE-IMPLEMENTATION-PLAN.md` |
| 1 Build EncoreApps16 | NOT VERIFIED — needs Apple Silicon Mac + iOS 16 dyld cache + subcaches + Opus |
| 2 IPA Analyzer | Implemented + synthetic tests pass; real IPA NOT VERIFIED |
| 3 Missing-API detection (static) | Implemented + synthetic tests pass; real catalog/.tbd + real IPA NOT VERIFIED |
| 4 TrollStore IPA rewriter | Implemented + synthetic tests pass; real app NOT VERIFIED |
| 5 TrollStore signing/install | Signing implemented (codesign/ldid); install NOT VERIFIED |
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

Fork/push attempt (2026-12-29, user approved): fork of px86-dev/Encore-Lite
via the GitHub connector failed with `403 Resource not accessible by
integration`, and no fork exists under the user's account yet. The GitHub
App installation / repository selection still has to be completed by the
account owner (or the fork created manually on github.com and then selected
for the App); after that, create branch `trollstore-edition` on the fork and
push the 15 added files. Nothing has been pushed yet.

Needed from the user to continue past this point: the Mac build outputs
(or access to that machine), a real decrypted test IPA with
MinimumOSVersion > 16, and TrollStore install/launch results or crash logs
from the iOS 16.6.1 device.
