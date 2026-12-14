#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/bin:/bin:$PATH"

fail() { printf 'compat-ndk: %s\n' "$*" >&2; exit 1; }
host=windows-x86_64
case "$(uname -s)" in
    Linux*) host=linux-x86_64 ;;
    Darwin*) host=darwin-x86_64 ;;
esac

: "${ANDROID_NDK_R30:?Set ANDROID_NDK_R30 to the official NDK r30 directory}"
: "${ANDROID_NDK_LEGACY_SYSROOT:?Set ANDROID_NDK_LEGACY_SYSROOT to the official r10e directory}"
: "${ANDROID_NDK_RISCV_SYSROOT:?Set ANDROID_NDK_RISCV_SYSROOT to the r27d unified sysroot}"

expect_revision() {
    root=$1
    expected=$2
    [ -f "$root/source.properties" ] || fail "No source.properties under $root"
    actual=$(sed -n 's/^Pkg.Revision = //p' "$root/source.properties" | head -n 1)
    case "$actual" in
        "$expected"*) printf 'OK %-12s %s\n' "NDK $expected" "$root" ;;
        *) fail "Expected NDK $expected at $root, found ${actual:-unknown}" ;;
    esac
}

expect_revision "$ANDROID_NDK_R30" '30.'
if [ -f "$ANDROID_NDK_LEGACY_SYSROOT/RELEASE.TXT" ]; then
    legacy_revision=$(tr -d '\r\n' < "$ANDROID_NDK_LEGACY_SYSROOT/RELEASE.TXT")
    case "$legacy_revision" in
        r10e*) printf 'OK %-12s %s\n' 'NDK r10e' "$ANDROID_NDK_LEGACY_SYSROOT" ;;
        *) fail "Expected NDK r10e at $ANDROID_NDK_LEGACY_SYSROOT, found $legacy_revision" ;;
    esac
else
    expect_revision "$ANDROID_NDK_LEGACY_SYSROOT" '10.'
fi

r30_llvm=$ANDROID_NDK_R30/toolchains/llvm/prebuilt/$host
[ -x "$r30_llvm/bin/clang" ] || [ -x "$r30_llvm/bin/clang.exe" ] || fail "Missing r30 Clang for host $host"
[ -f "$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-3/arch-arm/usr/lib/libc.so" ] || fail 'Missing r10e API 3 ARM libc stub'
[ -f "$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-8/arch-arm/usr/lib/libc.so" ] || fail 'Missing r10e API 8 ARM libc stub'
[ -f "$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-9/arch-arm/usr/lib/libc.so" ] || fail 'Missing r10e API 9 ARM libc stub'
[ -f "$ANDROID_NDK_RISCV_SYSROOT/usr/lib/riscv64-linux-android/35/libc.so" ] || fail 'Missing RISC-V API 35 libc stub in selected sysroot'

printf 'OK %-12s %s\n' 'Clang' "$r30_llvm"
printf 'OK %-12s %s\n' 'API 3/8/9' "$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-{3,8,9}/arch-arm"
printf 'OK %-12s %s\n' 'RISC-V API35' "$ANDROID_NDK_RISCV_SYSROOT"
printf '\nTargets:\n'
printf '  armeabi      API 3  ARMv5TE soft-float (experimental)\n'
printf '  armeabi-v7a  API 9  ARMv7 softfp (default)\n'
printf '  armeabi-v7a  API 8  ARMv7 softfp (BiliClassic compatibility)\n'
printf '  x86          API 21\n'
printf '  arm64-v8a    API 21\n'
printf '  x86_64       API 21\n'
printf '  riscv64      API 35 (r30 Clang + r27d sysroot; experimental)\n'
