#!/usr/bin/env bash
# Internal R30 backend for compile-ffmpeg.sh.
set -euo pipefail

FF_ARCH=${1:?Use compile-ffmpeg.sh}
ARCH_ROOT=${2:?Use compile-ffmpeg.sh}
API=21
API8_EXPERIMENT=0
API9_EXPERIMENT=0
API3_EXPERIMENT=0
RISCV_EXPERIMENT=0
TRIM_FILTER_BSF=${IJK_NDK_R30_TRIM_FILTER_BSF:-0}
LTO_MODE=${IJK_NDK_R30_LTO:-off}
LTO_FLAGS=()
COLD_THUMB=${IJK_NDK_R30_COLD_THUMB:-0}
LINK_VARIANT_FLAGS=()
LINK_SUFFIX=
if [ "${IJK_NDK_R30_LOCAL_CALLS:-0}" = 1 ]; then
    LINK_VARIANT_FLAGS=(-Wl,-Bsymbolic-functions,--icf=safe)
    LINK_SUFFIX=-local-calls
fi
if [ "$COLD_THUMB" = 1 ] && { [ "$FF_ARCH" != armv5 ] || [ "$LTO_MODE" != off ]; }; then
    echo 'Cold Thumb requires the non-LTO armeabi build' >&2; exit 2
fi
RUNTIME_FLAGS=()
RUNTIME_DEFS=()
FLOAT_AAC_FLAGS=()
FIXED_AAC_FLAGS=()
LEGACY_RUNTIME_ARCHIVES=()
CONFIG_CPU_FLAGS=()
API3_H264_FLAGS=()
API3_HOT_O3=${IJK_NDK_R30_API3_H264_O3:-0}
API3_HOT_O2=${IJK_NDK_R30_API3_H264_O2:-0}
API3_ARMV6_DISPATCH=${IJK_NDK_R30_API3_ARMV6_DISPATCH:-0}
ARMV6_OBJECTS=()
EXTRA_LINK_FLAGS=()
FF_BUILD_ROOT=$(pwd)
FF_SOURCE=$FF_BUILD_ROOT/ffmpeg-4.4.8
TOOLS=$FF_BUILD_ROOT/tools
XML_SOURCE=$FF_BUILD_ROOT/libxml2-lite
export PATH="$TOOLS:/usr/bin:/bin:$PATH"

case "$FF_ARCH" in
    armv5) TRIPLE=arm-linux-androideabi; FF_ARCH_FLAGS=(--arch=arm --cpu=armv5te --disable-armv6 --disable-armv6t2 --disable-vfp --disable-neon) ;;
    arm64) TRIPLE=aarch64-linux-android; FF_ARCH_FLAGS=(--arch=aarch64) ;;
    armv7a) TRIPLE=armv7a-linux-androideabi; FF_ARCH_FLAGS=(--arch=arm --cpu=cortex-a8 --enable-neon --enable-thumb) ;;
    riscv64) TRIPLE=riscv64-linux-android; API=35; RISCV_EXPERIMENT=1; FF_ARCH_FLAGS=(--arch=c --disable-asm --disable-inline-asm) ;;
    x86) TRIPLE=i686-linux-android; FF_ARCH_FLAGS=(--arch=x86 --cpu=i686 --disable-asm --disable-inline-asm --disable-x86asm) ;;
    x86_64) TRIPLE=x86_64-linux-android; FF_ARCH_FLAGS=(--arch=x86_64 --disable-asm --disable-x86asm) ;;
    mips) TRIPLE=mipsel-linux-android; API=9; FF_ARCH_FLAGS=(--arch=mips --cpu=mips32 --disable-asm --disable-inline-asm); RUNTIME_FLAGS=(-march=mips32 -mhard-float -mfp32) ;;
    mips64) TRIPLE=mips64el-linux-android; FF_ARCH_FLAGS=(--arch=mips64 --cpu=mips64r6 --disable-asm --disable-inline-asm); RUNTIME_FLAGS=(-march=mips64r6 -mhard-float) ;;
    *) echo "Unsupported architecture: $FF_ARCH" >&2; exit 2 ;;
esac
case "$LTO_MODE:$FF_ARCH" in
    off:*) ;;
    full:armv7a|thin:arm64|thin:x86|thin:x86_64|full:arm64|full:x86|full:x86_64) LTO_FLAGS=(-flto="$LTO_MODE") ;;
    *) echo 'Unsupported LTO mode for this ABI' >&2; exit 2 ;;
