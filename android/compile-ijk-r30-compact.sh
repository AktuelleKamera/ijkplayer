#!/usr/bin/env bash
# Build one release ARM ABI with R30 Clang and the trimmed FFmpeg profile.
set -euo pipefail
export PATH=/usr/bin:/bin:$PATH

: "${ANDROID_NDK_R30:?Set ANDROID_NDK_R30 to the NDK r30 root}"
arch=${1:?Expected armv5, armv7a or arm64}
stage=${2:?Expected a build output directory}
shift 2
export IJK_FFMPEG_BILICLASSIC=${IJK_FFMPEG_BILICLASSIC:-0}
case "$IJK_FFMPEG_BILICLASSIC" in
    0|1) ;;
    *) echo 'IJK_FFMPEG_BILICLASSIC must be 0 or 1' >&2; exit 2 ;;
esac
case "$(uname -s)" in
    MSYS*|MINGW*|CYGWIN*)
        host=windows-x86_64
        absolute_path() { cygpath -am "$1"; }
        ;;
    Linux*)
        host=linux-x86_64
        absolute_path() { realpath -m -- "$1"; }
        ;;
    *) echo 'Use Linux or Windows with MSYS2 Bash.' >&2; exit 2 ;;
esac
root=$(absolute_path "$(dirname "$0")/..")
stage=$(absolute_path "$stage")
r30=$(absolute_path "$ANDROID_NDK_R30")
llvm=$r30/toolchains/llvm/prebuilt/$host/bin

if [[ -e "$root/android/contrib/build/.bili-perf.lock" ]]; then
    echo 'FFmpeg build lock is active' >&2
    exit 1
fi
[[ -x "$llvm/clang" || -x "$llvm/clang.exe" ]]
case "$arch" in
    armv5) abi=armeabi; api=3; triple=armv5te-linux-androideabi3; cpu='-march=armv5te -msoft-float' ;;
    armv7a)
        abi=armeabi-v7a
        cpu='-march=armv7-a -mfloat-abi=softfp'
        if [[ $IJK_FFMPEG_BILICLASSIC == 1 ]]; then
            api=8; triple=armv7a-linux-androideabi8; api_flag=IJK_NDK_R30_API8
        else
            api=9; triple=armv7a-linux-androideabi9; api_flag=IJK_NDK_R30_API9
        fi
        ;;
    arm64) abi=arm64-v8a; api=21 ;;
    *) echo "Unknown ARM target: $arch" >&2; exit 2 ;;
esac
if [[ $api != 21 ]]; then
    : "${ANDROID_NDK_LEGACY_SYSROOT:?Set ANDROID_NDK_LEGACY_SYSROOT to the NDK r10e root}"
    r10=$(absolute_path "$ANDROID_NDK_LEGACY_SYSROOT")
    gcc=$r10/toolchains/arm-linux-androideabi-4.9/prebuilt/$host
fi

ffroot=$stage/ff-$arch
ffout=$ffroot/output
if [[ ${1:-} == --rebuild-ffmpeg ]]; then
    shift
    export ANDROID_NDK=$r30 IJK_NDK_R30_TRIM_FILTER_BSF=1
    if [[ $api != 21 ]]; then
        export ANDROID_NDK_LEGACY_SYSROOT=$r10
    fi
    unset IJK_NDK_R30_API3_ARMEABI IJK_NDK_R30_API3_ARMV6_DISPATCH IJK_NDK_R30_API8 IJK_NDK_R30_API9
    cd "$root/android/contrib"
    case "$arch" in
        armv5) export IJK_NDK_R30_API3_ARMEABI=1 IJK_NDK_R30_API3_ARMV6_DISPATCH=1 ;;
        armv7a) export "$api_flag=1" ;;
    esac
    bash tools/ffmpeg/build-clang.sh "$arch" "$ffroot"
fi
if [[ ! -f "$ffout/libijkffmpeg.so" ]]; then
    echo "Missing $ffout/libijkffmpeg.so; pass --rebuild-ffmpeg" >&2
    exit 1
