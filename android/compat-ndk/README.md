# IJK Android Legacy-API Clang Compatibility Kit

This kit documents and drives the BiliClassic IJK fork's experimental Android
native builds using the LLVM/Clang toolchain from Android NDK r30 while keeping
the fork's historical Android API targets where practical.

This kit combines a **source-and-scripts overlay** with an optional local
payload assembled from the official NDKs already installed by the developer.
The assembler keeps each upstream tree intact, includes its bundled notices,
and never modifies the original NDK installations.

```powershell
$r30 = Read-Host 'Path to the official NDK r30 installation'
$r10e = Read-Host 'Path to the official NDK r10e installation'
$r27d = Read-Host 'Path to the official NDK r27d installation'
$bundle = Join-Path $PWD 'android-ndk-r30-compat'
powershell -ExecutionPolicy Bypass -File android/compat-ndk/assemble-local.ps1 `
  -R30 $r30 `
  -R10e $r10e `
  -R27d $r27d `
  -Destination $bundle
```

The resulting bundle contains:

```text
<compat-bundle>/
  ndk-r30/                         # Full official r30 tree
  legacy/android-ndk-r10e/          # Full r10e: GCC 4.8/4.9, Clang 3.5/3.6,
                                    # all platforms, host tools, STL, build scripts
  riscv-api35/sysroot/              # R27d unified sysroot with API 35 stubs
  COMPATIBILITY.txt
```

The r10e importer can also be run on its own and resumes a recognizable partial
copy. The full assembler resumes the fixed output layout. Preserve each
included NDK's license/source notices when moving or sharing the bundle.

For the assembled Windows payload, source the generated environment. In
PowerShell:

```powershell
$bundle = Join-Path $PWD 'android-ndk-r30-compat'
. (Join-Path $bundle 'env-windows.ps1')
```

In MSYS2 Bash:

```bash
source "$COMPAT_BUNDLE/env-msys2.sh"
bash android/compat-ndk/check-env.sh
```

The assembled payload reflects the host packages supplied to the assembler;
Linux/macOS developers should assemble using their matching official host NDK
packages instead of reusing Windows prebuilt executables.

The build uses:

| ABI | Android API | Compiler | Sysroot/stubs |
| --- | ---: | --- | --- |
| `armeabi` | 3 | r30 Clang | r10e API 3 ARM sysroot |
| `armeabi-v7a` | 9 | r30 Clang | r10e API 9 ARM sysroot |
| `x86` | 21 | r30 Clang | r30 unified sysroot |
| `arm64-v8a` | 21 | r30 Clang | r30 unified sysroot |
| `x86_64` | 21 | r30 Clang | r30 unified sysroot |
| `riscv64` | 35 | r30 Clang | r27d API 35 RISC-V sysroot |

The RISC-V sysroot comes from r27d because r30 declares API 37 as its first
RISC-V API. Combining r30 Clang with the older API 35 sysroot is an explicit
compatibility experiment, not an upstream-supported NDK configuration.

## Install inputs

On Windows use MSYS2 Bash; Linux/macOS builds use the same scripts with their
matching host-specific official NDK packages. Set:

```sh
export ANDROID_NDK_R30="$COMPAT_BUNDLE/ndk-r30"
export ANDROID_NDK_LEGACY_SYSROOT="$COMPAT_BUNDLE/legacy/android-ndk-r10e"
export ANDROID_NDK_RISCV_SYSROOT="$COMPAT_BUNDLE/riscv-api35/sysroot"
```

The `ANDROID_NDK_LEGACY_SYSROOT` variable intentionally names the imported r10e root;
the backend selects its `platforms/android-3/arch-arm`,
`platforms/android-8/arch-arm`, or `platforms/android-9/arch-arm` sysroot as needed. RISC-V's variable points
directly to the r27d unified sysroot.

Check the local inputs:

```sh
bash android/compat-ndk/check-env.sh
```

## Build FFmpeg

From the IJK repository root:

```sh
export ANDROID_NDK="$ANDROID_NDK_R30"
export IJK_NDK_R30_TRIM_FILTER_BSF=1

bash android/contrib/compile-ffmpeg.sh --clang armv5
bash android/contrib/compile-ffmpeg.sh --clang armv7a
bash android/contrib/compile-ffmpeg.sh --clang arm64
bash android/contrib/compile-ffmpeg.sh --clang x86
bash android/contrib/compile-ffmpeg.sh --clang x86_64
bash android/contrib/compile-ffmpeg.sh --clang riscv64
```

