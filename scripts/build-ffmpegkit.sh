#!/usr/bin/env bash
# Builds FFmpegKitNext from source as iOS arm64 XCFrameworks (GPL variant) and copies them to ./Frameworks.
#
#   FFMPEGKIT_VERSION=v9.0.2 ./scripts/build-ffmpegkit.sh            # GPL: x264 + x265 + lame + VideoToolbox
#   FFMPEGKIT_VARIANT=lgpl ./scripts/build-ffmpegkit.sh              # App Store-friendly: VideoToolbox + lame only
#
# Requires Xcode plus Homebrew packages: autoconf automake libtool pkg-config gettext cmake bison
# meson ninja nasm yasm gperf ragel texinfo autogen wget gnu-sed xz.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FFMPEGKIT_VERSION="${FFMPEGKIT_VERSION:-v9.0.2}"
FFMPEGKIT_VARIANT="${FFMPEGKIT_VARIANT:-gpl}"
IOS_TARGET="${IOS_TARGET:-17.0}"
WORK_DIR="${WORK_DIR:-$ROOT/.build/ffmpeg-kit-next}"
OUT_DIR="$ROOT/Frameworks"

# Native encoders (mpeg4, mpeg2video, wmv2, aac, mp2, wmav2, pcm_s16le) and the
# mp4/mov/matroska/avi/mpeg/asf muxers are part of FFmpeg's default build.
COMMON_FLAGS=(
  --arch=arm64
  --xcframework
  --target="$IOS_TARGET"
  --enable-lib-ios-videotoolbox
  --enable-lib-ios-audiotoolbox
  --enable-lib-ios-zlib
  --enable-lib-ios-bzip2
  --enable-lib-ios-libiconv
  --enable-lib-lame
)
GPL_FLAGS=(--enable-gpl --enable-lib-x264 --enable-lib-x265)

FLAGS=("${COMMON_FLAGS[@]}")
if [[ "$FFMPEGKIT_VARIANT" == "gpl" ]]; then
  FLAGS+=("${GPL_FLAGS[@]}")
fi

# Printed so CI can use the exact flag set as part of its cache key.
if [[ "${1:-}" == "--print-flags" ]]; then
  echo "$FFMPEGKIT_VERSION ${FLAGS[*]}"
  exit 0
fi

if [[ ! -d "$WORK_DIR/.git" ]]; then
  rm -rf "$WORK_DIR"
  git clone --depth 1 --branch "$FFMPEGKIT_VERSION" https://github.com/arthenica/ffmpeg-kit-next.git "$WORK_DIR"
fi

cd "$WORK_DIR"
echo "Building FFmpegKitNext $FFMPEGKIT_VERSION with: ${FLAGS[*]}"
if ! ./ios.sh "${FLAGS[@]}"; then
  echo "::group::build.log (tail)"
  tail -n 300 build.log || true
  echo "::endgroup::"
  [[ -f src/ffmpeg/ffbuild/config.log ]] && tail -n 80 src/ffmpeg/ffbuild/config.log
  exit 1
fi

BUNDLE_DIR="$(find "$WORK_DIR/prebuilt" -maxdepth 1 -type d -name 'bundle-apple-xcframework-ios*' | head -n 1)"
if [[ -z "$BUNDLE_DIR" ]]; then
  echo "No xcframework bundle produced" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
cp -R "$BUNDLE_DIR"/*.xcframework "$OUT_DIR"/
echo "XCFrameworks copied to $OUT_DIR:"
ls -1 "$OUT_DIR"
