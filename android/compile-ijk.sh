#! /usr/bin/env bash
#
# Copyright (C) 2013-2014 Bilibili
# Copyright (C) 2013-2014 Zhang Rui <bbcallen@gmail.com>
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

if [ -z "$ANDROID_NDK" -o -z "$ANDROID_NDK" ]; then
    echo "You must define ANDROID_NDK, ANDROID_SDK before starting."
    echo "They must point to your NDK and SDK directories.\n"
    exit 1
fi

REQUEST_TARGET=${1:-armv5}
REQUEST_SUB_CMD=$2
ACT_ABI_32="armv5 armv7a x86 mips"
ACT_ABI_64="armv5 armv7a arm64 x86 x86_64 mips mips64 riscv64"
ACT_ABI_ALL=$ACT_ABI_64
UNAME_S=$(uname -s)
BUILD_NDK=$ANDROID_NDK

FF_MAKEFLAGS=
NDK_BUILD_EXTRA_ARGS=
if [ -n "$IJK_ANDROID_PLATFORM" ]; then
    NDK_BUILD_EXTRA_ARGS="APP_PLATFORM=$IJK_ANDROID_PLATFORM"
fi

export PATH="/usr/bin:/bin:$PATH"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd) || exit 1
export PATH="$SCRIPT_DIR/tools:$PATH"
cd "$SCRIPT_DIR" || exit 1
"$SCRIPT_DIR/tools/prepare-msys2-ndk.sh"
if which nproc >/dev/null
then
    FF_MAKEFLAGS=-j`nproc`
elif [ "$UNAME_S" = "Darwin" ] && which sysctl >/dev/null
then
    FF_MAKEFLAGS=-j`sysctl -n machdep.cpu.thread_count`
fi

do_sub_cmd () {
    SUB_CMD=$1
    NDK_BUILD=$BUILD_NDK/ndk-build
    if [ ! -f "$NDK_BUILD" ]; then
        NDK_BUILD="bash $BUILD_NDK/build/ndk-build"
    fi
    if [ -L ./android-ndk-prof ] || [ ! -e ./android-ndk-prof ]; then
        if [ -L ./android-ndk-prof ]; then rm ./android-ndk-prof || return; fi
        if [ "$SUB_CMD" = prof ]; then
            ln -s ../../../../../../ijkprof/android-ndk-profiler/jni android-ndk-prof || return
        else
            ln -s ../../../../../../ijkprof/android-ndk-profiler-dummy/jni android-ndk-prof || return
        fi
    elif [ "$SUB_CMD" = prof ]; then
        echo 'Cannot switch profiler: android-ndk-prof is a local directory.' >&2
        return 1
    fi

    case $SUB_CMD in
        prof)
            $NDK_BUILD $FF_MAKEFLAGS $NDK_BUILD_EXTRA_ARGS "MY_APP_FFMPEG_OUTPUT_PATH=$FF_OUTPUT" "MY_APP_FFMPEG_INCLUDE_PATH=$FF_OUTPUT/include"
        ;;
        clean)
            $NDK_BUILD clean $NDK_BUILD_EXTRA_ARGS
        ;;
        rebuild)
            $NDK_BUILD clean $NDK_BUILD_EXTRA_ARGS || return
            $NDK_BUILD $FF_MAKEFLAGS $NDK_BUILD_EXTRA_ARGS "MY_APP_FFMPEG_OUTPUT_PATH=$FF_OUTPUT" "MY_APP_FFMPEG_INCLUDE_PATH=$FF_OUTPUT/include"
        ;;
        *)
            $NDK_BUILD $FF_MAKEFLAGS $NDK_BUILD_EXTRA_ARGS "MY_APP_FFMPEG_OUTPUT_PATH=$FF_OUTPUT" "MY_APP_FFMPEG_INCLUDE_PATH=$FF_OUTPUT/include"
        ;;
    esac
}

