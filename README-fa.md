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

**زبان:** **[English](README.md)** | **فارسی (Persian)**

</div>

---

**Vela VPN** یک کلاینت VPN متن‌باز و کراس‌پلتفرم برای **ویندوز** و **اندروید** است که با **فلاتر (Flutter)**، کنترلر سیستمی **Go (`vela-core`)** و هسته **sing-box (`v1.14.8`)** ساخته شده است. طراحی این کلاینت بر پایه سادگی، سرعت، پینگ واقعی، جداسازی سابسکریبشن‌ها و حفاظت ویژه برای **سایت‌های حساس به IP** انجام شده است.

## امکانات کلیدی

* **پینگ واقعی درون تونل (بدون پینگ فیک ۱-۲ میلی‌ثانیه)**
  * به جای تست ساده TCP روی IP سرورهای واسط ایران که پینگ کاذب نمایش می‌دهند، در هر دو نسخه **ویندوز** و **اندروید** یک نمونه ایزوله `sing-box` / `libbox` برای اندازه‌گیری **تأخیر واقعی HTTP 204 URLTest** راه‌اندازی می‌شود و نتایج به‌صورت لحظه‌ای در لیست سرورها نمایش داده می‌شوند.
  * نودهای اطلاع‌رسانی پنل‌ها (مثل `مصرف:`، `حجم کل`، `آپدیت کنید`، `1111:2083`) به‌طور خودکار شناسایی شده (`Sub Info`) و هنگام انتخاب سریع‌ترین سرور نادیده گرفته می‌شوند.
* **سپر سایت‌های حساس (Strict IP Shield)**
  * قفل DNS روی **IPv4 تنها (`ipv4_only`)** و رد کامل ترافیک `::/0` برای جلوگیری از نشت یا تغییر IPv6.
  * مسدودسازی پورت‌های UDP مربوط به **WebRTC STUN (`3478`, `19302`)** و اجباری‌سازی DoH رمزنگاری‌شده.
  * **پین کردن سرور اختصاصی ثابت (`sensitive-node`):** دامنه‌های حساس مثل صرافی‌ها، سرویس‌های هوش مصنوعی و درگاه‌ها را به یک سرور ثابت مجزا از سرور اصلی هدایت کنید.
  * **بررسی زنده IP خروجی و هشدار تغییر IP:** پشتیبانی چندسرویسه (`ipwho.is` → `ipinfo.io` → `ipify.org`) به همراه هشدار فوری در داشبورد در صورت تغییر ناگهانی IP خروجی.
* **Kill Switch واقعی و تغییر نود خودکار (Auto-Failover)**
  * **Kill Switch (`fail-closed`):** در صورت کرش ناگهانی هسته در حالت System Proxy، ترافیک را در حالت مسدود امن نگه می‌دارد تا IP اصلی ISP لو نرود و هم‌زمان برای اتصال مجدد تلاش می‌کند.
  * **Auto-Failover (`urltest`):** ساخت گروه تست تاخیر خودکار بین سرورهای سالم سابسکریبشن فعال برای جابه‌جایی بدون قطعی.
* **ضدفیلترینگ پیشرفته و زنجیر کردن پروکسی (Chain / Detour)**
  * پشتیبانی از **TLS Fragment**، **Multiplex (`h2mux` / `smux` / `yamux`)**، مسدودسازی **QUIC (`UDP 443`)**، و عبور دادن یک سرور از دل سرور دیگر (`detour`؛ مثلاً عبور از تانل ایران یا Cloudflare Warp).
* **مدیریت ایزوله سابسکریبشن‌ها**
  * جداسازی کامل سرورهای هر اشتراک و نودهای دستی با فیلتر اختصاصی، تغییر نام، نمایش حجم و زمان انقضا (`subscription-userinfo`) و تایمر **بروزرسانی خودکار** (`غیرفعال` / `۶` / `۱۲` / `۲۴` / `۷۲` ساعته).
  * پشتیبانی از لینک‌های `vless://`، `vmess://`، `trojan://`، `ss://` (با پلاگین SIP003)، `hy2://`، `tuic://`، `wg://`، `socks://`، `http://`، باندل Base64، فایل WireGuard `.conf`، فرمت Clash/Mihomo YAML و JSON خام `sing-box`.
* **دیتابیس داخلی ایران و ضدتبلیغات (GeoIP / GeoSite `.srs`)**
  * فایل‌های `geoip-ir.srs`، `geosite-ir.srs` و `geosite-category-ads-all.srs` درون برنامه باندل شده‌اند تا عبور مستقیم سایت‌های ایرانی و حذف تبلیغات حتی بدون اینترنت آزاد هم کار کند.

---

## تصاویر محیط برنامه

<table>
  <tr>
    <td width="50%">
      <p align="center"><strong>داشبورد دسکتاپ (فارسی RTL)</strong></p>
      <img src="docs/images/home-desktop-fa.png" alt="داشبورد فارسی Vela VPN" />
    </td>
    <td width="50%">
      <p align="center"><strong>داشبورد دسکتاپ (English)</strong></p>
      <img src="docs/images/home-desktop-en.png" alt="داشبورد انگلیسی Vela VPN" />
    </td>
  </tr>
  <tr>
    <td width="50%">
      <p align="center"><strong>سابسکریبشن‌های جداگانه و پینگ واقعی</strong></p>
      <img src="docs/images/profiles-desktop.png" alt="مدیریت سرورها و سابسکریبشن‌ها" />
    </td>
    <td width="50%">
      <p align="center"><strong>سپر سایت‌های حساس و مسیریابی</strong></p>
      <img src="docs/images/routing-desktop.png" alt="مسیریابی و سپر سایت‌های حساس" />
    </td>
  </tr>
