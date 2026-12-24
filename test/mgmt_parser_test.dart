import 'package:flutter_test/flutter_test.dart';
import 'package:n2n_flutter/core/models/peer_info.dart';
import 'package:n2n_flutter/core/parsers/mgmt_parser.dart';

void main() {
  group('parseMgmtOutput 管理端口解析测试', () {
    test('解析 v26 输出（含兄弟节点与 unknown_af 清理）', () {
      const String raw = '''
community: demo
PsP_with:
id  mac                ip               edge                        ver      os      nat
0   FE:11:22:33:44:02  192.168.163.9    183.12.45.67:51748/unknown_af(0) 2.3_7.8 Linux port-restr
P2P_with:
0   02:AA:BB:CC:DD:08  192.168.163.8    112.45.88.91:46810          2.3_7.8  Linux   full-cone
Supernodes
 *  1A:2B:3C:4D:EF:63  sn.example.org:10084   2.3_7.8  NoTok  -b
 -  2C:3D:4E:5F:AA:10  bak.example.org:10084  2.3_7.8  Pass   -
''';
      final ParsedMgmtInfo info = parseMgmtOutput(raw, version: 'v26');

      expect(info.totalPeers, 2);
      expect(info.p2pCount, 1);
      expect(info.pspCount, 1);
      expect(info.peers.first.wanIp, '183.12.45.67:51748');
      expect(info.peers.last.isDirect, isTrue);
      expect(info.supernodes.length, 2);
      expect(info.supernodes.first.active, isTrue);
      expect(info.supernodes.first.hasBrother, isTrue);
      expect(info.supernodes.first.tokenStatus, 'NoTok');
      expect(info.supernodeInfo, 'sn.example.org:10084 (2.3_7.8)');
    });

    test('解析 v2 输出（含旧版 | 分隔符与 lseen）', () {
      const String raw = '''
community: demo
PsP_with:
0   FE:11:22:33:44:02  192.168.163.9    183.12.45.67:51748    7
Supernodes
l* | sn2.example.org:7654
''';
      final ParsedMgmtInfo info = parseMgmtOutput(raw, version: 'v2');

      expect(info.totalPeers, 1);
      expect(info.pspCount, 1);
      expect(info.peers.first.version, 'v2.8.2');
      expect(info.peers.first.osName, 'lseen 7s');
      expect(info.supernodes.length, 1);
      expect(info.supernodes.first.active, isTrue);
      expect(info.supernodeInfo, 'sn2.example.org:7654');
    });
  });
}
