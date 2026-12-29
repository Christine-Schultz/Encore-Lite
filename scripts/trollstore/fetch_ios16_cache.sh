#!/bin/sh
# fetch_ios16_cache.sh — get the iOS 16 dyld shared cache EncoreApps16 needs.
#
# The upstream build uses the arm64 cache from iOS 16.7 (build 20H392,
# the iPhone X / iPhone 8 line; A12+ devices ship arm64e caches instead).
# This downloads that IPSW from Apple with blacktop's ipsw tool and
# extracts dyld_shared_cache_arm64 plus its numbered subcaches into
# build/ios16-cache/, which is mac_collect.sh's default cache location.
#
# Run from anywhere (macOS or Linux), needs ~6 GB free for the IPSW:
#   sh scripts/trollstore/fetch_ios16_cache.sh
# Then, on the Apple Silicon Mac:
#   sh scripts/trollstore/mac_collect.sh
set -eu
cd "$(dirname "$0")/../.."

DEVICE="iPhone10,3"
BUILD="20H392"
DEST="build/ios16-cache"
WORK="build/ios16-cache-download"

if [ -f "$DEST/dyld_shared_cache_arm64" ] && ls "$DEST"/dyld_shared_cache_arm64.* >/dev/null 2>&1; then
  echo "Cache already present in $DEST:"
  ls -lh "$DEST"/dyld_shared_cache_arm64*
  exit 0
fi

command -v ipsw >/dev/null || {
  echo "ipsw tool not found. Install it first:"
  echo "  brew install blacktop/tap/ipsw"
  exit 1
}

mkdir -p "$WORK" "$DEST"
echo "== download iOS 16.7.16 ($BUILD) IPSW for $DEVICE (~5.7 GiB, from Apple) =="
# ipsw download is a no-op if the file is already in $WORK.
( cd "$WORK" && ipsw download ipsw --device "$DEVICE" --build "$BUILD" )
IPSW=$(ls "$WORK"/*_"$BUILD"_Restore.ipsw | head -1)
[ -n "$IPSW" ] || { echo "FAIL: IPSW not found in $WORK"; exit 1; }
echo "IPSW: $IPSW"

echo "== extract dyld_shared_cache_arm64 =="
ipsw extract --dyld --dyld-arch arm64 -o "$WORK/extracted" "$IPSW"
MAIN=$(find "$WORK/extracted" -name 'dyld_shared_cache_arm64' -type f | head -1)
[ -n "$MAIN" ] || { echo "FAIL: dyld_shared_cache_arm64 not in extraction:"; find "$WORK/extracted" -type f | head -20; exit 1; }
SRC_DIR=$(dirname "$MAIN")
cp "$SRC_DIR"/dyld_shared_cache_arm64 "$DEST"/
for sub in "$SRC_DIR"/dyld_shared_cache_arm64.*; do
  [ -f "$sub" ] && cp "$sub" "$DEST"/
done

ls "$DEST"/dyld_shared_cache_arm64.* >/dev/null 2>&1 || {
  echo "FAIL: no numbered subcaches extracted beside the main cache in $DEST"
  exit 1
}
echo "== cache ready =="
ls -lh "$DEST"/dyld_shared_cache_arm64*
echo "Next, on the Apple Silicon Mac:"
echo "  sh scripts/trollstore/mac_collect.sh"
echo "(The IPSW in $WORK can be deleted once the cache is extracted.)"
