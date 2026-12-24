import 'package:flutter_test/flutter_test.dart';
import 'package:n2n_flutter/core/models/n2n_profile.dart';
import 'package:n2n_flutter/core/parsers/profile_codec.dart';

void main() {
  group('ProfileCodec 四端互通 JSON 测试', () {
    test('单条配置导出与导入字段完全一致', () {
      final N2nProfile original = N2nProfile.defaultProfile().copyWith(
        id: 'p-1',
        name: '办公室',
        version: 'v26',
        supernode: 'sn.example.com:10084',
        supernode2: 'bak.example.com:10084',
        community: 'office',
        cipher: 'aes',
        key: 'secret123',
        ipv4: '192.168.163.10',
        netmask: '255.255.255.0',
        ipv6: 'fd00::10/64',
        token: 'mytoken',
        enableWebSocket: true,
        enableGamingMode: true,
        relayStance: 2,
      );

      final String jsonText = ProfileCodec.encodeSingle(original);
      final List<N2nProfile> decoded = ProfileCodec.decode(jsonText);

      expect(decoded.length, 1);
      final N2nProfile result = decoded.first;
      expect(result.id, original.id);
      expect(result.name, original.name);
      expect(result.version, 'v26');
      expect(result.supernode, original.supernode);
      expect(result.supernode2, original.supernode2);
      expect(result.cipher, 'aes');
      expect(result.ipv4Cidr, '192.168.163.10/24');
      expect(result.ipv6, 'fd00::10/64');
      expect(result.token, 'mytoken');
      expect(result.enableWebSocket, isTrue);
      expect(result.enableGamingMode, isTrue);
      expect(result.relayStance, 2);
    });

    test('批量配置导出与导入', () {
      final List<N2nProfile> items = <N2nProfile>[
        N2nProfile.empty(1).copyWith(name: '节点 A', version: 'v26'),
        N2nProfile.empty(2).copyWith(
          name: '节点 B',
          version: 'v2',
          headerEncryption: true,
          enableCompress: true,
        ),
      ];

      final String jsonText = ProfileCodec.encodeList(items);
      final List<N2nProfile> decoded = ProfileCodec.decode(jsonText);

      expect(decoded.length, 2);
      expect(decoded[0].name, '节点 A');
      expect(decoded[1].version, 'v2');
      expect(decoded[1].headerEncryption, isTrue);
      expect(decoded[1].enableCompress, isTrue);
    });

    test('拒绝高于当前支持的 schemaVersion', () {
      const String futureJson = '{"schemaVersion": 99, "profile": {}}';
      expect(
        () => ProfileCodec.decode(futureJson),
        throwsA(isA<FormatException>()),
      );
    });

    test('兼容 CIDR 写法自动拆分 netmask', () {
      final N2nProfile p = N2nProfile.fromJson(<String, dynamic>{
        'name': 'CIDR 测试',
        'ipv4': '10.10.0.5/16',
        'community': 'test',
        'supernode': '1.2.3.4:7654',
      });
      expect(p.ipv4, '10.10.0.5');
      expect(p.netmask, '255.255.0.0');
      expect(p.ipv4Cidr, '10.10.0.5/16');
    });
  });
}
