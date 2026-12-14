#! /usr/bin/env bash
# Build the vendored FFmpeg 4.4.8 port for one Android ABI.
#
# Internal backend for compile-ffmpeg.sh.
#
# Output follows the paths used by the existing IJK JNI makefiles:
#   build/ffmpeg-<arch>/output/libijkffmpeg.so
#   build/ffmpeg-<arch>/output/include/...
set -euo pipefail

FF_ARCH=${1:?Use compile-ffmpeg.sh}
ARCH_ROOT=${2:?Use compile-ffmpeg.sh}

FF_BUILD_ROOT=$(pwd)
FF_SOURCE=$FF_BUILD_ROOT/ffmpeg-4.4.8
TOOLS=$FF_BUILD_ROOT/tools
export PATH="$TOOLS:/usr/bin:/bin:$PATH"

if [ ! -f "$FF_SOURCE/configure" ]; then
    echo "Missing vendored FFmpeg source: $FF_SOURCE" >&2
    exit 1
fi

native_path() {
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) cygpath -am "$1" ;;
        *) printf '%s\n' "$1" ;;
    esac
}

. "$FF_BUILD_ROOT/../../config/module-lite.sh"

XML_SOURCE=$FF_BUILD_ROOT/libxml2-lite
EXTRA_ARGS=()
mapfile -t EXTRA_ARGS < "$TOOLS/ffmpeg/lite-extra.args"

PLATFORM=21
CROSS_PREFIX=
CC_BIN=
AR_BIN=
STRIP_BIN=
ARCH_FLAGS=""
EXTRA_CFLAGS=""
PERFORMANCE_MAKEFILE=""
RISCV=0
WOLFSSL_LIB=
WOLFSSL_CFLAGS=
WOLFSSL_ROOT=

case "$FF_ARCH" in
    armv5)
        PLATFORM=3
        CROSS_PREFIX=arm-linux-androideabi
        TOOLCHAIN_NAME=${CROSS_PREFIX}-4.9
        ARCH_FLAGS="--arch=arm --enable-vfp --disable-vfpv3 --disable-neon --enable-decoder=aac_fixed"
        EXTRA_CFLAGS="-march=armv6 -mtune=arm1136jf-s -mfpu=vfp -mfloat-abi=softfp -DBILICLASSIC_RUNTIME_VFP=1"
        PERFORMANCE_MAKEFILE="-f $TOOLS/armv6-runtime-4.4.8.mk"
        ;;
    armv7a)
        PLATFORM=9
        CROSS_PREFIX=arm-linux-androideabi
        TOOLCHAIN_NAME=${CROSS_PREFIX}-4.9
        ARCH_FLAGS="--arch=arm --cpu=cortex-a8 --enable-neon --enable-thumb"
        EXTRA_CFLAGS="-march=armv7-a -mcpu=cortex-a8 -mfpu=vfpv3-d16 -mfloat-abi=softfp -mthumb"
        ;;
    arm64)
        PLATFORM=21
        CROSS_PREFIX=aarch64-linux-android
        TOOLCHAIN_NAME=${CROSS_PREFIX}-4.9
        ARCH_FLAGS="--arch=aarch64"
        ;;
    x86)
        PLATFORM=9
        CROSS_PREFIX=i686-linux-android
        TOOLCHAIN_NAME=x86-4.9
        ARCH_FLAGS="--arch=x86 --cpu=i686 --disable-asm --disable-inline-asm --disable-x86asm"
        ;;
    x86_64)
        PLATFORM=21
        CROSS_PREFIX=x86_64-linux-android
        TOOLCHAIN_NAME=${CROSS_PREFIX}-4.9
        ARCH_FLAGS="--arch=x86_64 --disable-asm --disable-x86asm"
        ;;
    mips)
        PLATFORM=9
        CROSS_PREFIX=mipsel-linux-android
        TOOLCHAIN_NAME=${CROSS_PREFIX}-4.9
        ARCH_FLAGS="--arch=mips --cpu=mips32r2 --disable-mipsfpu --disable-mipsdsp --disable-mipsdspr2"
        EXTRA_CFLAGS="-mips32r2 -msoft-float"
        ;;
    mips64)
        PLATFORM=21
        CROSS_PREFIX=mips64el-linux-android
        TOOLCHAIN_NAME=${CROSS_PREFIX}-4.9
        # r6 removed lwl/lwr; 4.4.8 cannot detect HAVE_MIPS64R6 with this NDK.
        ARCH_FLAGS="--arch=mips64 --cpu=mips64r6 --disable-asm --disable-inline-asm"
        EXTRA_CFLAGS="-march=mips64r6"
        ;;
    riscv64)
        PLATFORM=35
        RISCV=1
        ARCH_FLAGS="--arch=c --disable-asm --disable-inline-asm"
        ;;
    *)
        echo "Unknown arch: $FF_ARCH" >&2
        exit 1
        ;;