do_ndk_build () {
    PARAM_TARGET=$1
    PARAM_SUB_CMD=$2
    if [ "$PARAM_TARGET" = armv7a ]; then
        if [ "${IJK_NDK_R30:-0}" = 1 ]; then
            unset IJK_NDK_R30_API8 IJK_NDK_R30_API9
            if [ "${IJK_FFMPEG_BILICLASSIC:-0}" = 1 ]; then
                export IJK_NDK_R30_API8=1
            else
                export IJK_NDK_R30_API9=1
            fi
        elif [ -z "${IJK_ANDROID_PLATFORM:-}" ]; then
            if [ "${IJK_FFMPEG_BILICLASSIC:-0}" = 1 ]; then
                NDK_BUILD_EXTRA_ARGS=APP_PLATFORM=android-8
            else
                NDK_BUILD_EXTRA_ARGS=APP_PLATFORM=android-9
            fi
        fi
    fi
    FF_OUTPUT=$(bash "$SCRIPT_DIR/contrib/compile-ffmpeg.sh" --print-output "$PARAM_TARGET") || return
    if [ "$PARAM_SUB_CMD" != clean ] && [ ! -f "$FF_OUTPUT/libijkffmpeg.so" ]; then
        echo "Missing $FF_OUTPUT/libijkffmpeg.so; run contrib/compile-ffmpeg.sh $PARAM_TARGET first." >&2
        return 1
    fi
    case "$UNAME_S" in
        MSYS*|MINGW*|CYGWIN*) FF_OUTPUT=$(cygpath -am "$FF_OUTPUT") || return ;;
    esac
    case "$PARAM_TARGET" in
        armv5|armv7a)
            cd "ijkplayer/ijkplayer-$PARAM_TARGET/src/main/jni"
            do_sub_cmd "$PARAM_SUB_CMD" || return
            cd -
        ;;
        arm64|x86|x86_64|mips|mips64|riscv64)
            if [ "$PARAM_TARGET" = "mips" ]; then
                # Reuse the common JNI sources; APP_ABI selects the MIPS ABI.
                cd "ijkplayer/ijkplayer-armv7a/src/main/jni"
                NDK_BUILD_EXTRA_ARGS="APP_ABI=mips"
            elif [ "$PARAM_TARGET" = "mips64" ]; then
                # 同理复用通用 JNI 源；mips64 需要 android-21 平台
                cd "ijkplayer/ijkplayer-armv7a/src/main/jni"
                NDK_BUILD_EXTRA_ARGS="APP_ABI=mips64 APP_PLATFORM=android-21"
            elif [ "$PARAM_TARGET" = "riscv64" ]; then
                : "${ANDROID_NDK_RISCV:?Set ANDROID_NDK_RISCV for riscv64}"
                BUILD_NDK=$ANDROID_NDK_RISCV
                cd "ijkplayer/ijkplayer-riscv64/src/main/jni"
            else
                cd "ijkplayer/ijkplayer-$PARAM_TARGET/src/main/jni"
            fi
            if [ "$PARAM_SUB_CMD" = 'prof' ]; then PARAM_SUB_CMD=''; fi
            do_sub_cmd "$PARAM_SUB_CMD" || return
            NDK_BUILD_EXTRA_ARGS=
            BUILD_NDK=$ANDROID_NDK
            cd -
        ;;
    esac
}


case "$REQUEST_TARGET" in
    armv5|armv7a|arm64|x86|x86_64|mips|mips64|riscv64)
        do_ndk_build "$REQUEST_TARGET" "$REQUEST_SUB_CMD";
    ;;
    all32)
        for ABI in $ACT_ABI_32
        do
            do_ndk_build "$ABI" "$REQUEST_SUB_CMD" || exit $?;
        done
    ;;
    all|all64)
        for ABI in $ACT_ABI_64
        do
            do_ndk_build "$ABI" "$REQUEST_SUB_CMD" || exit $?;
        done
    ;;
    clean)
        for ABI in $ACT_ABI_ALL
        do
            do_ndk_build "$ABI" clean;
        done
    ;;
    *)
        echo "Usage:"
        echo "  compile-ijk.sh armv5 (default)|armv7a|arm64|x86|x86_64|mips|mips64|riscv64"
        echo "  Set IJK_FFMPEG_TOOLCHAIN=legacy or clang if FFmpeg was built with that override."
        echo "  compile-ijk.sh all|all32"
        echo "  compile-ijk.sh all64"
        echo "  compile-ijk.sh clean"
    ;;
esac