esac

: "${ANDROID_NDK:?Set ANDROID_NDK to NDK r30}"
case "$(uname -s)" in
    MSYS*|MINGW*|CYGWIN*) ANDROID_NDK=$(cygpath -u "$ANDROID_NDK") ;;
esac
if [ "${IJK_NDK_R30_API3_ARMEABI:-0}" = 1 ] && { [ "${IJK_NDK_R30_API8:-0}" = 1 ] || [ "${IJK_NDK_R30_API9:-0}" = 1 ]; }; then
    echo "Choose only one legacy API experiment" >&2
    exit 2
fi
if [ "${IJK_NDK_R30_API8:-0}" = 1 ] && [ "${IJK_NDK_R30_API9:-0}" = 1 ]; then
    echo "Choose only one of API 8 or API 9 for armeabi-v7a" >&2
    exit 2
fi
if [ "$RISCV_EXPERIMENT" = 1 ]; then
    : "${ANDROID_NDK_RISCV_SYSROOT:?Set ANDROID_NDK_RISCV_SYSROOT to an API 35+ RISC-V sysroot, e.g. NDK r27d/toolchains/llvm/prebuilt/windows-x86_64/sysroot}"
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) ANDROID_NDK_RISCV_SYSROOT=$(cygpath -u "$ANDROID_NDK_RISCV_SYSROOT") ;;
    esac
    SYSROOT_RISCV=$ANDROID_NDK_RISCV_SYSROOT
    [ -f "$SYSROOT_RISCV/usr/lib/riscv64-linux-android/$API/libc.so" ] || {
        echo "RISC-V API $API libc stub missing in $SYSROOT_RISCV" >&2
        exit 1
    }
    LEGACY_SYSROOT=$SYSROOT_RISCV
fi
if [ "${IJK_NDK_R30_API3_ARMEABI:-0}" = 1 ]; then
    [ "$FF_ARCH" = armv5 ] || {
        echo "The API 3 armeabi experiment must use the armv5 target" >&2
        exit 2
    }
    FF_ARCH_FLAGS=(--arch=arm --cpu=armv5te --disable-armv6 --disable-armv6t2 --disable-neon)
    : "${ANDROID_NDK_LEGACY_SYSROOT:?Set ANDROID_NDK_LEGACY_SYSROOT to the NDK r10e root}"
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) ANDROID_NDK_LEGACY_SYSROOT=$(cygpath -u "$ANDROID_NDK_LEGACY_SYSROOT") ;;
    esac
    LEGACY_SYSROOT=$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-3/arch-arm
    [ -d "$LEGACY_SYSROOT/usr/include" ] && [ -f "$LEGACY_SYSROOT/usr/lib/libc.so" ] || {
        echo "Missing Android 3 ARM sysroot in $LEGACY_SYSROOT" >&2
        exit 1
    }
    API=3
    API3_EXPERIMENT=1
    RUNTIME_FLAGS=(-march=armv5te -mfloat-abi=soft -msoft-float)
    RUNTIME_DEFS=(-DBILICLASSIC_RUNTIME_VFP=1 -DBILICLASSIC_LEGACY_PTHREAD_ONCE=1)
    FLOAT_AAC_FLAGS=(-O3 -mfpu=vfp -mfloat-abi=softfp)
    FIXED_AAC_FLAGS=(-O3)
    # Let configure build the VFPv2 assembly dispatch objects. The Makefile
    # below strips this probe flag from every ordinary C object.
    CONFIG_CPU_FLAGS=(-mfpu=vfp)
    if [ "$API3_HOT_O3" = 1 ]; then
        API3_H264_FLAGS=(-O3)
    elif [ "$API3_HOT_O3" != 0 ]; then
        echo "IJK_NDK_R30_API3_H264_O3 must be 0 or 1" >&2
        exit 2
    fi
    if [ "$API3_HOT_O2" = 1 ] && [ "$API3_HOT_O3" = 1 ]; then
        echo "Choose only one API 3 H264 optimization schedule" >&2
        exit 2
    fi
    if [ "$API3_HOT_O2" != 0 ] && [ "$API3_HOT_O2" != 1 ]; then
        echo "IJK_NDK_R30_API3_H264_O2 must be 0 or 1" >&2
        exit 2
    fi
    if [ "$API3_HOT_O2" = 1 ]; then API3_H264_FLAGS=(-O2); fi
    if [ "$API3_ARMV6_DISPATCH" = 1 ]; then
        RUNTIME_DEFS+=(-DBILICLASSIC_R30_ARMV6_DISPATCH=1)
        ARMV6_OBJECTS=(libavcodec/arm/h264qpel_runtime_armv6.o
            libavcodec/arm/h264chroma_runtime_armv6.o
            libavcodec/arm/h264qpel_filter_armv6.o libavcodec/arm/h264idct_armv6.o)
        EXTRA_LINK_FLAGS=(-nodefaultlibs -Wl,--hash-style=sysv)
    elif [ "$API3_ARMV6_DISPATCH" != 0 ]; then
        echo "IJK_NDK_R30_API3_ARMV6_DISPATCH must be 0 or 1" >&2
        exit 2
    fi
