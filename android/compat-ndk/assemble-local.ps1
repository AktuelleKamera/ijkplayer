param(
    [Parameter(Mandatory = $true)] [string] $R30,
    [Parameter(Mandatory = $true)] [string] $R10e,
    [Parameter(Mandatory = $true)] [string] $R27d,
    [Parameter(Mandatory = $true)] [string] $Destination
)

$ErrorActionPreference = 'Stop'
$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$r30Root = (Resolve-Path -LiteralPath $R30).Path
$r10eRoot = (Resolve-Path -LiteralPath $R10e).Path
$r27dRoot = (Resolve-Path -LiteralPath $R27d).Path
$destinationRoot = [System.IO.Path]::GetFullPath($Destination)

function Assert-Release($Root, $ExpectedPrefix, $File) {
    $path = Join-Path $Root $File
    if (-not (Test-Path -LiteralPath $path)) { throw "Missing $path" }
    if ($File -eq 'source.properties') {
        $revisionLine = Get-Content -LiteralPath $path | Where-Object { $_ -match '^Pkg\.Revision\s*=' } | Select-Object -First 1
        $value = ($revisionLine -replace '^Pkg\.Revision\s*=\s*', '').Trim()
    } else {
        $value = (Get-Content -LiteralPath $path | Out-String).Trim()
    }
    if ($value -notlike "$ExpectedPrefix*") { throw "Expected $ExpectedPrefix in $path, found '$value'" }
}

Assert-Release $r30Root '30.' 'source.properties'
Assert-Release $r10eRoot 'r10e' 'RELEASE.TXT'
Assert-Release $r27dRoot '27.3.' 'source.properties'
$r30Revision = ((Get-Content -LiteralPath (Join-Path $r30Root 'source.properties') | Where-Object { $_ -match '^Pkg\.Revision\s*=' } | Select-Object -First 1) -replace '^Pkg\.Revision\s*=\s*', '').Trim()
$r27dRevision = ((Get-Content -LiteralPath (Join-Path $r27dRoot 'source.properties') | Where-Object { $_ -match '^Pkg\.Revision\s*=' } | Select-Object -First 1) -replace '^Pkg\.Revision\s*=\s*', '').Trim()
if (Test-Path -LiteralPath $destinationRoot) {
    if (-not (Get-Item -LiteralPath $destinationRoot).PSIsContainer) {
        throw "Destination exists and is not a directory: $destinationRoot"
    }
    Write-Output "Resuming compatibility bundle at $destinationRoot"
} else {
    $null = New-Item -ItemType Directory -Path $destinationRoot
}
$null = New-Item -ItemType Directory -Path (Join-Path $destinationRoot 'legacy') -Force
$null = New-Item -ItemType Directory -Path (Join-Path $destinationRoot 'riscv-api35') -Force

$robocopy = Join-Path $env:SystemRoot 'System32\robocopy.exe'
function Copy-Tree($SourcePath, $DestinationPath) {
    & $robocopy $SourcePath $DestinationPath /E /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NJH /NJS /NP
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE): $SourcePath" }
}

