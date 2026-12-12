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
| `armeabi-v7a` | 8 | r30 Clang | r10e API 8 ARM sysroot |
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
the backend selects its `platforms/android-3/arch-arm` or
`platforms/android-8/arch-arm` sysroot as needed. RISC-V's variable points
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

For individual artifacts, see the `status` values in `targets.json`. At this
revision, the arm64 IJK wrapper has built; other IJK wrappers still need
compatibility fixes/verification. A successful FFmpeg build alone does not
mean an ABI's complete player libraries or APK have been validated.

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

- `armeabi` API 3 and `armeabi-v7a` API 8 require old sysroot headers/stubs;
  they are experimental and are not produced by upstream NDK r30.
- The API 3 library uses soft-float ABI and optional runtime-dispatched VFPv2
  code. Test both VFP and no-VFP CPUs before distribution.
- API 3/API 8 sysroot compatibility has compile/link evidence. It has not been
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
