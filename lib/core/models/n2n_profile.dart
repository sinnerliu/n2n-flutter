import 'dart:math';

/// 加密算法选项
class CipherOption {
  const CipherOption({
    required this.value,
    required this.label,
    required this.flag,
    required this.requireKey,
  });

  final String value;
  final String label;
  final String flag;
  final bool requireKey;
}

/// 日志等级选项
class TraceLevelOption {
  const TraceLevelOption({required this.value, required this.label});

  final int value;
  final String label;
}

/// v26 中继姿态选项 (-Z)
class RelayStanceOption {
  const RelayStanceOption({required this.value, required this.label});

  final int value;
  final String label;
}

const List<CipherOption> kCipherOptions = <CipherOption>[
  CipherOption(value: 'cc20', label: 'ChaCha20', flag: '-A4', requireKey: true),
  CipherOption(value: 'aes', label: 'AES-CBC', flag: '-A3', requireKey: true),
  CipherOption(value: 'tf', label: 'Twofish', flag: '-A2', requireKey: false),
  CipherOption(value: 'speck', label: 'Speck', flag: '-A5', requireKey: true),
  CipherOption(value: 'none', label: '不加密', flag: '-A1', requireKey: false),
];

const List<TraceLevelOption> kTraceLevelOptions = <TraceLevelOption>[
  TraceLevelOption(value: 0, label: '错误 (ERROR)'),
  TraceLevelOption(value: 1, label: '警告 (WARNING)'),
  TraceLevelOption(value: 2, label: '常规 (NORMAL)'),
  TraceLevelOption(value: 3, label: '信息 (INFO)'),
  TraceLevelOption(value: 4, label: '调试 (DEBUG)'),
];

const List<RelayStanceOption> kRelayStanceOptions = <RelayStanceOption>[
  RelayStanceOption(value: 1, label: '1 - 默认 (Default)'),
  RelayStanceOption(value: 0, label: '0 - 拒绝 (Refuse)'),
  RelayStanceOption(value: 2, label: '2 - 愿意 (Willing)'),
  RelayStanceOption(value: 3, label: '3 - 强制 (Force)'),
];

CipherOption getCipherOption(String cipher) {
  for (final CipherOption opt in kCipherOptions) {
    if (opt.value == cipher) {
      return opt;
    }
  }
  return kCipherOptions.first;
}

String getTraceLevelLabel(int level) {
  for (final TraceLevelOption opt in kTraceLevelOptions) {
    if (opt.value == level) {
      return opt.label;
    }
  }
  return kTraceLevelOptions[2].label;
}

