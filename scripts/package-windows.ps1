param(
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

if (-not $SkipBuild) {
    & (Join-Path $PSScriptRoot "build-windows.ps1")
}

$ReleaseDir = Join-Path $RepoRoot "app\build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $ReleaseDir "vela_vpn.exe"))) {
    throw "Windows Release bundle not found at $ReleaseDir"
}

$DistDir = Join-Path $RepoRoot "dist"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$ZipPath = Join-Path $DistDir "VelaVPN-Portable-x64.zip"
if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
Write-Host "[package-windows] Creating portable archive -> $ZipPath"
Compress-Archive -Path (Join-Path $ReleaseDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal

$StubExe = Join-Path $DistDir "vela-setup-stub.exe"
$SetupExe = Join-Path $DistDir "VelaVPN-Setup-x64.exe"
if (Test-Path $SetupExe) { Remove-Item $SetupExe -Force }

Push-Location (Join-Path $RepoRoot "core")
try {
    Write-Host "[package-windows] Building self-extracting installer..."
    go build -ldflags="-H=windowsgui -s -w" -o $StubExe ./cmd/vela-setup
} finally {
    Pop-Location
}

$outStream = [System.IO.File]::Create($SetupExe)
try {
    $stubBytes = [System.IO.File]::ReadAllBytes($StubExe)
    $zipBytes = [System.IO.File]::ReadAllBytes($ZipPath)
    $outStream.Write($stubBytes, 0, $stubBytes.Length)
    $outStream.Write($zipBytes, 0, $zipBytes.Length)
} finally {
    $outStream.Dispose()
}
Remove-Item $StubExe -ErrorAction SilentlyContinue

$Iscc = (Get-Command iscc -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
if (-not $Iscc) {
    $Iscc = @("C:\Program Files (x86)\Inno Setup 6\ISCC.exe", "C:\Program Files\Inno Setup 6\ISCC.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
}
if ($Iscc) {
    Write-Host "[package-windows] Building Inno Setup installer..."
    & $Iscc (Join-Path $PSScriptRoot "installer.iss")
}

Write-Host "[package-windows] Artifacts ready in $DistDir"