esac
if [ "$FF_ARCH" = armv7a ] && [ "${IJK_FFMPEG_BILICLASSIC:-0}" = 1 ]; then
    PLATFORM=8
fi

BUILD_DIR=$ARCH_ROOT/ff448
PREFIX=$ARCH_ROOT/output
mkdir -p "$ARCH_ROOT" "$PREFIX"

if [ "$RISCV" = 1 ]; then
    : "${ANDROID_NDK_RISCV:?Set ANDROID_NDK_RISCV to an NDK that supports riscv64}"
    LLVM=$ANDROID_NDK_RISCV/toolchains/llvm/prebuilt/windows-x86_64
    case "$(uname -s)" in
        Linux*) LLVM=${LLVM/windows-x86_64/linux-x86_64} ;;
        Darwin*) LLVM=${LLVM/windows-x86_64/darwin-x86_64} ;;
    esac
    export PATH="$LLVM/bin:/usr/bin:/bin:$PATH"
    CC_BIN=$LLVM/bin/riscv64-linux-android35-clang
    AR_BIN=llvm-ar
    STRIP_BIN=llvm-strip
    SYSROOT=$LLVM/sysroot
    TOOL_FLAGS=(--cc="$CC_BIN" --ar="$AR_BIN" --nm=llvm-nm --ranlib=llvm-ranlib --strip="$STRIP_BIN")
else
    : "${ANDROID_NDK:?Set ANDROID_NDK to NDK r10e}"
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) ANDROID_NDK=$(cygpath -au "$ANDROID_NDK") ;;
    esac
    TOOLCHAIN=$ARCH_ROOT/toolchain-android-$PLATFORM
    if [ ! -f "$TOOLCHAIN/touch" ]; then
        "$ANDROID_NDK/build/tools/make-standalone-toolchain.sh" \
            --platform=android-$PLATFORM \
            --toolchain=$TOOLCHAIN_NAME \
            --install-dir="$TOOLCHAIN"
        touch "$TOOLCHAIN/touch"
    fi
    export PATH="$TOOLCHAIN/bin:/usr/bin:/bin:$PATH"
    CC_BIN=$CROSS_PREFIX-gcc
    AR_BIN=$CROSS_PREFIX-ar
    STRIP_BIN=$CROSS_PREFIX-strip
    SYSROOT=$TOOLCHAIN/sysroot
    TOOL_FLAGS=(--cross-prefix="$CROSS_PREFIX-")
fi
SYSROOT=$(native_path "$SYSROOT")
PREFIX=$(native_path "$PREFIX")
if [ "$RISCV" = 1 ]; then
    CC_BIN=$(native_path "$CC_BIN")
fi

if [ -n "${IJK_WOLFSSL_ROOT:-}" ]; then
    WOLFSSL_ROOT=$IJK_WOLFSSL_ROOT
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) WOLFSSL_ROOT=$(cygpath -u "$WOLFSSL_ROOT") ;;
    esac
    WOLFSSL_BUILD=$ARCH_ROOT/wolfssl
    export IJK_WOLFSSL_API=$PLATFORM
    WOLFSSL_ABI_FLAGS=()
    case "$FF_ARCH" in
        armv5) WOLFSSL_ABI_FLAGS=(-march=armv5te -mfloat-abi=soft -msoft-float) ;;
        armv7a) WOLFSSL_ABI_FLAGS=(-march=armv7-a -mfloat-abi=softfp -mfpu=vfpv3-d16 -mthumb) ;;
        mips) WOLFSSL_ABI_FLAGS=(-mips32r2 -msoft-float) ;;
        mips64) WOLFSSL_ABI_FLAGS=(-march=mips64r6) ;;
    esac
    bash "$TOOLS/ffmpeg/build-wolfssl.sh" "$WOLFSSL_ROOT" "$CC_BIN" "$AR_BIN" \
        "$SYSROOT" "$WOLFSSL_BUILD" "${WOLFSSL_ABI_FLAGS[@]}"
    WOLFSSL_LIB=$WOLFSSL_BUILD/libwolfssl.a
    WOLFSSL_CFLAGS="-DWOLFSSL_USER_SETTINGS -I$WOLFSSL_BUILD/config -I$WOLFSSL_ROOT"
    COMMON_FF_CFG_FLAGS+=" --enable-wolfssl"
    export IJK_WOLFSSL_LIB=$WOLFSSL_LIB
fi

XML_PREFIX=$BUILD_DIR/xml-lite
mkdir -p "$XML_PREFIX/lib" "$XML_PREFIX/include/libxml2"
cp -R "$XML_SOURCE/libxml" "$XML_PREFIX/include/libxml2/"
export IJK_PKG_CONFIG_PREFIX=$XML_PREFIX

xml_cc=("$CC_BIN")
[ "$RISCV" = 1 ] && xml_cc=(bash "$CC_BIN")
xml_flags=(-fPIC -Os)
if [ "$FF_ARCH" = armv5 ]; then
    xml_flags+=(-march=armv5te -mfloat-abi=soft)
