param(
    [string]$Version = "1.14.8",
    [switch]$Force
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$BinDir = Join-Path $RepoRoot "core\bin"
$RulesDir = Join-Path $RepoRoot "core\bin\rulesets"
$TargetExe = Join-Path $BinDir "sing-box.exe"

New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
New-Item -ItemType Directory -Force -Path $RulesDir | Out-Null

if ((Test-Path $TargetExe) -and -not $Force) {
    Write-Host "[fetch-cores] sing-box.exe already exists at $TargetExe (use -Force to re-download)"
} else {
    $ArchiveName = "sing-box-$Version-windows-amd64.zip"
    $Url = "https://github.com/SagerNet/sing-box/releases/download/v$Version/$ArchiveName"
    $TempDir = Join-Path $env:TEMP ("vela-singbox-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

    try {
        $ZipPath = Join-Path $TempDir $ArchiveName
        Write-Host "[fetch-cores] Downloading $Url ..."
        Invoke-WebRequest -Uri $Url -OutFile $ZipPath -UseBasicParsing

        Write-Host "[fetch-cores] Extracting archive..."
        Expand-Archive -Path $ZipPath -DestinationPath $TempDir -Force

        $FoundExe = Get-ChildItem -Path $TempDir -Filter "sing-box.exe" -Recurse | Select-Object -First 1
        if (-not $FoundExe) {
            throw "sing-box.exe not found inside $ArchiveName"
        }

        Copy-Item -Path $FoundExe.FullName -Destination $TargetExe -Force
        Write-Host "[fetch-cores] Installed sing-box.exe -> $TargetExe"
    }
    finally {
        if (Test-Path $TempDir) {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host "[fetch-cores] Verifying sing-box version..."
& $TargetExe version

$AppRulesDir = Join-Path $RepoRoot "app\assets\rulesets"
New-Item -ItemType Directory -Force -Path $AppRulesDir | Out-Null
$RuleSets = @("geoip-ir.srs", "geosite-ir.srs", "geosite-category-ads-all.srs")
foreach ($rs in $RuleSets) {
    $DstCore = Join-Path $RulesDir $rs
    $DstAsset = Join-Path $AppRulesDir $rs
    if ((Test-Path $DstCore) -and -not $Force) {
        if (-not (Test-Path $DstAsset)) {
            Copy-Item -Path $DstCore -Destination $DstAsset -Force
        }
        continue
    }
    $RawUrl = "https://raw.githubusercontent.com/Chocolate4U/Iran-sing-box-rules/rule-set/$rs"
    $CdnUrl = "https://cdn.jsdelivr.net/gh/Chocolate4U/Iran-sing-box-rules@rule-set/$rs"
    try {
        Write-Host "[fetch-cores] Downloading rule-set $rs ..."
        Invoke-WebRequest -Uri $RawUrl -OutFile $DstCore -TimeoutSec 25 -UseBasicParsing
    } catch {
        Invoke-WebRequest -Uri $CdnUrl -OutFile $DstCore -TimeoutSec 25 -UseBasicParsing
    }
    Copy-Item -Path $DstCore -Destination $DstAsset -Force
}
