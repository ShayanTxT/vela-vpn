class VelaStrings {
  final bool fa;
  const VelaStrings(this.fa);

  String get appTitle => 'Vela VPN';
  String get navHome => fa ? 'اتصال' : 'Connect';
  String get navProfiles => fa ? 'سرورها' : 'Profiles';
  String get navRouting => fa ? 'مسیریابی' : 'Routing';
  String get navLogs => fa ? 'لاگ‌ها' : 'Logs';
  String get navSettings => fa ? 'تنظیمات' : 'Settings';

  String get disconnected => fa ? 'قطع' : 'Disconnected';
  String get connecting => fa ? 'در حال اتصال...' : 'Connecting...';
  String get connected => fa ? 'متصل' : 'Connected';
  String get error => fa ? 'خطا' : 'Error';

  String get tapToConnect => fa ? 'برای اتصال ضربه بزنید' : 'Tap to Connect';
  String get tapToDisconnect => fa ? 'برای قطع ضربه بزنید' : 'Tap to Disconnect';
  String get noProfileSelected =>
      fa ? 'هیچ سروری انتخاب نشده است' : 'No server selected';
  String get addServerHint => fa
      ? 'از تب سرورها لینک، سابسکریپشن یا QR اضافه کنید'
      : 'Add a URI, subscription, or QR from Profiles';

  String get connectionMode => fa ? 'حالت اتصال' : 'Connection Mode';
  String get systemProxy => fa ? 'پراکسی سیستم' : 'System Proxy';
  String get tunMode => fa ? 'تونل کامل (TUN)' : 'TUN VPN';
  String get manualMode => fa ? 'فقط پورت محلی' : 'Manual Port';

  String get routingMode => fa ? 'حالت مسیریابی' : 'Routing Mode';
  String get ruleMode => fa ? 'هوشمند (Rule)' : 'Smart Rule';
  String get globalMode => fa ? 'همه ترافیک (Global)' : 'Global';
  String get directMode => fa ? 'مستقیم (Direct)' : 'Direct';

  String get downloadSpeed => fa ? 'سرعت دانلود' : 'Download';
  String get uploadSpeed => fa ? 'سرعت آپلود' : 'Upload';
  String get totalTraffic => fa ? 'حجم مصرفی جلسه' : 'Session Traffic';
  String get sessionTime => fa ? 'مدت اتصال' : 'Uptime';
  String get realDelay => fa ? 'تست تاخیر واقعی' : 'Real Delay';
  String get testing => fa ? 'در حال تست...' : 'Testing...';

  String get strictIpShield => fa ? 'سپر سایت‌های حساس' : 'Strict IP Shield';
  String get strictIpDesc => fa
      ? 'قفل IPv4 خروجی، مسدودسازی نشت WebRTC و DNS رمزنگاری‌شده'
      : 'Locks exit IPv4, blocks WebRTC STUN leaks, enforces DoH';
  String get checkExitIp => fa ? 'بررسی IP خروجی' : 'Check Exit IP';
  String get allGroups => fa ? 'همه' : 'All';
  String get manualGroup => fa ? 'دستی' : 'Manual';
  String get pinnedSensitive => fa ? 'پین سایت‌های حساس' : 'Sensitive Pin';
  String get infoBannerTag => fa ? 'اطلاعیه ساب' : 'Sub Info';

  String get importClipboard => fa ? 'ایمپورت از کلیپ‌بورد' : 'Import Clipboard';
  String get addSubscription => fa ? 'افزودن سابسکریپشن' : 'Add Subscription';
  String get addManual => fa ? 'افزودن دستی / لینک' : 'Add URI / Manual';
  String get scanQr => fa ? 'اسکن QR' : 'Scan QR';
  String get pingAll => fa ? 'پینگ واقعی' : 'Real Ping';
  String get selectFastest => fa ? 'سریع‌ترین' : 'Auto Fastest';
  String get refreshAll => fa ? 'بروزرسانی همه' : 'Refresh All';
  String get subscriptions => fa ? 'اشتراک‌ها (Subscriptions)' : 'Subscriptions';
  String get servers => fa ? 'لیست سرورها' : 'Servers';

  String get bypassLan => fa ? 'عبور مستقیم شبکه محلی (LAN)' : 'Bypass LAN & Private IPs';
  String get bypassIran => fa ? 'عبور مستقیم ایران (GeoIP/GeoSite)' : 'Bypass Iran (GeoIP/GeoSite)';
  String get blockAds => fa ? 'مسدودسازی تبلیغات (Rule-Set)' : 'Block Ads (Rule-Set)';
  String get killSwitch => fa ? 'Kill Switch (جلوگیری از نشت هنگام قطعی)' : 'Kill Switch (Fail-Closed Guard)';
  String get autoFailover => fa ? 'تغییر نود خودکار (Auto-Failover)' : 'Auto-Failover (URLTest)';
  String get blockQuic => fa ? 'مسدودسازی QUIC/HTTP3 (ثبات و عبور بهتر)' : 'Block QUIC UDP 443';
  String get customRules => fa ? 'قوانین سفارشی' : 'Custom Rules';
  String get addRule => fa ? 'افزودن قانون' : 'Add Rule';
  String get splitTunneling => fa ? 'تفکیک برنامه‌ها (اندروید)' : 'Per-App Split Tunneling';
  String get editProfile => fa ? 'ویرایش سرور' : 'Edit Profile';
  String get runAtStartup => fa ? 'شروع خودکار با روشن شدن ویندوز' : 'Launch on Windows startup';

  String get liveLogs => fa ? 'لاگ زنده هسته' : 'Live Core Logs';
  String get activeConnections => fa ? 'اتصالات فعال' : 'Active Connections';
  String get clear => fa ? 'پاک کردن' : 'Clear';
  String get closeAll => fa ? 'بستن همه' : 'Close All';

  String get language => fa ? 'زبان برنامه' : 'Language';
  String get portsAndNetwork => fa ? 'پورت‌ها و شبکه' : 'Ports & Network';
  String get dnsAndCore => fa ? 'DNS و هسته sing-box' : 'DNS & Core';
  String get appBehavior => fa ? 'رفتار برنامه' : 'App Behavior';
  String get adminElevation => fa ? 'دسترسی Administrator (برای TUN)' : 'Administrator Privilege (TUN)';
  String get elevateNow => fa ? 'ارتقای دسترسی (UAC)' : 'Elevate Now';
  String get elevatedOk => fa ? 'دسترسی Admin فعال است' : 'Running as Administrator';
  String get backupRestore => fa ? 'پشتیبان‌گیری و بازیابی' : 'Backup & Restore';
  String get exportJson => fa ? 'خروجی فایل تنظیمات' : 'Export Backup';
  String get importJson => fa ? 'بازیابی از فایل' : 'Restore Backup';
}
