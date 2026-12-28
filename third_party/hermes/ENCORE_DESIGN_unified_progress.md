# Unified install progress (download -> decrypt -> install -> patch), invisible

Goal: every app a user gets through Encore Lite shows **one** loader that moves slowly
to 100% and ends launchable. For v5 (iOS 26/27) apps the hermes decrypt is folded into
that bar so the user never sees a separate "decrypting" step or a terminal. Normal apps
(already decryptable, or v4, or decrypt.day) use the same bar, just without the decrypt
segment.

## Stage model (one 0..1 fraction, weighted)

| Stage | Weight (encrypted v5) | Weight (normal) | Source of truth |
|---|---|---|---|
| Download | 0.00 -> 0.15 | 0.00 -> 0.60 | App Store native dl %, or decrypt.day dl, or import copy |
| **Decrypt (hermes)** | 0.15 -> 0.80 | (skipped) | hermes stdout phases + a time-paced ramp |
| Install (LSApplicationWorkspace) | 0.80 -> 0.92 | 0.60 -> 0.85 | `installApplication:` PercentComplete |
| Patch (encore-patch) | 0.92 -> 1.00 | 0.85 -> 1.00 | mark file removed (`/var/tmp/encore-decrypted/<id>`) |

The decrypt segment dominates for v5 because the first provision per account is ~7 min
(Unicorn emulation on A11). "Slowly goes forward" = pace that segment on a timer (an
asymptotic ramp toward 0.80 that only completes when hermes exits 0), so the bar never
stalls or jumps. Cached-SIDB decrypts (~1 min) and normal apps just move faster.

## Pipeline

1. **Acquire** the encrypted IPA. For v5 this is the native App Store download (the
   `kVersion`/`buyProduct` version switch in `EncoreInstaller.m`, decrypt.day OFF) which
   installs the encrypted .app; we repackage it to an IPA. (Longer term: an in-tweak
   downloader so we don't piggyback the App Store install.)
2. **Decrypt** (only if the main binary is cryptid=1): the helper extracts the device's
   StoreServices session, runs hermes with `HERMES_TOKEN/DSID/STOREFRONT/POD`, producing
   a decrypted IPA. Unencrypted / already-decrypted inputs skip this.
3. **Install** via `LSApplicationWorkspace installApplication:` (as `Install.m` already does).
4. **Patch**: `encore-patch` signs/adapts and removes the mark; `EncoreLaunch` gates launch
   until then. Already in place.

`Install.m:EncoreReadIPA` currently REJECTS encrypted minOS>=26 IPAs (`ELNeedsDecryptDay`)
— that check becomes "needs decrypt" and routes to stage 2 instead of erroring.

## Driving the icon loader

The one real UX unknown: iOS shows an install progress on the Home Screen icon only
while LSApplicationWorkspace is installing. To show our download+decrypt progress on the
*same* icon before/around that, we need a placeholder icon whose fraction we control
(SpringBoard install-progress / `MIInstaller` placeholder, or the App Store's own
download placeholder kept alive). Options, cheapest first:
- Keep the App Store's native download placeholder on the Home Screen and update its
  progress through decrypt+patch (hook the progress source).
- Create our own placeholder icon and drive `setInstallProgress:`-equivalent.
Needs a SpringBoard-side hook; prototype this first — it gates the whole "invisible" UX.

## Components to ship (weight/constraints — be honest)

- `hermes` iOS binary (~20 MB, Unicorn statically linked) + baked Store profile (~5 MB).
- A **JIT-entitled helper** to run it (Unicorn needs RWX; cannot live inside an injected
  tweak dylib — must be a standalone helper the control app/daemon invokes).
- A keychain reader entitled for `com.apple.itunesstored` to get the session token.
- Network at first-provision time (fetches macOS 27 framework parts). ~7 min first run
  per account, then cached.
- An `ipapack`-style step to wrap the installed .app as an IPA (Go archive/zip).

## Open items

- Collides with the in-flight **0.5.7 appstore-compat-toggle** work; sequence/merge with it.
- Distribution: this ships FairPlay-circumvention in the product. Build locally; the
  decision to publish is the owner's. (Prior threads declined to *publish* a decrypt.day
  build; same line applies — this doc is about building it, not shipping it to users.)
- First milestone to de-risk: the SpringBoard icon-progress control. Everything else is
  proven working on-device.

## Precise integration map (found in the code)

**Decrypt hook — `tweak/patcher/main.mm`.** `encore-patch` already decrypts installed
apps on-device via `kHelper = /usr/libexec/encore-lite/decrypt` (the ipadecrypt-helper,
v4 only), spawned through `run()` (which tracks `sChildDecrypts`). For `major >= 26`
apps it currently bails at lines ~1027 and ~1278:
`fail(@"%@ needs iOS %@: %@ cannot open its encryption")`. **That is exactly where
hermes goes:** when the main binary is v5-encrypted, run hermes (with the device
session) to decrypt instead of failing. hermes currently decrypts an *IPA*; for in-place
`.app` use, either (a) package the `.app` -> IPA, run hermes, splice decrypted binaries
back, or (b) add an `.app`-directory mode to hermes (cleaner; a vendored change).

**Launch-gating / "loading until patched" already exists.** `encore-patch` writes
`waitingMark` = `/var/tmp/encore-decrypted/<id>`; `tweak/launch/EncoreLaunch.m` +
`Waiting.h` block launch until the mark is removed (when patching finishes). So the app
is already non-launchable until ready — the remaining work is only the *visual* icon
loader across download->decrypt->patch (SpringBoard side).

**Entitlements.** `tweak/patcher/entitlements.plist` has no-sandbox/no-container/
AppBundles/AppDataContainers/skip-library-validation but NOT the itunesstored keychain
group or JIT. hermes runs as a *child* process, so hermes's own signature carries JIT
(dynamic-codesigning) + no-sandbox. The StoreServices token read needs the
`keychain-access-groups:[apple, com.apple.itunesstored]` group — put it on a small
`encore-decrypt` wrapper (or on encore-patch) that extracts token+dsid+storefront and
sets `HERMES_*` for the hermes child.

**Hermes robustness TODO (vendored):** replace `HERMES_POD` with auto-pod — follow the
machine-authorize redirect to `pNN-buy...` (or derive the pod) instead of refusing the
redirect, so unknown accounts work without knowing the pod in advance.

**Config (phase 3).** `EncoreInstaller.m`: spoof -> 26.x/27.x globally (covers 26 and 27;
drop the 18.7 cap now that we decrypt locally). `DecryptDayMode.h`: collapse
{Off,Newest,All} to a plain global on/off; drop `ELNeedsDecryptDay` 26/27 special-casing.
`Install.m:EncoreReadIPA` line ~141 / `EncoreInstallIPA` line ~218: stop rejecting
encrypted minOS>=26 and route to the decrypt stage instead. **Do this LAST** — flipping
it before the decrypt hook ships would leave 26/27 downloading encrypted with nothing to
open them.
