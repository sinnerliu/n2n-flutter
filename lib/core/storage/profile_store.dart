import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/n2n_profile.dart';

class ProfileStoreData {
  const ProfileStoreData({
    required this.profiles,
    required this.activeId,
  });

  final List<N2nProfile> profiles;
  final String activeId;
}

/// 四端统一本地配置持久化存储
class ProfileStore {
  const ProfileStore();

  static const String _keyProfiles = 'n2nbox_profiles_json';
  static const String _keyActiveId = 'n2nbox_active_profile_id';

  Future<ProfileStoreData> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_keyProfiles);
      final String savedActiveId = prefs.getString(_keyActiveId) ?? '';

      if (raw != null && raw.isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List<dynamic> && decoded.isNotEmpty) {
          final List<N2nProfile> normalized = <N2nProfile>[];
          bool needSave = false;
          for (final dynamic item in decoded) {
            if (item is Map<String, dynamic>) {
              final String rawMac = (item['mac'] as String? ?? '').trim();
              if (rawMac.isEmpty) {
                needSave = true;
              }
              normalized.add(N2nProfile.fromJson(item));
            }
          }
          if (normalized.isNotEmpty) {
            final bool hasActive =
                normalized.any((N2nProfile p) => p.id == savedActiveId);
            final String activeId =
                hasActive ? savedActiveId : normalized.first.id;
            if (needSave) {
              await save(normalized, activeId);
            }
            return ProfileStoreData(profiles: normalized, activeId: activeId);
          }
        }
      }
    } catch (_) {
      // 读取失败时回退到默认配置
    }

    final N2nProfile initial = N2nProfile.defaultProfile();
    await save(<N2nProfile>[initial], initial.id);
    return ProfileStoreData(profiles: <N2nProfile>[initial], activeId: initial.id);
  }

  Future<void> save(List<N2nProfile> profiles, String activeId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String encoded =
        jsonEncode(profiles.map((N2nProfile p) => p.toJson()).toList());
    await prefs.setString(_keyProfiles, encoded);
    await prefs.setString(_keyActiveId, activeId);
  }
}