Copy-Tree $r30Root (Join-Path $destinationRoot 'ndk-r30')
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scriptRoot 'import-r10e.ps1') `
    -Source $r10eRoot -Destination (Join-Path $destinationRoot 'legacy\android-ndk-r10e')
if ($LASTEXITCODE -ne 0) { throw "r10e import failed ($LASTEXITCODE)" }

$riscvPrebuilt = Join-Path $r27dRoot 'toolchains\llvm\prebuilt\windows-x86_64'
$sysrootSource = Join-Path $riscvPrebuilt 'sysroot'
if (-not (Test-Path -LiteralPath (Join-Path $sysrootSource 'usr\lib\riscv64-linux-android\35\libc.so'))) {
    throw "R27d API 35 RISC-V sysroot is missing: $sysrootSource"
}
$riscvDestination = Join-Path $destinationRoot 'riscv-api35\sysroot'
$null = New-Item -ItemType Directory -Path (Split-Path -Parent $riscvDestination) -Force
Copy-Tree $sysrootSource $riscvDestination
Copy-Item -LiteralPath (Join-Path $r27dRoot 'source.properties') -Destination (Join-Path (Split-Path -Parent $riscvDestination) 'source.properties')
if (Test-Path -LiteralPath (Join-Path $r27dRoot 'NOTICE')) {
    Copy-Item -LiteralPath (Join-Path $r27dRoot 'NOTICE') -Destination (Join-Path (Split-Path -Parent $riscvDestination) 'NOTICE')
}

$summary = @"
Android NDK compatibility bundle

Bundled NDK r30 revision: $r30Revision
Bundled NDK r10e release: r10e
RISC-V API 35 sysroot source: NDK r27d revision $r27dRevision

Relative layout:
  ndk-r30/
  legacy/android-ndk-r10e/
  riscv-api35/sysroot/

The r10e tree includes its legacy GCC/Clang toolchains, all API platforms,
host tools, C++ runtimes, and NDK build scripts. No upstream source directories
were modified. Retain the included licenses/notices and review component
redistribution requirements before publishing this assembled bundle.
"@
Set-Content -LiteralPath (Join-Path $destinationRoot 'COMPATIBILITY.txt') -Value $summary -Encoding UTF8
$packageReadme = @'
# Android NDK Legacy Compatibility Bundle

This is a locally assembled, standalone Android native toolchain bundle. It
contains the official NDK r30, the complete r10e legacy toolchain, and the
RISC-V API 35 sysroot from r27d. Use it to build JNI/native projects; no IJK
checkout is required.

## Contents

```text
ndk-r30/                         R30 Clang/LLVM and modern unified sysroots
legacy/android-ndk-r10e/          GCC 4.8/4.9, Clang 3.5/3.6, old API platforms,
                                  host tools, C++ runtimes, and NDK build scripts
riscv-api35/sysroot/              R27d unified RISC-V API 35 headers and stubs
env-windows.ps1                   PowerShell environment setup
env-msys2.sh                      MSYS2 Bash environment setup
COMPATIBILITY.txt                 Versions, relative layout, provenance notes
```

The legacy NDK is kept intact in its own directory. RISC-V uses the r27d API 35
sysroot because r30 declares API 37 as its first RISC-V API. Using r30 Clang
with the API 35 sysroot is an experimental cross-version configuration.

## Activate the bundle

From PowerShell, with the current directory set to this bundle:

```powershell
. .\env-windows.ps1
```

From MSYS2 Bash, with the current directory set to this bundle:

```bash
source ./env-msys2.sh
```

These scripts set `ANDROID_NDK_R30`, `ANDROID_NDK`, `ANDROID_NDK_LEGACY`,
`ANDROID_NDK_LEGACY_SYSROOT`, and `ANDROID_NDK_RISCV_SYSROOT` relative to the
bundle's location. The original NDK installations are not required after the
bundle has been assembled.

## ABI/API matrix

| ABI | Minimum API | Compiler/sysroot |
| --- | ---: | --- |
| `armeabi` | 3 | R30 Clang + r10e ARMv5TE sysroot |
| `armeabi-v7a` | 8 | R30 Clang + r10e ARMv7 sysroot |
| `x86` | 21 | R30 Clang + R30 unified sysroot |
| `arm64-v8a` | 21 | R30 Clang + R30 unified sysroot |
| `x86_64` | 21 | R30 Clang + R30 unified sysroot |
| `riscv64` | 35 | R30 Clang + R27d API 35 sysroot |

API 3, API 8, and RISC-V API 35 use compatibility sysroots rather than r30's
own platform metadata. Treat these combinations as experimental and test
resulting binaries on matching Android versions.

## Build projects for modern API levels

Use the standard r30 NDK build system for APIs supported directly by r30. For
example, from a native project's root:

```bash
"$ANDROID_NDK_R30/ndk-build" NDK_PROJECT_PATH=. APP_BUILD_SCRIPT=./jni/Android.mk \
    APP_ABI=arm64-v8a APP_PLATFORM=android-21