elif [ "${IJK_NDK_R30_API8:-0}" = 1 ]; then
    [ "$FF_ARCH" = armv7a ] || {
        echo "The API 8 sysroot experiment is only available for armv7a" >&2
        exit 2
    }
    : "${ANDROID_NDK_LEGACY_SYSROOT:?Set ANDROID_NDK_LEGACY_SYSROOT to the NDK r10e root}"
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) ANDROID_NDK_LEGACY_SYSROOT=$(cygpath -u "$ANDROID_NDK_LEGACY_SYSROOT") ;;
    esac
    LEGACY_SYSROOT=$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-8/arch-arm
    [ -d "$LEGACY_SYSROOT/usr/include" ] && [ -f "$LEGACY_SYSROOT/usr/lib/libc.so" ] || {
        echo "Missing Android 8 ARM sysroot in $LEGACY_SYSROOT" >&2
        exit 1
    }
    API=8
    API8_EXPERIMENT=1
    RUNTIME_FLAGS=(-march=armv7-a -mfloat-abi=softfp)
    RUNTIME_DEFS=(-DBILICLASSIC_LEGACY_PTHREAD_ONCE=1)
elif [ "${IJK_NDK_R30_API9:-0}" = 1 ]; then
    [ "$FF_ARCH" = armv7a ] || {
        echo "The API 9 sysroot profile is only available for armv7a" >&2
        exit 2
    }
    : "${ANDROID_NDK_LEGACY_SYSROOT:?Set ANDROID_NDK_LEGACY_SYSROOT to the NDK r10e root}"
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) ANDROID_NDK_LEGACY_SYSROOT=$(cygpath -u "$ANDROID_NDK_LEGACY_SYSROOT") ;;
    esac
    LEGACY_SYSROOT=$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-9/arch-arm
    [ -d "$LEGACY_SYSROOT/usr/include" ] && [ -f "$LEGACY_SYSROOT/usr/lib/libc.so" ] || {
        echo "Missing Android 9 ARM sysroot in $LEGACY_SYSROOT" >&2
        exit 1
    }
    API=9
    API9_EXPERIMENT=1
    RUNTIME_FLAGS=(-march=armv7-a -mfloat-abi=softfp)
fi
if [ ! -f "$FF_SOURCE/configure" ] || [ ! -f "$XML_SOURCE/parser.c" ]; then
    echo "Missing FFmpeg 4.4.8 or libxml2-lite sources under $FF_BUILD_ROOT" >&2
    exit 1
fi

REVISION=$(sed -n 's/^Pkg.Revision = //p' "$ANDROID_NDK/source.properties" | head -n 1)
if [ -z "$REVISION" ] || [ "${REVISION%%.*}" -lt 30 ]; then
    echo "Expected NDK r30 or newer; found '${REVISION:-unknown}'" >&2
    exit 1
fi

HOST_TAG=windows-x86_64
case "$(uname -s)" in
    Linux*) HOST_TAG=linux-x86_64 ;;
    Darwin*) HOST_TAG=darwin-x86_64 ;;
