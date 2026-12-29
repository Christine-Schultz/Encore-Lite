#!/bin/sh
# One-shot on the Apple Silicon Mac: build the inline hook library, then
# patch the repo's Hatch IPA signed with ldid + hook entitlements.
# Usage: sh scripts/trollstore/mac_hatch_inline.sh <provided-libs-dir> [ipa]
set -e
libs="${1:?usage: mac_hatch_inline.sh <provided-libs-dir> [ipa]}"
ipa="${2:-com.facebook.hatch_v21.0_und3fined.ipa}"
command -v ldid >/dev/null || { echo "install ldid: brew install ldid"; exit 1; }
# Assemble a flat provided-libs dir from wherever the handoff put them.
flat="$(mktemp -d)/provided-libs"; mkdir -p "$flat"
for name in EncoreApps16.dylib EncoreUIKit16.dylib libswiftObservation.dylib \
            libswiftSynchronization.dylib libswift_errno.dylib \
            libswift_stdio.dylib libswift_signal.dylib \
            ImagePlayground ContactProvider; do
  found="$(find "$libs" -name "$name" -type f | head -1)"
  [ -n "$found" ] && cp "$found" "$flat/$name" || echo "missing: $name"
done
libs="$flat"
src="$(dirname "$0")/inlinehook.c"
tmp="$(mktemp -d)"
clang -target arm64-apple-ios16.0 -O2 -fno-stack-protector -c "$src" -o "$tmp/inlinehook.o"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
ld -arch arm64 -dylib -platform_version ios 16.0 16.0 -syslibroot "$sdk" -lSystem \
   -install_name @rpath/libEncoreInlineHook.dylib \
   -flat_namespace -undefined dynamic_lookup \
   "$tmp/inlinehook.o" -o "$libs/libEncoreInlineHook.dylib"
extra="--hook-entitlements"
[ "$HOOK_ENT" = 0 ] && extra=""
python3 -m scripts.trollstore.cli patch --ipa "$ipa" \
    --output HatchApp-inlinehook.ipa --libraries "$libs" \
    --signer ldid $extra --report hatch-inline-report.json
python3 -m scripts.trollstore.cli verify --ipa HatchApp-inlinehook.ipa
echo "done: HatchApp-inlinehook.ipa (install via TrollStore)"