For `mips` and `mips64`, point `IJK_NDK_R30_MIPS_BIN` at the custom R30
Clang/LLD `bin` directory with the MIPS backend enabled. The scripts use the
r10e MIPS API 9 and MIPS64 API 21 sysroots and retain 64 KiB ELF load alignment.
With that variable set, `--clang all` builds these two targets as well.

For a GCC/r10e comparison build, point the legacy selector at the imported old
NDK, then restore the r30 path before building modern ABIs:

```sh
export ANDROID_NDK="$ANDROID_NDK_LEGACY"
bash android/contrib/compile-ffmpeg.sh --legacy armv5
export ANDROID_NDK="$ANDROID_NDK_R30"
```

Outputs are isolated under `android/contrib/build/ffmpeg-r30-*`. The trim
profile disables avfilter and the extra AV1/Opus/ProRes/VP9/TrueHD BSFs that
are outside the current player configuration. It retains the eleven BSFs in
the existing lite build.

## Build the compact BiliClassic ARM libraries

On Windows use MSYS2 Bash. The same entry point is used by Android native CI
on Linux. The Android JNI tree must be prepared as in the workflow: each
selected module's `src/main/jni` needs `ijkmedia` and `ffmpeg` pointing at the
repository's sources and shared JNI `ffmpeg/Android.mk`. On Linux check out
the full-file `Android.mk` symlink entries with `core.symlinks=false`, as in CI.

```sh
export ANDROID_NDK_R30=/path/to/android-ndk-r30
export ANDROID_NDK_LEGACY_SYSROOT=/path/to/android-ndk-r10e
unset IJK_WOLFSSL_ROOT  # BiliClassic provides its own TLS library
stage=/path/to/compact-build
for target in armv5 armv7a arm64; do
    bash android/compile-ijk-r30-compact.sh "$target" "$stage" --rebuild-ffmpeg || exit
done
```

The 32-bit ARM builds use r30 Clang/LLD with r10e sysroots and `-Oz`/section
GC for the JNI libraries. ARMv7a defaults to API 9; set
`IJK_FFMPEG_BILICLASSIC=1` to select API 8. ARM64 uses r30 at API 21.
FFmpeg is built with `trimfb`, with ARMv6 runtime dispatch on `armeabi`.
The three IJK libraries for each ABI are in `$stage/out-<abi>/<abi>/`.
Omit `--rebuild-ffmpeg` to reuse a matching compact FFmpeg build.
This script builds the regular slim IJK profile by default. Set
`IJK_FFMPEG_BILICLASSIC=1` for BiliClassic; it selects the API 8 v7a profile
and enables MPEG-4 Part 2, H.263 and AMR-NB software decoding. The regular
profile selects API 9 and leaves those decoders disabled. With
`android/contrib/compile-ffmpeg.sh`, set the same variable to build into a
separate `*-biliclassic` directory.
For BiliClassic's five-ABI APK, use these three ARM sets along with the
existing `mips` and `x86` sets and the app's external TLS libraries.

Android native CI builds and validates FFmpeg with built-in WolfSSL by default.
MPEG-4 Part 2 and H.263 are off by default. On a manual workflow run, check
`biliclassic` to enable them or uncheck `wolfssl` to use external TLS.
Local builds use built-in WolfSSL only when `IJK_WOLFSSL_ROOT` is set.

## Verify an ELF

Use the LLVM tools shipped with r30:

```sh
llvm-readelf -h -l -d path/to/libijkffmpeg.so
```

For this experimental profile, verify the ELF machine/ABI, expected `NEEDED`
libraries, no unexpected `TEXTREL`, and 16KB alignment (`0x4000`) on every
`LOAD` segment. Then run the produced library on a device/emulator matching the
ABI and minimum API before shipping it.

## Scope and status

- `armeabi` API 3 and `armeabi-v7a` API 8/9 require old sysroot headers/stubs;
  they are experimental and are not produced by upstream NDK r30.
- The API 3 library uses soft-float ABI and optional runtime-dispatched VFPv2
  code. Test both VFP and no-VFP CPUs before distribution.
- API 3/API 8/API 9 sysroot compatibility has compile/link evidence. It has not been
  validated on matching Android 1.x/2.x devices.
- The current connected legacy devices are not RISC-V. RISC-V ELF checks are
  static until a matching API 35+ device is available.
- This kit does not modify an installed NDK, replace user sysroots, or claim
  that every IJK wrapper/APK builds successfully yet.

## Payload provenance

The repository contains only compatibility scripts and target metadata. The
assembled local payload is copied from official r30, r10e, and r27d
installations with upstream files/notices retained. Before publishing a
prebuilt bundle, review each included component's license and source
redistribution requirements; do not imply Google/Android endorsement.