/// 生成本地管理随机 MAC（02:xx:xx:xx:xx:xx）
String generateRandomMac([Random? random]) {
  final Random rng = random ?? Random();
  final List<String> bytes = <String>['02'];
  for (int i = 1; i < 6; i++) {
    bytes.add(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return bytes.join(':');
}

/// 将子网掩码转为前缀长度
int netmaskToPrefix(String mask) {
  final List<String> parts = mask.trim().split('.');
  if (parts.length != 4) {
    return 24;
  }
  int bits = 0;
  for (int i = 0; i < 4; i++) {
    final int? octet = int.tryParse(parts[i]);
    if (octet == null || octet < 0 || octet > 255) {
      return 24;
    }
    for (int b = 7; b >= 0; b--) {
      if ((octet & (1 << b)) != 0) {
        bits++;
      } else {
        return bits;
      }
    }
  }
  return bits;
}

/// 将前缀长度转为子网掩码
String prefixToNetmask(int prefix) {
  final int p = prefix.clamp(0, 32);
  final List<int> out = <int>[0, 0, 0, 0];
  int rem = p;
  for (int i = 0; i < 4; i++) {
    if (rem >= 8) {
      out[i] = 255;
      rem -= 8;
    } else if (rem > 0) {
      out[i] = (0xFF << (8 - rem)) & 0xFF;
      rem = 0;
    }
  }
  return '${out[0]}.${out[1]}.${out[2]}.${out[3]}';
}

/// n2n 客户端配置模型（四端统一 JSON 互通）
class N2nProfile {
  const N2nProfile({
    required this.id,
    required this.name,
    required this.version,
    required this.community,
    required this.key,
    required this.cipher,
    required this.supernode,
    required this.supernode2,
    required this.ipv4,
    required this.netmask,
    required this.ipv6,
    required this.defaultGateway,
    required this.defaultGateway6,
    required this.dnsServer,
    required this.mac,
    required this.ipFamily,
    required this.localPort,
    required this.traceLevel,
    required this.enableDefaultRoute,
    required this.customRoutes,
    required this.mtu,
    required this.enableMulticast,
    required this.enableCompress,
    required this.enableRouting,
    required this.headerEncryption,
    required this.token,
    required this.enableWebSocket,
    required this.enableGamingMode,
    required this.relayStance,
  });

  final String id;
  final String name;
  final String version; // 'v26' | 'v2'
  final String community;
  final String key;
  final String cipher;
  final String supernode;
  final String supernode2;
  final String ipv4;
  final String netmask;
  final String ipv6; // 仅 v26
  final String defaultGateway;
  final String defaultGateway6; // 仅 v26
  final String dnsServer;
  final String mac;
  final int ipFamily; // 0: 自动, 4: IPv4, 6: IPv6 (仅 v26)
  final int localPort; // 0: 随机
  final int traceLevel; // 0..4
  final bool enableDefaultRoute;
  final String customRoutes;
  final int mtu;
  final bool enableMulticast;
  final bool enableCompress; // v2: -z1 LZO 压缩
  final bool enableRouting;
  final bool headerEncryption; // v2: -H 报头加密
  final String token; // v26: -T 认证令牌
  final bool enableWebSocket; // v26: -w
  final bool enableGamingMode; // v26: -G
  final int relayStance; // v26: -Z (0..3)

  /// 对应内核本地管理端口（v26: 5664, v2: 5644）
  int get managementPort => version == 'v2' ? 5644 : 5664;

  /// 格式化为 IPv4 CIDR 展示文本
  String get ipv4Cidr {
    final String ip = ipv4.trim();
    if (ip.isEmpty) {
      return '';
    }
    if (ip == 'dhcp' || ip.contains('/')) {
      return ip;
    }
    return '$ip/${netmaskToPrefix(netmask.isEmpty ? '255.255.255.0' : netmask)}';
  }

  /// 生成默认配置
  factory N2nProfile.defaultProfile() {
    return N2nProfile(
      id: 'default-profile',
      name: '默认配置',
      version: 'v26',
      community: 'mynetwork',
      key: '',
      cipher: 'cc20',
      supernode: '127.0.0.1:7654',
      supernode2: '',
      ipv4: '192.168.254.10',
      netmask: '255.255.255.0',
      ipv6: '',
      defaultGateway: '192.168.254.1',
      defaultGateway6: '',
      dnsServer: '',
      mac: generateRandomMac(),
      ipFamily: 0,
      localPort: 0,
      traceLevel: 2,
      enableDefaultRoute: false,
      customRoutes: '',
      mtu: 1290,
      enableMulticast: false,
      enableCompress: false,
      enableRouting: true,
      headerEncryption: false,
      token: '',
      enableWebSocket: false,
      enableGamingMode: false,
      relayStance: 1,
    );
  }

  /// 创建空白新配置
  factory N2nProfile.empty(int seq) {
    final int ts = DateTime.now().millisecondsSinceEpoch;
    return N2nProfile(
      id: 'profile-$ts-$seq',
      name: '新配置 $seq',
      version: 'v26',
      community: 'mynetwork',
      key: '',
      cipher: 'cc20',
      supernode: '',
      supernode2: '',
      ipv4: '192.168.254.10',
      netmask: '255.255.255.0',
      ipv6: '',
      defaultGateway: '192.168.254.1',
      defaultGateway6: '',
      dnsServer: '',
      mac: generateRandomMac(),
      ipFamily: 0,
      localPort: 0,
      traceLevel: 2,
      enableDefaultRoute: false,
      customRoutes: '',
      mtu: 1290,
      enableMulticast: false,
      enableCompress: false,
      enableRouting: true,
      headerEncryption: false,
      token: '',
      enableWebSocket: false,
      enableGamingMode: false,
      relayStance: 1,
    );
  }

  /// 从 JSON 映射安全反序列化并归一化
  factory N2nProfile.fromJson(Map<String, dynamic> json) {
    String ipv4 = (json['ipv4'] as String? ?? '192.168.254.10').trim();
    String netmask = (json['netmask'] as String? ?? '255.255.255.0').trim();
    if (ipv4.contains('/')) {
      final List<String> parts = ipv4.split('/');
      ipv4 = parts[0].trim();
      final int? prefix = int.tryParse(parts[1].trim());
      if (prefix != null && prefix >= 0 && prefix <= 32) {
        netmask = prefixToNetmask(prefix);
      }
    }

    final int rawMtu = (json['mtu'] as num?)?.toInt() ?? 1290;
    final int rawStance = (json['relayStance'] as num?)?.toInt() ?? 1;
    final int rawTrace = (json['traceLevel'] as num?)?.toInt() ?? 2;
    final String rawMac = (json['mac'] as String? ?? '').trim();

    return N2nProfile(
      id: (json['id'] as String? ?? '').trim().isNotEmpty
          ? (json['id'] as String).trim()
          : 'profile-${DateTime.now().millisecondsSinceEpoch}',
      name: (json['name'] as String? ?? '').trim().isNotEmpty
          ? (json['name'] as String).trim()
          : '未命名配置',
      version: json['version'] == 'v2' ? 'v2' : 'v26',
      community: json['community'] as String? ?? 'mynetwork',
      key: json['key'] as String? ?? '',
      cipher: json['cipher'] as String? ?? 'cc20',
      supernode: json['supernode'] as String? ?? '',
      supernode2: json['supernode2'] as String? ?? '',
      ipv4: ipv4,
      netmask: netmask.isEmpty ? '255.255.255.0' : netmask,
      ipv6: json['ipv6'] as String? ?? '',
      defaultGateway: json['defaultGateway'] as String? ?? '',
      defaultGateway6: json['defaultGateway6'] as String? ?? '',
      dnsServer: json['dnsServer'] as String? ?? '',
      mac: rawMac.isNotEmpty ? rawMac : generateRandomMac(),
      ipFamily: (json['ipFamily'] as num?)?.toInt() ?? 0,
      localPort: (json['localPort'] as num?)?.toInt() ?? 0,
      traceLevel: rawTrace.clamp(0, 4),
      enableDefaultRoute: json['enableDefaultRoute'] as bool? ?? false,
      customRoutes: json['customRoutes'] as String? ?? '',
      mtu: rawMtu > 0 ? rawMtu : 1290,
      enableMulticast: json['enableMulticast'] as bool? ?? false,
      enableCompress: json['enableCompress'] as bool? ?? false,
      enableRouting: json['enableRouting'] as bool? ?? true,
      headerEncryption: json['headerEncryption'] as bool? ?? false,
      token: (json['token'] as String? ?? '').trim(),
      enableWebSocket: json['enableWebSocket'] as bool? ?? false,
      enableGamingMode: json['enableGamingMode'] as bool? ?? false,
      relayStance: rawStance.clamp(0, 3),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'version': version,
      'community': community,
      'key': key,
      'cipher': cipher,
      'supernode': supernode,
      'supernode2': supernode2,
      'ipv4': ipv4,
      'netmask': netmask,
      'ipv6': ipv6,
      'defaultGateway': defaultGateway,
      'defaultGateway6': defaultGateway6,
      'dnsServer': dnsServer,
      'mac': mac,
      'ipFamily': ipFamily,
      'localPort': localPort,
      'traceLevel': traceLevel,
      'enableDefaultRoute': enableDefaultRoute,
      'customRoutes': customRoutes,
      'mtu': mtu,
      'enableMulticast': enableMulticast,
      'enableCompress': enableCompress,
      'enableRouting': enableRouting,
      'headerEncryption': headerEncryption,
      'token': token,
      'enableWebSocket': enableWebSocket,
      'enableGamingMode': enableGamingMode,
      'relayStance': relayStance,
    };
  }

  N2nProfile copyWith({
    String? id,
    String? name,
    String? version,
    String? community,
    String? key,
    String? cipher,
    String? supernode,
    String? supernode2,
    String? ipv4,
    String? netmask,
    String? ipv6,
    String? defaultGateway,
    String? defaultGateway6,
    String? dnsServer,
    String? mac,
    int? ipFamily,
    int? localPort,
    int? traceLevel,
    bool? enableDefaultRoute,
    String? customRoutes,
    int? mtu,
    bool? enableMulticast,
    bool? enableCompress,
    bool? enableRouting,
    bool? headerEncryption,
    String? token,
    bool? enableWebSocket,
    bool? enableGamingMode,
    int? relayStance,
  }) {
    return N2nProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      version: version ?? this.version,
      community: community ?? this.community,
      key: key ?? this.key,
      cipher: cipher ?? this.cipher,
      supernode: supernode ?? this.supernode,
      supernode2: supernode2 ?? this.supernode2,
      ipv4: ipv4 ?? this.ipv4,
      netmask: netmask ?? this.netmask,
      ipv6: ipv6 ?? this.ipv6,
      defaultGateway: defaultGateway ?? this.defaultGateway,
      defaultGateway6: defaultGateway6 ?? this.defaultGateway6,
      dnsServer: dnsServer ?? this.dnsServer,
      mac: mac ?? this.mac,
      ipFamily: ipFamily ?? this.ipFamily,
      localPort: localPort ?? this.localPort,
      traceLevel: traceLevel ?? this.traceLevel,
      enableDefaultRoute: enableDefaultRoute ?? this.enableDefaultRoute,
      customRoutes: customRoutes ?? this.customRoutes,
      mtu: mtu ?? this.mtu,
      enableMulticast: enableMulticast ?? this.enableMulticast,
      enableCompress: enableCompress ?? this.enableCompress,
      enableRouting: enableRouting ?? this.enableRouting,
      headerEncryption: headerEncryption ?? this.headerEncryption,
      token: token ?? this.token,
      enableWebSocket: enableWebSocket ?? this.enableWebSocket,
      enableGamingMode: enableGamingMode ?? this.enableGamingMode,
      relayStance: relayStance ?? this.relayStance,
    );
  }
}
