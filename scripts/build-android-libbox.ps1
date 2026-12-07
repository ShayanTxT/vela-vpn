param(
    [string]$Version = "1.14.8",
    [string]$Target = "android/arm64,android/arm,android/amd64",
    [string]$WorkDir = "$env:TEMP\vela-singbox-src"
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$LibsDir = Join-Path $RepoRoot "app\android\app\libs"
New-Item -ItemType Directory -Force -Path $LibsDir | Out-Null

# Locate Android SDK & NDK
$AndroidSdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA "Android\Sdk" }
if (-not (Test-Path $AndroidSdk)) {
    throw "Android SDK not found at $AndroidSdk"
}
$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
$env:ANDROID_SDK_HOME = $AndroidSdk

$NdkDir = Get-ChildItem (Join-Path $AndroidSdk "ndk") -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
if (-not $NdkDir) {
    throw "Android NDK not found under $AndroidSdk\ndk. Install it with: sdkmanager `"ndk;27.2.12479018`" `"platforms;android-36`""
}
$env:ANDROID_NDK_HOME = $NdkDir.FullName
$env:NDK = $NdkDir.FullName

if (-not $env:JAVA_HOME -or -not (Test-Path (Join-Path $env:JAVA_HOME "bin\javac.exe"))) {
    $JdkCandidates = @(
        "C:\Program Files\Java\jdk-17",
        "C:\Program Files\Android\Android Studio\jbr"
    ) + (Get-ChildItem "C:\Program Files\Java\jdk*" -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -ExpandProperty FullName)
    foreach ($cand in $JdkCandidates) {
        if ($cand -and (Test-Path (Join-Path $cand "bin\javac.exe"))) {
            $env:JAVA_HOME = $cand
            break
        }
    }
}
if ($env:JAVA_HOME) {
    $env:PATH = (Join-Path $env:JAVA_HOME "bin") + ";" + $env:PATH
}

Write-Host "[libbox] Using Android SDK: $AndroidSdk"
Write-Host "[libbox] Using Android NDK: $($NdkDir.FullName)"
Write-Host "[libbox] Using JAVA_HOME: $($env:JAVA_HOME)"

if (-not (Test-Path $WorkDir)) {
    Write-Host "[libbox] Cloning SagerNet/sing-box v$Version..."
    git clone --depth 1 --branch "v$Version" https://github.com/SagerNet/sing-box.git $WorkDir
}

Push-Location $WorkDir
try {
    $GoBin = Join-Path (go env GOPATH) "bin"
    if ($env:PATH -notlike "*$GoBin*") {
        $env:PATH = "$GoBin;$env:PATH"
    }

    Write-Host "[libbox] Ensuring sagernet gomobile v0.1.12 is installed..."
    go install github.com/sagernet/gomobile/cmd/gomobile@v0.1.12
    go install github.com/sagernet/gomobile/cmd/gobind@v0.1.12
    gomobile init

    $Tags = @(
        "with_gvisor",
        "with_quic",
        "with_wireguard",
        "with_utls",
        "with_clash_api",
        "with_tailscale",
        "ts_omit_logtail",
        "ts_omit_ssh",
        "ts_omit_drive",
        "ts_omit_taildrop",
        "ts_omit_webclient",
        "ts_omit_doctor",
        "ts_omit_capture",
        "ts_omit_kube",
        "ts_omit_aws",
        "ts_omit_synology",
        "ts_omit_bird",
        "badlinkname",
        "tfogo_checklinkname0"
    ) -join ","

    $LdFlags = "-X github.com/sagernet/sing-box/constant.Version=$Version -X runtime.godebugDefault=multipathtcp=0,tlssha1=1 -checklinkname=0 -s -w -buildid="
    $DestAar = Join-Path $LibsDir "libbox.aar"

    $NdkBin = Join-Path $NdkDir.FullName "toolchains\llvm\prebuilt\windows-x86_64\bin"
    if (Test-Path $NdkBin) {
        $env:PATH = "$NdkBin;$env:PATH"
    }

    Write-Host "[libbox] Running gomobile bind for $Target..."
    $BindArgs = @(
        "bind",
        "-v",
        "-o", $DestAar,
        "-target", $Target,
        "-androidapi", "24",
        "-javapkg", "io.nekohasekai",
        "-libname", "box",
        "-trimpath",
        "-buildvcs=false",
        "-ldflags", $LdFlags,
        "-tags", $Tags,
        "./experimental/libbox"
    )
    & gomobile @BindArgs
    if ($LASTEXITCODE -ne 0) {
        throw "gomobile bind exited with code $LASTEXITCODE"
    }

    if (-not (Test-Path $DestAar)) {
        throw "libbox.aar was not created at $DestAar"
    }
    Write-Host "[libbox] Built libbox.aar -> $DestAar"
} finally {
    Pop-Location
}
