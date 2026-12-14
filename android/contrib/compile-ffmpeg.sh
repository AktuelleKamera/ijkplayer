#! /usr/bin/env bash
#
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

# This script is based on projects below
# https://github.com/yixia/FFmpeg-Android
# http://git.videolan.org/?p=vlc-ports/android.git;a=summary

if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
set -euo pipefail
export PATH="/usr/bin:/bin:$PATH"
script_path=${BASH_SOURCE[0]//\\//}
script_dir=${script_path%/*}
if [ "$script_dir" = "$script_path" ]; then script_dir=.; fi
ROOT=$(cd "$script_dir" && pwd)
cd "$ROOT"

usage() {
    cat <<'EOF'
Usage: compile-ffmpeg.sh [--clang|--legacy] [ABI|all|all32|all64]
       compile-ffmpeg.sh [--clang|--legacy] clean [ABI|all|all32|all64]
       compile-ffmpeg.sh [--clang|--legacy] check [ABI|all|all32|all64]
       compile-ffmpeg.sh [--clang|--legacy] --print-output [ABI]

ABI: armv5 (default), armv7a, arm64, x86, x86_64, mips, mips64, riscv64
Default toolchain: R30 Clang for armv5 (API 3, optional ARMv6 and VFP),
legacy for other ABIs. For --clang MIPS targets, set IJK_NDK_R30_MIPS_BIN
to the bin directory of a custom R30 Clang/LLD build with MIPS enabled.
Set ANDROID_NDK to the r10e root and ANDROID_NDK_R30 to the r30 root.
Legacy riscv64 uses ANDROID_NDK_RISCV; R30 riscv64 uses ANDROID_NDK_RISCV_SYSROOT.
IJK_FFMPEG_TOOLCHAIN=auto|clang|legacy also selects the toolchain for compile-ijk.sh.
IJK_FFMPEG_BILICLASSIC=1 enables MPEG-4 Part 2, H.263 and AMR-NB decoding.
EOF
}

fail() { printf '%s\n' "$*" >&2; exit 2; }

toolchain=${IJK_FFMPEG_TOOLCHAIN:-auto}
mode=build
target=
for arg in "$@"; do
    case "$arg" in
        -h|--help) usage; exit 0 ;;
        --clang) toolchain=clang ;;
        --legacy) toolchain=legacy ;;
        clean|check|--print-output)
            [ "$mode" = build ] || fail 'Choose one build command.'
            mode=$arg ;;
        armv5|armv7a|arm64|x86|x86_64|mips|mips64|riscv64|all|all32|all64)
            [ -z "$target" ] || fail 'Choose one ABI or ABI group.'
            target=$arg ;;
        *) fail "Unknown argument: $arg (see --help)" ;;
    esac
done
case "$toolchain" in auto|clang|legacy) ;; *) fail "Unknown FFmpeg toolchain: $toolchain" ;; esac
case "${IJK_FFMPEG_BILICLASSIC:-0}" in 0|1) ;; *) fail 'IJK_FFMPEG_BILICLASSIC must be 0 or 1' ;; esac
if [ "$mode" = check ] && [ -z "$target" ]; then target=all; fi
case "${target:-armv5}" in
    all|all64)
        if [ "$toolchain" = clang ]; then
            archs=(armv5 armv7a arm64 x86 x86_64 riscv64)
            if [ -n "${IJK_NDK_R30_MIPS_BIN:-}" ]; then archs+=(mips mips64); fi
        else
            archs=(armv5 armv7a arm64 x86 x86_64 mips mips64 riscv64)
        fi ;;
    all32)
        if [ "$toolchain" = clang ]; then
            archs=(armv5 armv7a x86)
            if [ -n "${IJK_NDK_R30_MIPS_BIN:-}" ]; then archs+=(mips); fi
        else archs=(armv5 armv7a x86 mips); fi ;;
    *) archs=("${target:-armv5}") ;;
esac
if [ "$mode" = --print-output ] && [ "${#archs[@]}" != 1 ]; then
    fail '--print-output accepts one ABI.'
fi
run_abi() (
    local arch=$1 selected=$toolchain output_key=$1 backend
    if [ "$selected" = auto ]; then
        if [ "$arch" = armv5 ]; then selected=clang; else selected=legacy; fi
    fi
    backend=build-$selected.sh
    if [ "$selected" = clang ]; then
        output_key=r30-$arch
        # Make the API selection per ABI so a multi-ABI build cannot inherit
        # a legacy target from the preceding ABI or the caller's environment.
        unset IJK_NDK_R30_API3_ARMEABI IJK_NDK_R30_API8 IJK_NDK_R30_API9
        case "$arch" in
            armv5)
                export IJK_NDK_R30_API3_ARMEABI=1
                export IJK_NDK_R30_API3_ARMV6_DISPATCH=${IJK_NDK_R30_API3_ARMV6_DISPATCH:-1}
                output_key=$output_key-api3
                if [ "${IJK_NDK_R30_API3_H264_O3:-0}" = 1 ]; then output_key=$output_key-h264o3; fi
                if [ "${IJK_NDK_R30_API3_H264_O2:-0}" = 1 ]; then output_key=$output_key-h264o2; fi
                if [ "$IJK_NDK_R30_API3_ARMV6_DISPATCH" = 1 ]; then output_key=$output_key-armv6dispatch; fi
                ;;
            armv7a)
                if [ "${IJK_FFMPEG_BILICLASSIC:-0}" = 1 ]; then
                    export IJK_NDK_R30_API8=1
                    output_key=$output_key-api8
                else
                    export IJK_NDK_R30_API9=1
                    output_key=$output_key-api9
                fi
                ;;
        esac
        if [ "${IJK_NDK_R30_TRIM_FILTER_BSF:-0}" = 1 ]; then output_key=$output_key-trimfb; fi
    fi
    if [ "${IJK_FFMPEG_BILICLASSIC:-0}" = 1 ]; then output_key=$output_key-biliclassic; fi
    local build_root=$ROOT/build/ffmpeg-$output_key
    case "$mode" in
        --print-output) printf '%s\n' "$build_root/output" ;;
        check) printf '%-8s %-7s %s\n' "$arch" "$selected" "$build_root/output" ;;
        clean)
            [ ! -e "$ROOT/build/.bili-perf.lock" ] || fail 'FFmpeg build directory is in use.'
            if [ -d "$build_root" ]; then
                rm -rf -- "$build_root"
                printf 'Cleaned %s\n' "$build_root"
            fi
            ;;
        build)
            [ ! -e "$ROOT/build/.bili-perf.lock" ] || fail 'FFmpeg build directory is in use.'
            if [ "$selected" = clang ]; then
                export ANDROID_NDK_LEGACY_SYSROOT=${ANDROID_NDK_LEGACY_SYSROOT:-${ANDROID_NDK:-}}
                export ANDROID_NDK=${ANDROID_NDK_R30:-${ANDROID_NDK:-}}
                : "${ANDROID_NDK:?Set ANDROID_NDK_R30 to the r30 NDK root}"
            fi
            printf 'Building Android FFmpeg: %s (%s)\n' "$arch" "$selected"
            bash "$ROOT/tools/ffmpeg/$backend" "$arch" "$build_root"
            ;;
    esac
)

for arch in "${archs[@]}"; do run_abi "$arch"; done
