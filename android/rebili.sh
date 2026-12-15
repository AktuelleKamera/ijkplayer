#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
target=${1:-armv7a}
case $target in
  armv7a) abi=armeabi-v7a; arch=arm; triple=armv7a-linux-androideabi; api=9 ;;
  x86) abi=x86; arch=x86; triple=i686-linux-android; api=9 ;;
  arm64) abi=arm64-v8a; api=21 ;;
  *) echo "Expected armv7a, x86 or arm64" >&2; exit 2 ;;
esac
export RB_ES3=${RB_ES3:-1} RB_VULKAN=${RB_VULKAN:-0}
export IJK_NDK_R30=1 IJK_FFMPEG_TOOLCHAIN=clang IJK_NDK_R30_TRIM_FILTER_BSF=1
export IJK_MAKE_FLAG=${IJK_MAKE_FLAG:--j4}
unset IJK_NDK_R30_API3_ARMEABI IJK_NDK_R30_API8 IJK_NDK_R30_COLD_THUMB
export RB_PROFILE=1
unset IJK_NDK_R30_LOCAL_CALLS IJK_NDK_R30_LTO
out="$root/android/contrib/build/rebili-$target-api$api"
if [[ ${2:-} == check ]]; then
  echo "$abi api=$api clang es3=$RB_ES3 vulkan-loader-probe=$RB_VULKAN $out"
  exit 0
fi
: "${ANDROID_NDK_R30:?NDK r30 required}" "${IJK_WOLFSSL_ROOT:?Set wolfSSL 5.9.4 sources}"
export ANDROID_NDK="$ANDROID_NDK_R30"
unset RB_SYSROOT RB_TRIPLE
if [[ $api == 9 ]]; then
  : "${RB_API9_PLATFORMS:?Path to platforms/android-9 containing arch-arm and arch-x86}"
  export RB_SYSROOT="$RB_API9_PLATFORMS/arch-$arch" RB_TRIPLE="$triple"
  test -f "$RB_SYSROOT/usr/lib/libc.so"
fi
(cd android/contrib && bash tools/ffmpeg/build-clang.sh "$target" "$out")
for opt in DASH_DEMUXER LIBXML2 PNG_ENCODER WOLFSSL HTTPS_PROTOCOL H264_DECODER AAC_DECODER HEVC_DECODER; do
  grep -qx "#define CONFIG_$opt 1" "$out/ff448/config.h"
done
bash ijkmedia/ijkplayer/version.sh ijkmedia/ijkplayer ijkversion.h
# Modern ndk-build front-end requires a platform placeholder. Actual 32-bit targets use the API 9 flag and stubs.
"$ANDROID_NDK/ndk-build" "$IJK_MAKE_FLAG" NDK_PROJECT_PATH="$root" \
  APP_BUILD_SCRIPT="$root/android/rebili.mk" NDK_APPLICATION_MK="$root/android/rebili-app.mk" \
  NDK_OUT="$out/obj" NDK_LIBS_OUT="$out/libs" APP_PLATFORM=android-21 APP_ABI="$abi" \
  MY_APP_FFMPEG_OUTPUT_PATH="$out/output" MY_APP_FFMPEG_INCLUDE_PATH="$out/output/include"
