#!/bin/bash
# Build the vendored ipadecrypt on-device decrypt helper (see third_party/ipadecrypt-helper).
#   build_decrypt_helper.sh          iOS 16+ helper -> build/decrypt/ipadecrypt-helper-arm64
#   build_decrypt_helper.sh --ios15  iOS 15.6 helper -> build/ios15/19G71/decrypt/ipadecrypt-helper-arm64
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=third_party/ipadecrypt-helper
case "${1:-}" in
"") mode=ios16 ;;
--ios15) mode=ios15 ;;
*) echo "usage: $0 [--ios15]" >&2; exit 2 ;;
esac
if [ "$mode" = ios15 ]; then
  SDK=$(xcrun --sdk iphoneos --show-sdk-path)
  target=arm64-apple-ios15.6
  min=15.6
  OUT=build/ios15/19G71/decrypt
else
  SDK=$(xcrun --show-sdk-path)
  target=arm64-apple-ios16.0
  min=16.0
  OUT=build/decrypt
fi
TBDS=${ENCORE_IOS16_TBDS:-$(cd "$(dirname "$0")/.." && pwd)/build/sdk131/ios16_tbds}
mkdir -p "$OUT"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/encore-decrypt-build.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
objs=()
for f in "$SRC"/*.c; do
  o="$tmp/$(basename "${f%.c}").o"
  clang -target "$target" -mcpu=apple-a9 -isysroot "$SDK" \
    -Wno-incompatible-sysroot -O2 -Wno-deprecated-declarations -Wno-unused-function \
    -c "$f" -o "$o"
  objs+=("$o")
done
if [ "$mode" = ios15 ]; then
  xcrun clang -target "$target" -mcpu=apple-a9 -isysroot "$SDK" "${objs[@]}" -lz -o "$OUT/ipadecrypt-helper-arm64"
else
  xcrun ld -arch arm64 -platform_version ios "$min" "$min" -o "$OUT/ipadecrypt-helper-arm64" \
    "${objs[@]}" "$TBDS/libSystem.B.dylib.tbd" "$TBDS/libz.1.dylib.tbd"
fi
ldid -S"$SRC/entitlements.plist" "$OUT/ipadecrypt-helper-arm64"
chmod 755 "$OUT/ipadecrypt-helper-arm64"
shasum -a 256 "$OUT/ipadecrypt-helper-arm64"