esac
LLVM=$ANDROID_NDK/toolchains/llvm/prebuilt/$HOST_TAG
CC=$LLVM/bin/clang
case "$FF_ARCH" in
    mips|mips64)
        : "${IJK_NDK_R30_MIPS_BIN:?Set IJK_NDK_R30_MIPS_BIN to custom R30 Clang/LLD bin}"
        : "${ANDROID_NDK_LEGACY_SYSROOT:?Set ANDROID_NDK_LEGACY_SYSROOT to the NDK r10e root}"
        case "$(uname -s)" in
            MSYS*|MINGW*|CYGWIN*)
                IJK_NDK_R30_MIPS_BIN=$(cygpath -u "$IJK_NDK_R30_MIPS_BIN")
                ANDROID_NDK_LEGACY_SYSROOT=$(cygpath -u "$ANDROID_NDK_LEGACY_SYSROOT") ;;
        esac
        CC=$IJK_NDK_R30_MIPS_BIN/clang
        LEGACY_SYSROOT=$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-$API/arch-$FF_ARCH
        LEGACY_LIBGCC=$ANDROID_NDK_LEGACY_SYSROOT/toolchains/$TRIPLE-4.9/prebuilt/$HOST_TAG/lib/gcc/$TRIPLE/4.9/libgcc.a
        [ -d "$LEGACY_SYSROOT/usr/include" ] && [ -f "$LEGACY_LIBGCC" ] || {
            echo "Missing r10e sysroot or compiler runtime for $FF_ARCH" >&2; exit 1;
        }
        RUNTIME_DEFS=(-DBILICLASSIC_MIPS_LEGACY_SYSROOT=1)
        EXTRA_LINK_FLAGS=(-nodefaultlibs -Wl,--hash-style=sysv)
        # These legacy libgcc unwind records contain absolute relocations that
        # LLD cannot put in a shared object. Keep the arithmetic helpers only
        # as needed, with the original archive left intact.
        mkdir -p "$ARCH_ROOT/runtime"
        "$LLVM/bin/llvm-objcopy" --remove-section=.eh_frame \
            "$LEGACY_LIBGCC" "$ARCH_ROOT/runtime/libgcc.a"
        LEGACY_LIBGCC=$ARCH_ROOT/runtime/libgcc.a
        ;;
esac
if [ -f "$CC.exe" ]; then CC=$CC.exe; fi
if [ "$API3_EXPERIMENT" = 1 ]; then
    LEGACY_LIBGCC=$ANDROID_NDK_LEGACY_SYSROOT/toolchains/arm-linux-androideabi-4.9/prebuilt/$HOST_TAG/lib/gcc/arm-linux-androideabi/4.9/libgcc.a
    [ -f "$LEGACY_LIBGCC" ] || { echo "Missing ARMv5TE libgcc: $LEGACY_LIBGCC" >&2; exit 1; }
    # r30 compiler-rt's ARM float-conversion helpers are built for VFPv3/ARMv7.
    # Pull the API-era ARMv5TE soft-float helpers first so the VFPv2 AAC objects
    # never inherit those higher-ISA routines.
    LEGACY_RUNTIME_ARCHIVES=("$LEGACY_LIBGCC")
fi
TARGET_FLAGS="--target=${TRIPLE}${API}"
case "$FF_ARCH" in
    mips|mips64) TARGET_FLAGS+=" -nodefaultlibs -fuse-ld=lld -B$IJK_NDK_R30_MIPS_BIN" ;;
esac
if [ "$API8_EXPERIMENT" = 1 ]; then
    # API 8's legacy headers lack declarations needed by current Clang; use
    # the unified r30 headers while linking against the r10e API 8 crt/stubs.
    RUNTIME_FLAGS+=(-isystem "$LLVM/sysroot/usr/include" \
        -isystem "$LLVM/sysroot/usr/include/arm-linux-androideabi")
fi
AR=$LLVM/bin/llvm-ar
NM=$LLVM/bin/llvm-nm
RANLIB=$LLVM/bin/llvm-ranlib
STRIP=$LLVM/bin/llvm-strip
SYSROOT=${LEGACY_SYSROOT:-$LLVM/sysroot}
for tool in "$CC" "$AR" "$NM" "$RANLIB" "$STRIP"; do
    [ -x "$tool" ] || { echo "Missing NDK tool: $tool" >&2; exit 1; }
done

. "$FF_BUILD_ROOT/../../config/module-lite.sh"
R30_FF_CFG_FLAGS=$COMMON_FF_CFG_FLAGS
WOLFSSL_LIB=
WOLFSSL_CFLAGS=
WOLFSSL_ROOT=
if [ -n "${IJK_WOLFSSL_ROOT:-}" ]; then
    WOLFSSL_ROOT=$IJK_WOLFSSL_ROOT
    case "$(uname -s)" in
        MSYS*|MINGW*|CYGWIN*) WOLFSSL_ROOT=$(cygpath -u "$WOLFSSL_ROOT") ;;
    esac
    WOLFSSL_BUILD=$ARCH_ROOT/wolfssl
    export IJK_WOLFSSL_API=$API
    bash "$TOOLS/ffmpeg/build-wolfssl.sh" "$WOLFSSL_ROOT" "$CC" "$AR" \
        "$SYSROOT" "$WOLFSSL_BUILD" "--target=${TRIPLE}${API}" "${RUNTIME_FLAGS[@]}"
    WOLFSSL_LIB=$WOLFSSL_BUILD/libwolfssl.a
    WOLFSSL_CFLAGS="-DWOLFSSL_USER_SETTINGS -I$WOLFSSL_BUILD/config -I$WOLFSSL_ROOT"
    R30_FF_CFG_FLAGS+=" --enable-wolfssl"
    export IJK_WOLFSSL_LIB=$WOLFSSL_LIB
