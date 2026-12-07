<div align="center">

<img src="docs/images/banner.png" alt="Vela VPN Banner" width="100%" />

<br/>

[![CI](https://github.com/ShayanTxT/vela-vpn/actions/workflows/ci.yml/badge.svg)](https://github.com/ShayanTxT/vela-vpn/actions/workflows/ci.yml)
[![Release](https://github.com/ShayanTxT/vela-vpn/actions/workflows/release.yml/badge.svg)](https://github.com/ShayanTxT/vela-vpn/actions/workflows/release.yml)
[![Releases](https://img.shields.io/github/v/release/ShayanTxT/vela-vpn?include_prereleases&style=for-the-badge&color=00E5B8)](https://github.com/ShayanTxT/vela-vpn/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Go](https://img.shields.io/badge/Go-vela--core-00ADD8?style=for-the-badge&logo=go&logoColor=white)](https://go.dev)
[![sing-box](https://img.shields.io/badge/sing--box-v1.14.8-00E5B8?style=for-the-badge)](https://sing-box.sagernet.org)
[![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android-38BDF8?style=for-the-badge)](#)
[![License](https://img.shields.io/badge/License-GPL--3.0-F59E0B?style=for-the-badge)](LICENSE)

**Read this in:** **English** | **[فارسی (Persian)](README-fa.md)**

</div>

---

**Vela VPN** is a modern, open-source, cross-platform VPN client for **Windows Desktop** and **Android**, powered by **Flutter**, a **Go** system controller (`vela-core`), and **sing-box (`v1.14.8`)**. Built for real-world anti-censorship workflows, it combines real end-to-end delay testing, isolated multi-subscription management, and dedicated protection for IP-sensitive websites inside a clean bilingual (**English / فارسی RTL**) interface.

## Highlights

* **Real End-to-End Proxy Ping (Zero Fake Tunnel Pings)**
  * Instead of misleading `1-2 ms` TCP handshakes against domestic relay IPs or panel banner links, Vela boots an isolated headless `sing-box` / `libbox` probe and streams real HTTP 204 `URLTest` delays across both **Windows** and **Android**.
  * Automatically identifies and skips subscription status/quota banner nodes (e.g. `1111:2083`, `Remaining`, `مصرف:`) when selecting the fastest server.
* **Strict IP Shield (For IP-Sensitive Websites)**
  * Locks DNS resolution to `ipv4_only` and drops `::/0` IPv6 leaks, blocks browser WebRTC STUN UDP probing (`3478`, `19302`), and enforces encrypted DoH (`remote-dns`).
  * **Dedicated Sensitive-Domain Pinning:** Route domains like AI platforms, exchanges, and payment gateways through a pinned clean static-IP server (`sensitive-node`) independently from your main proxy.
  * **Live Exit IP Verification & IP-Change Alert:** Checks external IP/ASN/ISP through multi-provider fallback (`ipwho.is` → `ipinfo.io` → `ipify.org`) and raises an alert banner if your exit IP rotates under Strict IP Shield.
* **Kill Switch & Auto-Failover**
  * **Kill Switch (`fail-closed`):** Holds Windows System Proxy fail-closed on unexpected core crashes and automatically attempts core recovery so plain ISP traffic never leaks unannounced.
  * **Auto-Failover (`urltest`):** Automatically creates a `sing-box` latency group across healthy nodes in your active subscription for resilient sessions.
* **Anti-DPI & Proxy Chaining**
  * Built-in per-profile **TLS Fragment**, **Multiplex (`h2mux` / `smux` / `yamux`)**, **Proxy Chaining (`detour`, e.g., Relay → WireGuard/Warp)**, and optional **QUIC UDP 443** blocking.
* **Isolated Multi-Subscriptions**
  * Keeps every subscription and manual group separated with quota progress bars, expiry tracking (`subscription-userinfo`), per-group filtering, custom renaming, and configurable background auto-refresh (`Off`, `6h`, `12h`, `24h`, `72h`).
  * Parses share links (`vless://`, `vmess://`, `trojan://`, `ss://` incl. SIP003 plugins, `hy2://`, `tuic://`, `wg://`, `socks://`, `http://`), Base64 bundles, WireGuard `.conf`, Clash/Mihomo YAML, and raw `sing-box` JSON.
* **Bundled Offline Iran & AdBlock Rule-Sets**
  * Ships with local `geoip-ir.srs`, `geosite-ir.srs`, and `geosite-category-ads-all.srs` rule-sets so smart rule routing works offline out of the box.

---

## Screenshots

<table>
  <tr>
    <td width="50%">
      <p align="center"><strong>Desktop Cockpit (English)</strong></p>
      <img src="docs/images/home-desktop-en.png" alt="Vela VPN Desktop Cockpit English" />
    </td>
    <td width="50%">
      <p align="center"><strong>Desktop Cockpit (فارسی RTL)</strong></p>
      <img src="docs/images/home-desktop-fa.png" alt="Vela VPN Desktop Cockpit Persian RTL" />
    </td>
  </tr>
  <tr>
    <td width="50%">
      <p align="center"><strong>Isolated Subscriptions & Real Ping</strong></p>
      <img src="docs/images/profiles-desktop.png" alt="Vela VPN Profiles and Subscriptions" />
    </td>
    <td width="50%">
      <p align="center"><strong>Strict IP Shield & Smart Routing</strong></p>
      <img src="docs/images/routing-desktop.png" alt="Vela VPN Routing and Strict IP Shield" />
    </td>
  </tr>
</table>

<p align="center">
  <strong>Android / Mobile Layout</strong><br/><br/>
  <img src="docs/images/mobile-home.png" alt="Vela VPN Mobile Layout" width="320" />
</p>

---

## Architecture

```mermaid
flowchart LR
    UI["Flutter UI & Shared Config Builder (app/lib/)"] -->|Local Auth HTTP + SSE/NDJSON| CORE["Go Controller vela-core (Windows)"]
    UI -->|MethodChannel + EventChannel| AND["Kotlin VpnService / Tile / BootReceiver (Android)"]
    CORE -->|Supervises + JobObject + WinINet| SB["sing-box v1.14.8 (System Proxy / TUN / Real Probe)"]
    AND -->|JNI / gomobile| LIB["libbox.aar (VpnService TUN + Headless Probe)"]
```

| Layer | Directory | Responsibilities |
| :--- | :--- | :--- |
| **Flutter Client** | [`app/lib/`](app/lib/) | Cross-platform UI, state controller, URI/YAML/JSON parsers, `sing-box v1.14+` config builder, auto-updater timer, QR scan/share, JSON backup/restore. |
| **Windows Controller** | [`core/`](core/) | Supervised `sing-box.exe` runner (`KILL_ON_JOB_CLOSE`), parent-PID watchdog, WinINet proxy snapshot & restore, fail-closed Kill Switch recovery, real URLTest probe, process enumeration, startup registry integration, UAC elevation. |
| **Android Native** | [`app/android/`](app/android/app/src/main/kotlin/dev/velavpn/vela_vpn/) | `VelaVpnService` (`VpnService`), `libbox.aar` bridge, headless `libbox` real delay probe, interactive app list + icon loader, Quick Settings `VelaTileService`, `VelaBootReceiver`. |
| **Build & Packaging** | [`scripts/`](scripts/) | Core & `.srs` rule-set downloader, `libbox.aar` compiler, Windows Release builder, portable ZIP + self-extracting `VelaVPN-Setup-x64.exe` packager. |

---

## Supported Protocols & Transports

| Protocol | Transports | Security | Extras |
| :--- | :--- | :--- | :--- |
| **VLESS** | TCP, WebSocket, gRPC, HTTPUpgrade, HTTP/2 | None, TLS, Reality | `xtls-rprx-vision`, uTLS, Fragment, Mux, Detour |
| **VMess** | TCP, WebSocket, gRPC, HTTPUpgrade, HTTP/2 | None, TLS | Auto/AEAD cipher, Fragment, Mux, Detour |
| **Trojan** | TCP, WebSocket, gRPC, HTTPUpgrade, HTTP/2 | TLS, Reality | uTLS, ALPN, Fragment, Mux, Detour |
| **Shadowsocks** | Direct / SIP003 | AEAD / 2022 ciphers | `plugin` & `plugin_opts`, Mux, Detour |
| **Hysteria2** | QUIC (UDP) | TLS | Salamander `obfs`, `up_mbps` / `down_mbps`, Detour |
| **TUIC v5** | QUIC (UDP) | TLS | `bbr` / `cubic`, `native` / `quic` UDP relay, Detour |
| **WireGuard** | UDP Endpoint | Noise IKpsk2 | Custom MTU, `reserved` bytes (WARP compatible), Detour |
| **SOCKS5 / HTTP** | TCP | None / TLS | Username/password authentication |

---

## Quick Start & Build

### Prerequisites

* **Flutter SDK** (`>= 3.x`) & **Go** (`>= 1.24`)
* **Windows builds:** Visual Studio Build Tools (C++ Desktop workload)
* **Android builds:** Android SDK (Platform 35/36), NDK r27+, JDK 17 (plus `gomobile` if rebuilding `libbox.aar`)

### 1. Build & Package for Windows

```powershell
# Download sing-box v1.14.8 + Iran/Ads .srs rule-sets
./scripts/fetch-cores.ps1

# Run Go tests, build vela-core.exe, compile Flutter Windows Release,
# and generate dist/VelaVPN-Setup-x64.exe + dist/VelaVPN-Portable-x64.zip
./scripts/package-windows.ps1
```

* Compiled bundle: `app/build/windows/x64/runner/Release/vela_vpn.exe`
* Self-extracting Windows Installer: `dist/VelaVPN-Setup-x64.exe` (supports `--silent`, `--dir <path>`, and `--uninstall`)
* Portable archive: `dist/VelaVPN-Portable-x64.zip`

### 2. Build for Android

```powershell
# (Optional) Build app/android/app/libs/libbox.aar from SagerNet/sing-box v1.14.8
./scripts/build-android-libbox.ps1

# Build Android Release APK
./scripts/build-android.ps1
```

> **Android Release Signing:** Create `app/android/key.properties` pointing to your keystore to sign release builds with your own key; if omitted, Gradle falls back to the debug signing config. Keystore files (`*.jks`, `key.properties`) are ignored by `.gitignore`.

### 3. Run Verification Tests

```powershell
# Go controller unit & integration tests (including real sing-box probe checks)
cd core
go test -v -count=1 ./...

# Flutter static analysis, parser & config schema validation (uses sing-box check), and widget tests
cd ../app
flutter analyze --no-pub
flutter test --no-pub
```

---

## Releases & Downloads

Download ready-to-use binaries built automatically by GitHub Actions from **[GitHub Releases](https://github.com/ShayanTxT/vela-vpn/releases)**:
* **Windows Installer:** `VelaVPN-Setup-x64.exe`
* **Windows Portable:** `VelaVPN-Portable-x64.zip`
* **Android APK (Recommended for most phones):** `VelaVPN-Android-arm64-v8a.apk`
* **Android APK (32-bit / Universal):** `VelaVPN-Android-armeabi-v7a.apk` / `app-release.apk`

> Pushing any tag matching `v*` (e.g., `v1.0.0`) automatically compiles Windows & Android release artifacts on GitHub runners and publishes them to Releases.

---

## License

Licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE). Includes compatibility with [`SagerNet/sing-box`](https://github.com/SagerNet/sing-box) and community rule-sets from [`Chocolate4U/Iran-sing-box-rules`](https://github.com/Chocolate4U/Iran-sing-box-rules).
