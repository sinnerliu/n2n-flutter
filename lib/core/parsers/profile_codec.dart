import 'dart:convert';

import '../models/n2n_profile.dart';

/// 四端互通 JSON 配置格式编解码器（schemaVersion = 1）
/// 支持单条配置或批量配置列表的导入与导出。
class ProfileCodec {
  const ProfileCodec._();

  static const int currentSchemaVersion = 1;
  static const String appTag = 'n2nbox-flutter';

  /// 导出单条配置为格式化 JSON 字符串
  static String encodeSingle(N2nProfile profile) {
    final Map<String, dynamic> payload = <String, dynamic>{
      'app': appTag,
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'profile': profile.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 导出多条配置为格式化 JSON 字符串
  static String encodeList(List<N2nProfile> profiles) {
    final Map<String, dynamic> payload = <String, dynamic>{
      'app': appTag,
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'profiles': profiles.map((N2nProfile p) => p.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 解析 JSON 字符串，兼容：
  /// 1) {"schemaVersion": 1, "profile": {...}}
  /// 2) {"schemaVersion": 1, "profiles": [{...}, ...]}
  /// 3) 直接的单个配置对象 {...}
  /// 4) 直接的配置数组 [{...}, ...]
  static List<N2nProfile> decode(String jsonText) {
    final String trimmed = jsonText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('配置内容为空');
    }

    final dynamic decoded = jsonDecode(trimmed);
    if (decoded is List<dynamic>) {
      return _decodeProfileList(decoded);
    }

    if (decoded is Map<String, dynamic>) {
      final dynamic schema = decoded['schemaVersion'];
      if (schema is num && schema.toInt() > currentSchemaVersion) {
        throw FormatException(
          '配置版本 ($schema) 高于当前客户端支持版本 ($currentSchemaVersion)',
        );
      }

      if (decoded.containsKey('profiles') && decoded['profiles'] is List) {
        return _decodeProfileList(decoded['profiles'] as List<dynamic>);
      }

      if (decoded.containsKey('profile') &&
          decoded['profile'] is Map<String, dynamic>) {
        return <N2nProfile>[
          N2nProfile.fromJson(decoded['profile'] as Map<String, dynamic>),
        ];
      }

      // 裸对象兜底
      if (decoded.containsKey('supernode') || decoded.containsKey('community')) {
        return <N2nProfile>[N2nProfile.fromJson(decoded)];
      }
    }

    throw const FormatException('无法识别的 n2nbox JSON 配置格式');
  }

  static List<N2nProfile> _decodeProfileList(List<dynamic> rawList) {
    final List<N2nProfile> result = <N2nProfile>[];
    for (final dynamic item in rawList) {
      if (item is Map<String, dynamic>) {
        result.add(N2nProfile.fromJson(item));
      }
    }
    if (result.isEmpty) {
      throw const FormatException('配置列表中没有有效配置');
    }
    return result;
  }
}