fi
EXTRA_ARGS=()
if [ "$TRIM_FILTER_BSF" = 1 ]; then
    mapfile -t EXTRA_ARGS < "$TOOLS/ffmpeg/lite-extra.args"
    R30_FF_CFG_FLAGS+=" --disable-avfilter"
    for extra_arg in "${EXTRA_ARGS[@]}"; do
        R30_FF_CFG_FLAGS+=" $extra_arg"
    done
fi
if [ "$API3_EXPERIMENT" = 1 ]; then
    R30_FF_CFG_FLAGS+=" --enable-decoder=aac_fixed"
fi
BUILD_DIR=$ARCH_ROOT/ff448
PREFIX=$ARCH_ROOT/output
XML_PREFIX=$BUILD_DIR/xml-lite
mkdir -p "$BUILD_DIR" "$PREFIX" "$XML_PREFIX/lib" "$XML_PREFIX/include/libxml2"
cp -R "$XML_SOURCE/libxml" "$XML_PREFIX/include/libxml2/"
export IJK_PKG_CONFIG_PREFIX=$XML_PREFIX

"$CC" $TARGET_FLAGS --sysroot="$SYSROOT" -Oz -fPIC "${RUNTIME_FLAGS[@]}" -I"$XML_SOURCE" \
    -c "$XML_SOURCE/parser.c" -o "$XML_PREFIX/lib/parser.o"
"$AR" crs "$XML_PREFIX/lib/libxml2.a" "$XML_PREFIX/lib/parser.o"
API8_OBJECTS=()
if [ "$API8_EXPERIMENT" = 1 ]; then
    "$CC" $TARGET_FLAGS --sysroot="$SYSROOT" -Oz -fPIC "${RUNTIME_FLAGS[@]}" \
        -c "$TOOLS/api8-atof.c" -o "$XML_PREFIX/lib/api8-atof.o"
    API8_OBJECTS+=("$XML_PREFIX/lib/api8-atof.o")
fi

cd "$BUILD_DIR"
if [ -f ffbuild/ff448-r30-lto-mode ]; then
    [ "$(cat ffbuild/ff448-r30-lto-mode)" = "$LTO_MODE" ] || {
        echo 'Use a separate output directory for each LTO mode' >&2; exit 2;
    }
elif [ -f ffbuild/config.mak ] && [ "$LTO_MODE" != off ]; then
    echo 'Use a fresh output directory for LTO' >&2
    exit 2
fi
mkdir -p ffbuild
printf '%s\n' "$LTO_MODE" > ffbuild/ff448-r30-lto-mode
MIPS_CONFIG_LINK_FLAGS=
MAX_PAGE_SIZE=16384
case "$FF_ARCH" in
    mips|mips64)
        MAX_PAGE_SIZE=65536
        MIPS_CONFIG_LINK_FLAGS="-lc $LEGACY_LIBGCC"
        ;;
