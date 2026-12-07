param(
    [switch]$RebuildLibbox,
    [switch]$SplitPerAbi = $true
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$LibboxPath = Join-Path $RepoRoot "app\android\app\libs\libbox.aar"

if ($RebuildLibbox -or -not (Test-Path $LibboxPath)) {
    & (Join-Path $PSScriptRoot "build-android-libbox.ps1")
}

Push-Location (Join-Path $RepoRoot "app")
try {
    if ($SplitPerAbi) {
        flutter build apk --release --split-per-abi
    } else {
        flutter build apk --release
    }
} finally {
    Pop-Location
}
