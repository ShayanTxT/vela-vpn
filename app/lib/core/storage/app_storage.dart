import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/vpn_models.dart';

class AppStorage {
  static const _profilesKey = 'vela_profiles_v1';
  static const _subsKey = 'vela_subscriptions_v1';
  static const _routingKey = 'vela_routing_v1';
  static const _settingsKey = 'vela_settings_v1';
  static const _selectedProfileKey = 'vela_selected_profile_v1';

  Future<List<VpnProfile>> loadProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => VpnProfile.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveProfiles(List<VpnProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _profilesKey,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
  }

  Future<List<SubscriptionGroup>> loadSubscriptions() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_subsKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => SubscriptionGroup.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveSubscriptions(List<SubscriptionGroup> subs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _subsKey,
      jsonEncode(subs.map((s) => s.toJson()).toList()),
    );
  }

  Future<RoutingSettings> loadRouting() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_routingKey);
    if (raw == null || raw.isEmpty) return const RoutingSettings();
    return RoutingSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveRouting(RoutingSettings routing) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_routingKey, jsonEncode(routing.toJson()));
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return const AppSettings();
    return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<String?> loadSelectedProfileId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_selectedProfileKey);
  }

  Future<void> saveSelectedProfileId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_selectedProfileKey);
    } else {
      await prefs.setString(_selectedProfileKey, id);
    }
  }
}