```

Replace the ABI/API with another supported pair from the matrix. R30's own
`ndk-build` metadata supports armv7a, arm64, x86, and x86_64 from API 21; RISC-V
API 35 uses the custom sysroot described below.

## Compile directly with r30 Clang for API 3/API 8

R30 does not provide API 3 or API 8 platform metadata. For projects that can
accept explicit compiler/sysroot settings, invoke r30 Clang with the legacy
headers and linker stubs. These examples compile a shared object; add the
project's source files and libraries in place of `source.c` as needed.

API 3 `armeabi` / ARMv5TE soft-float:

```bash
API3_SYSROOT="$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-3/arch-arm"
"$ANDROID_NDK_R30/toolchains/llvm/prebuilt/<host>/bin/clang" \
    --target=arm-linux-androideabi3 --sysroot="$API3_SYSROOT" \
    -march=armv5te -mfloat-abi=soft -msoft-float -Oz -fPIC \
    -shared source.c -Wl,-z,max-page-size=16384 -o libexample.so
```

API 8 `armeabi-v7a` / ARMv7 softfp:

```bash
API8_SYSROOT="$ANDROID_NDK_LEGACY_SYSROOT/platforms/android-8/arch-arm"
R30_LLVM="$ANDROID_NDK_R30/toolchains/llvm/prebuilt/<host>"
"$R30_LLVM/bin/clang" --target=armv7a-linux-androideabi8 \
    --sysroot="$API8_SYSROOT" -isystem "$R30_LLVM/sysroot/usr/include" \
    -isystem "$R30_LLVM/sysroot/usr/include/arm-linux-androideabi" \
    -march=armv7-a -mfloat-abi=softfp -Oz -fPIC -shared source.c \
    -Wl,-z,max-page-size=16384 -o libexample.so
```

Some older projects may need source fixes for modern Clang diagnostics or
private NDK headers. Link against the selected API's sysroot stubs, then audit
the ELF imports; successful compilation alone does not guarantee old-device
runtime compatibility.

## RISC-V API 35

R30 Clang can target API 35 when given the bundled R27d sysroot explicitly:

```bash
R30_LLVM="$ANDROID_NDK_R30/toolchains/llvm/prebuilt/<host>"
"$R30_LLVM/bin/clang" --target=riscv64-linux-android35 \
    --sysroot="$ANDROID_NDK_RISCV_SYSROOT" -Oz -fPIC -shared source.c \
    -Wl,-z,max-page-size=16384 -o libexample.so
```

## Host-specific packages and licensing

An assembled bundle contains the host binaries from the NDK installations
used to create it. A Windows bundle contains Windows host tools; Linux/macOS
developers need matching host NDK packages. Upstream notices and toolchain
license/source files are retained in the corresponding trees. Review component
redistribution terms before publishing; this project is not endorsed by Google
or Android.
'@
Set-Content -LiteralPath (Join-Path $destinationRoot 'README.md') -Value $packageReadme -Encoding UTF8
$msysEnv = @(
    '# Source this file from MSYS2 Bash.',
    'COMPAT_NDK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"',
    'export ANDROID_NDK_R30="$(cygpath -u "$COMPAT_NDK_ROOT/ndk-r30")"',
    'export ANDROID_NDK="$ANDROID_NDK_R30"',
    'export ANDROID_NDK_LEGACY="$(cygpath -u "$COMPAT_NDK_ROOT/legacy/android-ndk-r10e")"',
    'export ANDROID_NDK_LEGACY_SYSROOT="$(cygpath -u "$COMPAT_NDK_ROOT/legacy/android-ndk-r10e")"',
    'export ANDROID_NDK_RISCV_SYSROOT="$(cygpath -u "$COMPAT_NDK_ROOT/riscv-api35/sysroot")"'
)
Set-Content -LiteralPath (Join-Path $destinationRoot 'env-msys2.sh') -Value $msysEnv -Encoding ASCII
$powershellEnv = @(
    '$root = Split-Path -Parent $MyInvocation.MyCommand.Path',
    '$env:ANDROID_NDK_R30 = Join-Path $root ''ndk-r30''',
    '$env:ANDROID_NDK = $env:ANDROID_NDK_R30',
    '$env:ANDROID_NDK_LEGACY = Join-Path $root ''legacy\android-ndk-r10e''',
    '$env:ANDROID_NDK_LEGACY_SYSROOT = Join-Path $root ''legacy\android-ndk-r10e''',
    '$env:ANDROID_NDK_RISCV_SYSROOT = Join-Path $root ''riscv-api35\sysroot'''
)
Set-Content -LiteralPath (Join-Path $destinationRoot 'env-windows.ps1') -Value $powershellEnv -Encoding ASCII
Write-Output "Compatibility bundle assembled at $destinationRoot"