fi
"${xml_cc[@]}" --sysroot="$SYSROOT" "${xml_flags[@]}" -I"$XML_SOURCE" \
    -c "$XML_SOURCE/parser.c" -o "$XML_PREFIX/lib/parser.o"
"$AR_BIN" crs "$XML_PREFIX/lib/libxml2.a" "$XML_PREFIX/lib/parser.o"

cd "$BUILD_DIR"
CONFIG_KEY=$(printf '%s\n' "$COMMON_FF_CFG_FLAGS" "$ARCH_FLAGS" "$EXTRA_CFLAGS" "$SYSROOT" "$WOLFSSL_ROOT" "$WOLFSSL_CFLAGS" "${EXTRA_ARGS[@]}" "${TOOL_FLAGS[@]}" | cksum)
if [ ! -f ffbuild/config.mak ] || [ ! -f ffbuild/ff448-key ] ||
   [ "$(cat ffbuild/ff448-key)" != "$CONFIG_KEY" ]; then
    bash "$FF_SOURCE/configure" $COMMON_FF_CFG_FLAGS \
        --target-os=linux --enable-cross-compile --sysroot="$SYSROOT" \
        --prefix="$PREFIX" --enable-pic --enable-small --disable-debug \
        --disable-autodetect --enable-libxml2 \
        --pkg-config="$TOOLS/arm-linux-androideabi-pkg-config" \
        --extra-cflags="-DANDROID -DNDEBUG -Os -ffunction-sections -fdata-sections $EXTRA_CFLAGS $WOLFSSL_CFLAGS" \
        "${TOOL_FLAGS[@]}" $ARCH_FLAGS "${EXTRA_ARGS[@]}" \
        > configure.log 2>&1 || { tail -n 30 configure.log; exit 1; }
    printf '%s\n' "$CONFIG_KEY" > ffbuild/ff448-key
fi

for component in FLV_DEMUXER DASH_DEMUXER LIBXML2 MOV_MUXER MP4_MUXER H264_DECODER AAC_DECODER HEVC_DECODER; do
    grep -qx "#define CONFIG_${component} 1" config.h || {
        echo "FFmpeg 4.4.8 is missing CONFIG_${component}" >&2
        exit 1
    }
done
if [ -n "$WOLFSSL_LIB" ]; then
    grep -qx '#define CONFIG_WOLFSSL 1' config.h || {
        echo 'WolfSSL TLS backend requested but CONFIG_WOLFSSL is not enabled' >&2
        exit 1
    }
fi
if [ "$FF_ARCH" = armv5 ]; then
    grep -qx '#define CONFIG_AAC_FIXED_DECODER 1' config.h
    grep -qx '#define HAVE_VFP 1' config.h
fi
if grep -E '^#define CONFIG_.*VP9.* 1$' config.h; then
    echo "Unexpected VP9 component in the lite build" >&2
    exit 1
fi

JOBS=${IJK_MAKE_FLAG:-}
if [ -z "$JOBS" ]; then
    if command -v nproc >/dev/null 2>&1; then
        JOBS=-j$(nproc)
    else
        JOBS=-j8
    fi
fi

make $PERFORMANCE_MAKEFILE $JOBS > make.log 2>&1 || { tail -n 40 make.log; exit 1; }
make $PERFORMANCE_MAKEFILE install > install.log 2>&1 || { tail -n 40 install.log; exit 1; }
mkdir -p "$PREFIX/include/libffmpeg"
cp -f config.h "$PREFIX/include/libffmpeg/config.h"

link_cc=("$CC_BIN")
[ "$RISCV" = 1 ] && link_cc=(bash "$CC_BIN")
map=$(native_path "$TOOLS/ijklite-exports-union.map")
"${link_cc[@]}" --sysroot="$SYSROOT" -shared \
    -Wl,--no-undefined,-z,noexecstack,-z,text,--gc-sections \
    "-Wl,--version-script=$map" -Wl,-soname,libijkffmpeg.so \
    -Wl,--whole-archive "$PREFIX"/lib/libav*.a "$PREFIX"/lib/libsw*.a -Wl,--no-whole-archive \
    "$XML_PREFIX/lib/libxml2.a" ${WOLFSSL_LIB:+"$WOLFSSL_LIB"} -lm -lz -pthread \
    -o "$PREFIX/libijkffmpeg.so" > link.log 2>&1 || { tail -n 40 link.log; exit 1; }
"$STRIP_BIN" --strip-unneeded -o "$PREFIX/libijkffmpeg.so.tmp" "$PREFIX/libijkffmpeg.so"
mv -f "$PREFIX/libijkffmpeg.so.tmp" "$PREFIX/libijkffmpeg.so"

ls -l "$PREFIX/libijkffmpeg.so"
