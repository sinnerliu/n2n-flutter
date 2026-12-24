import 'package:flutter_test/flutter_test.dart';
import 'package:n2n_flutter/core/models/n2n_profile.dart';
import 'package:n2n_flutter/engine/desktop_process_engine.dart';

void main() {
  group('DesktopProcessEngine 参数与统计解析测试', () {
    final DesktopProcessEngine engine = DesktopProcessEngine();

    test('v26 参数不包含 -y 与 static: 前缀，且支持双栈 -a', () {
      final N2nProfile profile = N2nProfile.defaultProfile().copyWith(
        version: 'v26',
        community: 'demo',
        supernode: 'sn.example.com:10084',
        supernode2: 'bak.example.com:10084',
        cipher: 'cc20',
        key: 'secret',
        ipv4: '192.168.163.10',
        netmask: '255.255.255.0',
        ipv6: 'fd00::10/64',
        token: 'tok123',
        enableWebSocket: true,
        enableGamingMode: true,
        relayStance: 2,
      );

      final List<String> args = engine.buildEdgeArgs(profile);
      expect(args.contains('-y'), isFalse);
      expect(args.contains('static:192.168.163.10'), isFalse);
      expect(args.contains('192.168.163.10/24'), isTrue);
      expect(args.contains('fd00::10/64'), isTrue);
      expect(args.contains('-T'), isTrue);
      expect(args.contains('tok123'), isTrue);
      expect(args.contains('-w'), isTrue);
      expect(args.contains('-G'), isTrue);
      expect(args.contains('-Z'), isTrue);
      expect(args.contains('2'), isTrue);
    });

    test('v2 参数使用 -a static:<ip> -s <mask> 并携带 -H / -z1', () {
      final N2nProfile profile = N2nProfile.defaultProfile().copyWith(
        version: 'v2',
        community: 'demo2',
        supernode: 'sn2.example.com:7654',
        cipher: 'aes',
        ipv4: '10.0.0.8',
        netmask: '255.255.0.0',
        headerEncryption: true,
        enableCompress: true,
      );

      final List<String> args = engine.buildEdgeArgs(profile);
      expect(args.contains('static:10.0.0.8'), isTrue);
      expect(args.contains('-s'), isTrue);
      expect(args.contains('255.255.0.0'), isTrue);
      expect(args.contains('-H'), isTrue);
      expect(args.contains('-z1'), isTrue);
    });

    test('解析管理端口 Tx/rx 统计行（兼容 n2n6 带 total 与单位缩写格式）', () {
      expect(
        DesktopProcessEngine.parseTxRxBytes('community: demo\nTx/rx: 12345/67890\n'),
        <int>[12345, 67890],
      );
      expect(
        DesktopProcessEngine.parseTxRxBytes(
          'Tx/rx: total 562B/84B | psp 562B/84B | p2p 0/0\n',
        ),
        <int>[562, 84],
      );
      expect(
        DesktopProcessEngine.parseTxRxBytes(
          'Tx/rx: total 1.5K/2M | psp 0/0 | p2p 1.5K/2M\n',
        ),
        <int>[1536, 2097152],
      );
      expect(
        DesktopProcessEngine.parseTxRxBytes(
          'Tx/rx: total 0/0 | psp 0/0 | p2p 0/0\n',
        ),
        <int>[0, 0],
      );
    });
  });
}