</table>

<p align="center">
  <strong>نمای موبایل / اندروید</strong><br/><br/>
  <img src="docs/images/mobile-home.png" alt="نمای موبایل Vela VPN" width="320" />
</p>

---

## قابلیت‌های اختصاصی پلتفرم‌ها

### ویندوز دسکتاپ
* اجرای نظارت‌شده `sing-box.exe` با Windows Job Object (`KILL_ON_JOB_CLOSE`) و watchdog برای بسته شدن بدون باقی ماندن پروسه یا پراکسی خراب.
* حالت **System Proxy** (Registry + `WinINet`) با اسنپ‌شات و بازگردانی خودکار هنگام قطع یا خروج.
* حالت **TUN کامل** با درایور Wintun و درخواست خودکار دسترسی Administrator (UAC).
* نوار عنوان یکپارچه، **System Tray**، گزینه **شروع خودکار با ویندوز (`--minimized`)** و انتخابگر برنامه‌های در حال اجرا برای قوانین `process_name`.
* بسته‌بندی تک‌فایل نصاب (`VelaVPN-Setup-x64.exe`) و نسخه پرتابل (`VelaVPN-Portable-x64.zip`).

### اندروید
* سرویس بومی `VelaVpnService` با هسته کامپایل‌شده `libbox.aar` (`io.nekohasekai.libbox`).
* تست پینگ واقعی درون برنامه از طریق `libbox`.
* **انتخابگر گرافیکی اپلیکیشن‌ها** با آیکون و جستجو برای Split Tunneling در دو حالت **دور زدن (Bypass)** یا **فقط اپ‌های انتخابی (Whitelist)**.
* تایل تنظیمات سریع نوار اعلان (**Quick Settings Tile**)، شروع خودکار پس از روشن شدن گوشی (**Boot Auto-Start**)، اسکن و اشتراک‌گذاری **QR Code** و نوتیفیکیشن سرعت لحظه‌ای.

---

## بیلد و اجرای سورس کد

### پیش‌نیازها
* **Flutter SDK** و **Go 1.24+**
* برای ویندوز: Visual Studio Build Tools (C++ Desktop)
* برای اندروید: Android SDK 35/36، NDK r27+ و JDK 17

### ساخت نسخه ویندوز + فایل نصاب

```powershell
# دانلود sing-box v1.14.8 و فایل‌های rule-set
./scripts/fetch-cores.ps1

# اجرای تست‌های Go، ساخت vela-core.exe، بیلد Release فلاتر
# و ساخت VelaVPN-Setup-x64.exe و VelaVPN-Portable-x64.zip در پوشه dist/
./scripts/package-windows.ps1
```

### ساخت نسخه اندروید

```powershell
# (اختیاری) کامپایل مجدد libbox.aar از سورس رسمی sing-box v1.14.8
./scripts/build-android-libbox.ps1

# ساخت APK
./scripts/build-android.ps1
```

> **امضای Release اندروید:** اگر فایل `app/android/key.properties` و کی‌استور موجود باشد، APK به‌صورت خودکار با کلید اختصاصی Release امضا می‌شود؛ در غیر این صورت از امضای پیش‌فرض debug استفاده خواهد شد. فایل‌های کی‌استور در `.gitignore` ایگنور شده‌اند.

### اجرای تست‌ها

```powershell
cd core
go test -v -count=1 ./...

cd ../app
flutter analyze --no-pub
flutter test --no-pub
```

---

## دانلود و انتشار خودکار (GitHub Releases)

فایل‌های آماده اجرا به‌صورت خودکار توسط GitHub Actions بیلد و در بخش **[GitHub Releases](https://github.com/ShayanTxT/vela-vpn/releases)** منتشر می‌شوند:
* **نصاب ویندوز:** `VelaVPN-Setup-x64.exe`
* **نسخه پرتابل ویندوز:** `VelaVPN-Portable-x64.zip`
* **اندروید (پیشنهادی برای اکثر گوشی‌ها):** `VelaVPN-Android-arm64-v8a.apk`
* **اندروید (۳۲ بیتی / جامع):** `VelaVPN-Android-armeabi-v7a.apk` / `app-release.apk`

> با پوش کردن هر تگ با فرمت `v*` (مثل `v1.0.0`)، سرورهای گیت‌هاب بدون نیاز به اینترنت پرسرعت روی سیستم شما، هر دو نسخه ویندوز و اندروید را بیلد و منتشر می‌کنند.

---

## لایسنس

این پروژه تحت مجوز **GNU GPL v3.0** منتشر شده است ([LICENSE](LICENSE)) و از هسته [`SagerNet/sing-box`](https://github.com/SagerNet/sing-box) و قوانین جامعه [`Chocolate4U/Iran-sing-box-rules`](https://github.com/Chocolate4U/Iran-sing-box-rules) بهره می‌برد.
