#!/usr/bin/env bash
# Build the bitcost-instrumented FFmpeg on MSYS2/mingw64.
# Counterpart of build_pixel_ffmpeg.sh: same recipe, Windows output names.
set -euo pipefail

export MSYSTEM=MINGW64
export PATH="/mingw64/bin:/usr/bin:/bin:$PATH"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build/ffmpeg_pixel"
INSTALL="$ROOT/build_ffmpeg_install"
PATCHDIR="$ROOT/ffmpeg_patch/bitcost_only"
SNAPSHOT="$ROOT/ffmpeg/ffmpeg-snapshot.tar.bz2"
JOBS="${CVR_BUILD_JOBS:-6}"

rm -rf "$BUILD" "$INSTALL"
mkdir -p "$BUILD"

echo "=== [1/4] extract snapshot ==="
tar xf "$SNAPSHOT" -C "$BUILD" --strip-components=1

cd "$BUILD"

echo "=== [2/4] drop in bitcost decoders ==="
cp "$PATCHDIR"/h264_cavlc.c libavcodec/
cp "$PATCHDIR"/h264_cabac.c libavcodec/
cp "$PATCHDIR"/hevcdec.c libavcodec/
cp "$PATCHDIR"/hevcdec.h libavcodec/
cp "$PATCHDIR"/hevc_refs.c libavcodec/
cp "$PATCHDIR"/vp9.c libavcodec/
cp "$PATCHDIR"/vp9shared.h libavcodec/
cp "$PATCHDIR"/vp9dec.h libavcodec/

echo "=== [3/4] apply patches ==="
patch -p1 < "$PATCHDIR/h264_bitcost_only.patch"
patch -p1 < "$PATCHDIR/h264_frame_thread_bitcost.patch"
# newer gcc rejects the original inline asm, build-only fix
patch -p1 < "$PATCHDIR/gcc13_mathops_compat.patch"

echo "=== [4/4] configure + build ==="
./configure \
  --prefix="$INSTALL" \
  --enable-shared \
  --disable-static \
  --disable-programs \
  --disable-doc \
  --disable-debug \
  --enable-avcodec \
  --enable-avformat \
  --enable-avutil \
  --enable-swresample \
  --enable-swscale \
  --enable-protocol=file \
  --enable-demuxer=mov \
  --enable-demuxer=matroska \
  --enable-demuxer=h264 \
  --enable-demuxer=hevc \
  --enable-parser=h264 \
  --enable-parser=hevc \
  --enable-decoder=h264 \
  --enable-decoder=hevc \
  --enable-decoder=vp9

make -j"$JOBS"
make install

echo "=== installed to $INSTALL ==="
ls -1 "$INSTALL/lib" | head -10