fi
config=$ffout/include/libffmpeg/config.h
if ! grep -qx '#define CONFIG_AVFILTER 0' "$config"; then
    echo 'Expected trimmed FFmpeg; pass --rebuild-ffmpeg' >&2
    exit 1
fi
for decoder in MPEG4 H263 AMRNB; do
    if ! grep -qx "#define CONFIG_${decoder}_DECODER $IJK_FFMPEG_BILICLASSIC" "$config"; then
        echo "Unexpected $decoder decoder setting; pass --rebuild-ffmpeg" >&2
        exit 1
    fi
done
if [[ -n ${IJK_WOLFSSL_ROOT:-} ]]; then
    grep -qx '#define CONFIG_WOLFSSL 1' "$config" || {
        echo 'Expected native WolfSSL; pass --rebuild-ffmpeg' >&2
        exit 1
    }
elif grep -qx '#define CONFIG_WOLFSSL 1' "$config"; then
    echo 'Expected external TLS FFmpeg; pass --rebuild-ffmpeg' >&2
    exit 1
fi

module_root=$root/android/ijkplayer/ijkplayer-$arch/src/main
jni=$module_root/jni
profiler_dummy=$root/ijkprof/android-ndk-profiler-dummy/jni
[[ -f "$profiler_dummy/Android.mk" ]] || {
    echo "Missing dummy profiler module: $profiler_dummy" >&2
    exit 1
}
cd "$jni"
profiler_module=$jni/android-ndk-prof
if [[ -L $profiler_module ]]; then
    rm -f "$profiler_module"
fi
if [[ ! -d $profiler_module ]]; then
    mkdir -p "$profiler_module"
fi
if [[ ! -f $profiler_module/Android.mk ]]; then
    cp "$profiler_dummy/Android.mk" "$profiler_module/Android.mk"
    cp "$profiler_dummy/prof.c" "$profiler_module/prof.c"
    cp "$profiler_dummy/prof.h" "$profiler_module/prof.h"
fi
if [[ ! -f $profiler_module/prof.c || ! -f $profiler_module/prof.h ]]; then
    echo "Invalid profiler module path: $jni/android-ndk-prof" >&2
    exit 1
fi
cd "$module_root"
args=(-j6 "APP_ABI=$abi" "APP_PLATFORM=android-$api" "MY_APP_FFMPEG_OUTPUT_PATH=$ffout"
      "MY_APP_FFMPEG_INCLUDE_PATH=$ffout/include" "NDK_OUT=$stage/obj-gc-$abi" "NDK_LIBS_OUT=$stage/out-$abi")
if [[ $arch == arm64 ]]; then
    bash "$r30/build/ndk-build" "${args[@]}" IJK_NDK_R30=1 "$@"
else
    # r10e's makefiles and sysroot preserve the armeabi/API 3 and API 8/9
    # targets. Override both compiler drivers so that Clang/LLD build the SOs.
    # In particular, section GC drops unreferenced libyuv conversion paths.
    link="-nostdlib -Wl,--gc-sections,--hash-style=sysv,-z,max-page-size=16384 -L$gcc/lib/gcc/arm-linux-androideabi/4.9 -lc -lm -ldl"
    if [[ $host == windows-x86_64 ]]; then
        ANDROID_NDK=$r10 bash "$root/android/tools/prepare-msys2-ndk.sh"
    fi
    api_args=()
    if [[ $arch == armv7a ]]; then api_args+=("$api_flag=1"); fi
    bash "$r10/ndk-build" "${args[@]}" IJK_NDK_R30=0 "${api_args[@]}" "TARGET_CC=$llvm/clang --target=$triple $cpu" \
        "TARGET_CXX=$llvm/clang++ --target=$triple $cpu -std=gnu++11" "TARGET_STRIP=$llvm/llvm-strip" \
        "APP_CFLAGS=-Oz -g0 -ffast-math -fstrict-aliasing -ffunction-sections -fdata-sections -DANDROID -DNDEBUG $cpu" \
        "APP_LDFLAGS=$link" "$@"
fi