esac
CONFIG_KEY=$(printf '%s\n' 'r30-api3-runtime-vfp-v6' "$REVISION" "$TRIPLE" "$API" "$SYSROOT" "$R30_FF_CFG_FLAGS" "$WOLFSSL_ROOT" "$WOLFSSL_CFLAGS" "${FF_ARCH_FLAGS[*]}" "${RUNTIME_FLAGS[*]}" "${RUNTIME_DEFS[*]}" "${CONFIG_CPU_FLAGS[*]}" "${FLOAT_AAC_FLAGS[*]}" "${FIXED_AAC_FLAGS[*]}" "${API3_H264_FLAGS[*]}" "${LEGACY_RUNTIME_ARCHIVES[*]}" ${LTO_FLAGS[@]+"${LTO_FLAGS[@]}"} ${IJK_NDK_R30_COLD_THUMB:+"cold-thumb=$COLD_THUMB"} ${MIPS_CONFIG_LINK_FLAGS:+"$CC $TARGET_FLAGS $MIPS_CONFIG_LINK_FLAGS"} | cksum)
if [ ! -f ffbuild/config.mak ] || [ ! -f ffbuild/ff448-r30-key ] ||
   [ "$(cat ffbuild/ff448-r30-key)" != "$CONFIG_KEY" ]; then
    bash "$FF_SOURCE/configure" $R30_FF_CFG_FLAGS \
        --target-os=android --enable-cross-compile --sysroot="$SYSROOT" \
        --prefix="$PREFIX" --enable-pic --enable-small --disable-debug \
        --disable-autodetect --enable-libxml2 \
        --pkg-config="$TOOLS/arm-linux-androideabi-pkg-config" \
        --cc="$CC $TARGET_FLAGS" --ar="$AR" --nm="$NM" --ranlib="$RANLIB" --strip="$STRIP" \
        --extra-cflags="-DANDROID -DNDEBUG -Oz -ffunction-sections -fdata-sections ${RUNTIME_FLAGS[*]} ${RUNTIME_DEFS[*]} ${CONFIG_CPU_FLAGS[*]} $WOLFSSL_CFLAGS" \
         --extra-ldflags="-Wl,-z,max-page-size=$MAX_PAGE_SIZE${MIPS_CONFIG_LINK_FLAGS:+,--hash-style=sysv}" \
         ${MIPS_CONFIG_LINK_FLAGS:+--extra-libs="$MIPS_CONFIG_LINK_FLAGS"} \
        "${FF_ARCH_FLAGS[@]}" > configure.log 2>&1 || { tail -n 40 configure.log; exit 1; }
    if [ "$LTO_MODE" != off ]; then
        # Keep the same native configure probes and optimize the final DSO.
        printf '\noverride CFLAGS += %s\n' "${LTO_FLAGS[0]}" >> Makefile
    fi
    printf '%s\n' "$CONFIG_KEY" > ffbuild/ff448-r30-key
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
if [ "$API3_EXPERIMENT" = 1 ]; then
    # FFmpeg's generic VFP instruction probe is compiled as inline asm with
    # -march=armv5te after -mfpu=vfp, so Clang rejects "fadds" despite the
    # external assembler supporting VFPv2. Explicitly compile-test a VFPv2
    # function in a separate .S file, then enable only the external VFP objects.
    printf '%s\n' '.syntax unified' '.arch armv5te' '.fpu vfp' \
        '.text' '.global r30_vfpv2_probe' 'r30_vfpv2_probe:' \
        '  vldr s0, [r0]' '  bx lr' > "$BUILD_DIR/r30-vfpv2-probe.S"
    "$CC" $TARGET_FLAGS --sysroot="$SYSROOT" -march=armv5te -mfpu=vfp \
        -mfloat-abi=softfp -c "$BUILD_DIR/r30-vfpv2-probe.S" \
        -o "$BUILD_DIR/r30-vfpv2-probe.o"
    if [ -f ffbuild/config.mak ] && grep -qx '!HAVE_VFP_EXTERNAL=yes' ffbuild/config.mak; then
        sed -i 's/^!HAVE_VFP_EXTERNAL=yes$/HAVE_VFP_EXTERNAL=yes/' ffbuild/config.mak
    fi
    if grep -qx '#define HAVE_VFP_EXTERNAL 0' config.h; then
        sed -i 's/^#define HAVE_VFP_EXTERNAL 0$/#define HAVE_VFP_EXTERNAL 1/' config.h
    fi
    grep -qx '#define HAVE_ARMV6 0' config.h &&
    grep -qx '#define HAVE_ARMV6T2 0' config.h &&
    grep -qx '#define HAVE_VFP 1' config.h &&
    grep -qx '#define HAVE_VFP_EXTERNAL 1' config.h &&
    grep -qx '#define HAVE_NEON 0' config.h || {
        echo "API 3 config must use ARMv5TE, optional VFPv2 asm dispatch, and no ARMv6/NEON" >&2
        exit 1
    }
    grep -qx '#define CONFIG_AAC_FIXED_DECODER 1' config.h || {
        echo "The API 3 armv5 library must include the fixed AAC fallback" >&2
        exit 1
    }
    if ! grep -q '^# R30 API3 DUALVFP dispatch$\|^libavcodec/allcodecs.o: CFLAGS += -DBILICLASSIC_RUNTIME_VFP=1$' Makefile; then
    cat >> Makefile <<EOF

