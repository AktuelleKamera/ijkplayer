param(
    [Parameter(Mandatory = $true)]
    [string] $Source,

    [Parameter(Mandatory = $true)]
    [string] $Destination
)

$ErrorActionPreference = 'Stop'
$sourceRoot = (Resolve-Path -LiteralPath $Source).Path
$releaseFile = Join-Path $sourceRoot 'RELEASE.TXT'
if (-not (Test-Path -LiteralPath $releaseFile)) {
    throw "Not an Android NDK r10e tree (missing RELEASE.TXT): $sourceRoot"
}
$release = (Get-Content -LiteralPath $releaseFile | Out-String).Trim()
if ($release -notlike 'r10e*') {
    throw "Expected r10e, found '$release' at $sourceRoot"
}

$destinationRoot = [System.IO.Path]::GetFullPath($Destination)
$parent = Split-Path -Parent $destinationRoot
$anchor = Split-Path -Parent (Split-Path -Parent $parent)
if (-not (Test-Path -LiteralPath $anchor)) {
    throw "Destination parent chain does not reach an existing directory: $anchor"
}
$null = New-Item -ItemType Directory -Path $parent -Force

$destinationRelease = Join-Path $destinationRoot 'RELEASE.TXT'
if (Test-Path -LiteralPath $destinationRoot) {
    if (-not (Test-Path -LiteralPath $destinationRelease) -or
        ((Get-Content -LiteralPath $destinationRelease | Out-String).Trim() -notlike 'r10e*')) {
        throw "Existing destination is not a recognizable r10e import: $destinationRoot"
    }
    Write-Output "Resuming existing r10e import at $destinationRoot"
} else {
    $null = New-Item -ItemType Directory -Path $destinationRoot
}
$robocopy = Join-Path $env:SystemRoot 'System32\robocopy.exe'
& $robocopy $sourceRoot $destinationRoot /E /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NJH /NJS /NP
$copyExit = $LASTEXITCODE
if ($copyExit -ge 8) {
    throw "robocopy failed with exit code $copyExit"
}

$metadataPath = Join-Path $destinationRoot 'compat-import.txt'
@(
    "importedAtUtc=$([DateTime]::UtcNow.ToString('s'))Z"
    "sourceRelease=$release"
    'importedTree=legacy/android-ndk-r10e'
    "robocopyExitCode=$copyExit"
    'note=Local copy of the user-installed official NDK; not a modified NDK binary distribution.'
) | Set-Content -LiteralPath $metadataPath -Encoding UTF8
Write-Output "Imported $release to $destinationRoot"
