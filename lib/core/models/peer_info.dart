/// 组网对端节点信息
class PeerItem {
  const PeerItem({
    required this.id,
    required this.mac,
    required this.virtIp,
    required this.wanIp,
    required this.version,
    required this.osName,
    required this.nat,
    required this.mode,
  });

  final String id;
  final String mac;
  final String virtIp;
  final String wanIp;
  final String version;
  final String osName;
  final String nat;

  /// 'P2P' | 'PsP' | 'Relay'
  final String mode;

  bool get isDirect => mode == 'P2P';
}

/// 中心节点 / 兄弟节点信息
class SupernodeItem {
  const SupernodeItem({
    required this.id,
    required this.active,
    required this.mac,
    required this.host,
    required this.version,
    required this.tokenStatus,
    required this.hasBrother,
  });

  final String id;
  final bool active;
  final String mac;
  final String host;
  final String version;
  final String tokenStatus;
  final bool hasBrother;
}

/// 管理端口解析结果
class ParsedMgmtInfo {
  const ParsedMgmtInfo({
    required this.peers,
    required this.p2pCount,
    required this.pspCount,
    required this.supernodeInfo,
    required this.supernodes,
  });

  final List<PeerItem> peers;
  final int p2pCount;
  final int pspCount;
  final String supernodeInfo;
  final List<SupernodeItem> supernodes;

  int get totalPeers => peers.length;

  static const ParsedMgmtInfo empty = ParsedMgmtInfo(
    peers: <PeerItem>[],
    p2pCount: 0,
    pspCount: 0,
    supernodeInfo: '',
    supernodes: <SupernodeItem>[],
  );
}