# R30 API3 DUALVFP dispatch
# Per-object DUALVFP dispatch: the ABI remains soft-float. Runtime CPU probing
# routes no-VFP devices to aac_fixed before any of these VFP objects can run.
libavcodec/aacdec.o libavcodec/aacsbr.o libavcodec/sbrdsp.o \\
libavcodec/aacps_float.o libavcodec/aacpsdsp_float.o: CFLAGS += ${FLOAT_AAC_FLAGS[*]}
libavcodec/aacdec_fixed.o libavcodec/aacsbr_fixed.o libavcodec/aacps_fixed.o \\
libavcodec/aacpsdsp_fixed.o libavcodec/sbrdsp_fixed.o libavcodec/fft_fixed_32.o \\
    libavcodec/mdct_fixed_32.o libavutil/fixed_dsp.o: CFLAGS += ${FIXED_AAC_FLAGS[*]}
EOF
    fi
    if [ "${API3_HOT_O3}${API3_HOT_O2}" != 00 ] && ! grep -q '^# R30 API3 H264 hot-object schedule$' Makefile; then
        cat >> Makefile <<EOF

# R30 API3 H264 hot-object schedule experiment (keeps the ARMv5 ISA floor).
libavcodec/h264_cabac.o libavcodec/h264chroma.o libavcodec/h264_slice.o \\
libavcodec/h264_mb.o libavcodec/h264qpel.o libavcodec/h264_direct.o: CFLAGS += ${API3_H264_FLAGS[*]}
EOF
    fi
    if ! grep -q '^# R30 API3 VFP assembly dispatch$' Makefile; then
        cat >> Makefile <<'EOF'

# R30 API3 VFP assembly dispatch: only external ARMv5TE-safe VFPv2 assembly
# and the explicitly selected AAC objects may execute VFP instructions.
override CFLAGS := $(filter-out -mfpu=vfp -mfloat-abi=softfp,$(CFLAGS)) -mfloat-abi=soft -msoft-float
EOF
    fi
    if [ "$API3_ARMV6_DISPATCH" = 1 ] && ! grep -q '^# R30 API3 optional ARMv6 DSP$' Makefile; then
        cat >> Makefile <<'EOF'

# R30 API3 optional ARMv6 DSP
libavcodec/arm/h264qpel_runtime_armv6.o libavcodec/arm/h264chroma_runtime_armv6.o: CFLAGS += -O2 -march=armv6 -mtune=arm1136jf-s -munaligned-access
libavcodec/arm/h264qpel_filter_armv6.o: ASFLAGS += -march=armv6 -munaligned-access
libavcodec/arm/h264idct_armv6.o: ASFLAGS += -march=armv6
EOF
    fi
    if [ "$API3_ARMV6_DISPATCH" = 1 ] && ! grep -q '^# R30 API3 optional DSP dependencies$' Makefile; then
        # FFmpeg only includes .d files for the standard archive members.
        printf '\n# R30 API3 optional DSP dependencies\n-include %s\n' "${ARMV6_OBJECTS[*]//.o/.d}" >> Makefile
    fi
fi
if [ "$API8_EXPERIMENT" = 1 ] && ! grep -q '^libavformat/udp.o: CFLAGS += -D__ANDROID_API__=9$' Makefile; then
    cat >> Makefile <<'EOF'

# FFmpeg 4.4.8's pre-API-9 UDP source workaround expects scalar ip_mreq_source
# fields, but the legacy API 8 sysroot declares struct in_addr fields. Select
# the struct-field branch for this object; final linking still checks against
# API 8 stubs and rejects newer imported functions.
libavformat/udp.o: CFLAGS += -D__ANDROID_API__=9
EOF
fi
if [ "$API9_EXPERIMENT" = 1 ] && ! grep -q '^libavformat/udp.o: CFLAGS += -DIJK_R10E_ANDROID9_SYSROOT=1$' Makefile; then
    cat >> Makefile <<'EOF'

