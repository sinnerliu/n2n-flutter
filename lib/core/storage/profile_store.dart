import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/n2n_profile.dart';
import '../parsers/profile_codec.dart';

class ProfileStoreData {
  const ProfileStoreData({
    required this.profiles,
    required this.activeId,
  });

  final List<N2nProfile> profiles;
  final String activeId;
}

/// 获取桌面端绿色便携模式下的软件根目录：
/// - Windows / Linux：可执行文件所在目录
/// - macOS：`.app` 包所在的上级目录（若不在 `.app/Contents/MacOS` 下则回退可执行文件目录）
Directory resolvePortableAppDir() {
  final Directory exeDir = File(Platform.resolvedExecutable).parent;
  if (Platform.isMacOS) {
    final String normalized = exeDir.path.replaceAll('\\', '/');
    if (normalized.endsWith('.app/Contents/MacOS')) {
      return exeDir.parent.parent.parent;
    }
  }
  return exeDir;
}

/// 四端统一本地配置持久化存储：
/// - Android：使用 shared_preferences
/// - Windows / macOS / Linux（绿色软件）：优先读写软件目录下的 `config/profiles.json`
class ProfileStore {
  const ProfileStore({
    this.portableFileOverride,
    this.forcePortable,
  });

  /// 仅用于单元测试或自定义路径
  final File? portableFileOverride;
  final bool? forcePortable;

  static const String _keyProfiles = 'n2nbox_profiles_json';
  static const String _keyActiveId = 'n2nbox_active_profile_id';
  static const String portableRelativePath = 'config/profiles.json';

  bool get _usePortableFile {
    if (forcePortable != null) {
      return forcePortable!;
    }
    if (kIsWeb) {
      return false;
    }
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  File _resolvePortableFile() {
    if (portableFileOverride != null) {
      return portableFileOverride!;
    }
    final Directory appDir = resolvePortableAppDir();
    final String sep = Platform.pathSeparator;
    return File('${appDir.path}${sep}config${sep}profiles.json');
  }

  /// 当前实际生效的便携配置文件路径（仅桌面端返回非空）
  String? get portableConfigPath =>
      _usePortableFile ? _resolvePortableFile().path : null;

  Future<ProfileStoreData> load() async {
    if (_usePortableFile) {
      final ProfileStoreData? fileData = await _loadFromPortableFile();
      if (fileData != null) {
        return fileData;
      }
    } else {
      final ProfileStoreData? prefData = await _loadFromPreferences();
      if (prefData != null) {
        return prefData;
      }
    }

    final N2nProfile initial = N2nProfile.defaultProfile();
    await save(<N2nProfile>[initial], initial.id);
    return ProfileStoreData(
      profiles: <N2nProfile>[initial],
      activeId: initial.id,
    );
  }

  Future<void> save(List<N2nProfile> profiles, String activeId) async {
    if (_usePortableFile) {
      final bool saved = await _saveToPortableFile(profiles, activeId);
      if (saved) {
        return;
      }
      // 只读目录（如未解包 DMG / 无权限路径）时兜底回退到系统偏好存储
    }
    await _saveToPreferences(profiles, activeId);
  }

  Future<ProfileStoreData?> _loadFromPortableFile() async {
    try {
      final File file = _resolvePortableFile();
      if (!file.existsSync()) {
        // 如果便携文件不存在但系统偏好里有旧数据，不丢数据直接迁移过来
        final ProfileStoreData? fallback = await _loadFromPreferences();
        if (fallback != null) {
          await _saveToPortableFile(fallback.profiles, fallback.activeId);
          return fallback;
        }
        return null;
      }
      final String raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        return null;
      }
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['profiles'] is List) {
        final String savedActiveId = decoded['activeId'] as String? ?? '';
        final List<dynamic> rawList = decoded['profiles'] as List<dynamic>;
        return _normalizeAndMaybePersist(
          rawList,
          savedActiveId,
          persistFile: true,
        );
      }
    } catch (_) {
      // 文件损坏或不可读时返回 null，交由上层初始化默认配置
    }
    return null;
  }

  Future<bool> _saveToPortableFile(
    List<N2nProfile> profiles,
    String activeId,
  ) async {
    try {
      final File file = _resolvePortableFile();
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      final Map<String, dynamic> payload = <String, dynamic>{
        'app': ProfileCodec.appTag,
        'schemaVersion': ProfileCodec.currentSchemaVersion,
        'activeId': activeId,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'profiles': profiles.map((N2nProfile p) => p.toJson()).toList(),
      };
      final String content =
          const JsonEncoder.withIndent('  ').convert(payload);
      await file.writeAsString(content);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<ProfileStoreData?> _loadFromPreferences() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_keyProfiles);
      final String savedActiveId = prefs.getString(_keyActiveId) ?? '';
      if (raw != null && raw.isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List<dynamic> && decoded.isNotEmpty) {
          return _normalizeAndMaybePersist(
            decoded,
            savedActiveId,
            persistFile: false,
          );
        }
      }
    } catch (_) {
      // 读取失败时忽略
    }
    return null;
  }

  Future<void> _saveToPreferences(
    List<N2nProfile> profiles,
    String activeId,
  ) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String encoded =
        jsonEncode(profiles.map((N2nProfile p) => p.toJson()).toList());
    await prefs.setString(_keyProfiles, encoded);
    await prefs.setString(_keyActiveId, activeId);
  }

  Future<ProfileStoreData?> _normalizeAndMaybePersist(
    List<dynamic> decoded,
    String savedActiveId, {
    required bool persistFile,
  }) async {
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
    if (normalized.isEmpty) {
      return null;
    }
    final bool hasActive =
        normalized.any((N2nProfile p) => p.id == savedActiveId);
    final String activeId = hasActive ? savedActiveId : normalized.first.id;
    if (needSave) {
      if (persistFile) {
        await _saveToPortableFile(normalized, activeId);
      } else {
        await _saveToPreferences(normalized, activeId);
      }
    }
    return ProfileStoreData(profiles: normalized, activeId: activeId);
  }
}
