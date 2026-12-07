param(
    [switch]$SkipCoreFetch
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

if (-not $SkipCoreFetch) {
    & (Join-Path $PSScriptRoot "fetch-cores.ps1")
}

Write-Host "[build-windows] Building Go controller vela-core.exe..."
Push-Location (Join-Path $RepoRoot "core")
try {
    go test ./...
    go build -ldflags="-s -w" -o bin\vela-core.exe ./cmd/vela-core
} finally {
    Pop-Location
}

Write-Host "[build-windows] Building Flutter Windows release..."
Push-Location (Join-Path $RepoRoot "app")
try {
    flutter build windows --release
} finally {
    Pop-Location
}

Write-Host "[build-windows] Release bundle ready at: app\build\windows\x64\runner\Release"