# The r10e API 9 sysroot still exposes scalar ip_mreq_source fields. Select
# FFmpeg's matching branch without overriding the Android API level.
libavformat/udp.o: CFLAGS += -DIJK_R10E_ANDROID9_SYSROOT=1
EOF
fi
if [ "$TRIM_FILTER_BSF" = 1 ]; then
    if grep -qx '#define CONFIG_AVFILTER 1' config.h; then
        echo "Trimmed config still enables avfilter" >&2
        exit 1
    fi
    for bsf in AV1_FRAME_MERGE AV1_FRAME_SPLIT AV1_METADATA OPUS_METADATA \
        PCM_RECHUNK PRORES_METADATA SETTS TRUEHD_CORE VP9_METADATA \
        VP9_RAW_REORDER VP9_SUPERFRAME_SPLIT; do
        if grep -qx "#define CONFIG_${bsf}_BSF 1" config.h; then
            echo "Trimmed config still enables ${bsf} bitstream filter" >&2
            exit 1
        fi
    done
fi

if [ "$COLD_THUMB" = 1 ] && ! grep -q '^# ARMv5 Thumb for container and network code$' Makefile; then
    printf '%s\n' '#include "config.h"' '#undef HAVE_INLINE_ASM' '#define HAVE_INLINE_ASM 0' > cold-thumb.h
    cat >> Makefile <<'EOF'

# ARMv5 Thumb for container and network code
libavformat/%.o: CCFLAGS += -mthumb -include cold-thumb.h
EOF
fi
JOBS=${IJK_MAKE_FLAG:-}
if [ -z "$JOBS" ]; then
    JOBS=-j$(command -v nproc >/dev/null 2>&1 && nproc || echo 8)
fi
make $JOBS all "${ARMV6_OBJECTS[@]}" > make.log 2>&1 || { tail -n 50 make.log; exit 1; }
make install > install.log 2>&1 || { tail -n 50 install.log; exit 1; }
mkdir -p "$PREFIX/include/libffmpeg"
cp -f config.h "$PREFIX/include/libffmpeg/config.h"
# IJK's custom demuxers/protocol registries include FFmpeg private libavformat
# headers; `make install` only installs public headers, so mirror the private
# header subset used by the older contrib build output.
for header in avc.h avio_internal.h flv.h id3v2.h internal.h metadata.h os_support.h url.h; do
    cp -f "$FF_SOURCE/libavformat/$header" "$PREFIX/include/libavformat/$header"
done
cp -f "$FF_SOURCE/libavutil/thread.h" "$PREFIX/include/libavutil/thread.h"

LINK_LIBS=("${LEGACY_RUNTIME_ARCHIVES[@]}" -lm -lz)
if [ "$API3_EXPERIMENT" = 1 ] && [ "$API3_ARMV6_DISPATCH" = 1 ]; then
    # -nodefaultlibs prevents Clang from silently pulling ARMv7 compiler-rt.
    LINK_LIBS=(-lm -lz -ldl -lc "${LEGACY_RUNTIME_ARCHIVES[@]}")
fi
case "$FF_ARCH" in
    mips|mips64)
        EXTRA_LINK_FLAGS+=("${RUNTIME_FLAGS[@]}")
        LINK_LIBS=(-lm -lz -ldl -lc "$LEGACY_LIBGCC")
        ;;
esac
if [ -n "$WOLFSSL_LIB" ]; then LINK_LIBS+=("$WOLFSSL_LIB" -lm -pthread); fi
"$CC" $TARGET_FLAGS --sysroot="$SYSROOT" -shared "${EXTRA_LINK_FLAGS[@]}" "${LTO_FLAGS[@]}" "${LINK_VARIANT_FLAGS[@]}" \
    "-Wl,--no-undefined,-z,noexecstack,-z,text,--gc-sections,-z,max-page-size=$MAX_PAGE_SIZE" \
    "-Wl,--version-script=$TOOLS/ijklite-exports-union.map" \
    -Wl,-soname,libijkffmpeg.so \
    -Wl,--whole-archive "$PREFIX"/lib/libav*.a "$PREFIX"/lib/libsw*.a -Wl,--no-whole-archive \
    "${ARMV6_OBJECTS[@]}" "$XML_PREFIX/lib/libxml2.a" "${API8_OBJECTS[@]}" \
    "${LINK_LIBS[@]}" -o "$BUILD_DIR/libijkffmpeg$LINK_SUFFIX.symbols.so"
"$STRIP" --strip-unneeded -o "$PREFIX/libijkffmpeg$LINK_SUFFIX.so.tmp" "$BUILD_DIR/libijkffmpeg$LINK_SUFFIX.symbols.so"
mv -f "$PREFIX/libijkffmpeg$LINK_SUFFIX.so.tmp" "$PREFIX/libijkffmpeg$LINK_SUFFIX.so"
ls -l "$PREFIX/libijkffmpeg$LINK_SUFFIX.so"
