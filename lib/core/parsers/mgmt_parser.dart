import '../models/peer_info.dart';

/// 清理 WAN 地址中的 unknown_af(...) 占位项
String cleanWanIp(String rawWan) {
  if (rawWan.isEmpty) {
    return '-';
  }
  final List<String> segs = rawWan.split('/');
  final List<String> valid = <String>[];
  for (final String seg in segs) {
    final String s = seg.trim();
    if (s.isEmpty ||
        s.startsWith('unknown_af(') ||
        s.startsWith('unkown_af(')) {
      continue;
    }
    valid.add(s);
  }
  return valid.isNotEmpty ? valid.join(' / ') : rawWan;
}

/// 解析 n2n 本地管理端口输出（兼容 v26 端口 5664 与 v2 端口 5644）
ParsedMgmtInfo parseMgmtOutput(String raw, {String version = 'v26'}) {
  if (raw.trim().isEmpty) {
    return ParsedMgmtInfo.empty;
  }

  final List<PeerItem> peers = <PeerItem>[];
  final List<SupernodeItem> supernodes = <SupernodeItem>[];
  int p2pCount = 0;
  int pspCount = 0;
  String supernodeInfo = '';
  String section = '';

  final List<String> lines = raw.split('\n');
  for (final String rawLine in lines) {
    final String line = rawLine.trim();
    if (line.isEmpty) {
      continue;
    }
    if (line.startsWith('PsP_with:')) {
      section = 'PsP';
      continue;
    }
    if (line.startsWith('P2P_with:')) {
      section = 'P2P';
      continue;
    }
    if (line.startsWith('Relay:')) {
      section = 'Relay';
      continue;
    }
    if (line.startsWith('Supernodes')) {
      section = 'SN';
      continue;
    }
    if (line.startsWith('community:') ||
        line.startsWith('id ') ||
        line.startsWith('---') ||
        line.startsWith('uptime ') ||
        line.startsWith('transop ') ||
        line.startsWith('Tx/rx:') ||
        line.contains('pend/known_peers') ||
        line.startsWith('Type "help"')) {
      continue;
    }

    if (section == 'SN') {
      if (line.contains('|')) {
        final String cleaned = line.replaceFirst(RegExp(r'^l\*\s*\|\s*'), '').trim();
        supernodeInfo = cleaned;
        supernodes.add(
          SupernodeItem(
            id: 'sn_${supernodes.length}',
            active: line.contains('*'),
            mac: '-',
            host: cleaned,
            version: '-',
            tokenStatus: '-',
            hasBrother: false,
          ),
        );
      } else {
        // v2.3_7.8 新格式: " *  <mac>  <sn_host>  <ver>  <Pass|NoTok>  <-b>"
        final List<String> snParts = line.split(RegExp(r'\s+'));
        if (snParts.length >= 3) {
          final bool isActive = snParts[0] == '*';
          final String snMac = snParts[1];
          final String snHost = snParts[2];
          final String snVer =
              snParts.length >= 4 && snParts[3] != '-' ? snParts[3] : '';
          final String tokStatus =
              snParts.length >= 5 && snParts[4] != '-' ? snParts[4] : '';
          final bool hasBrother = snParts.length >= 6 && snParts[5] == '-b';
          supernodes.add(
            SupernodeItem(
              id: 'sn_${supernodes.length}_$snHost',
              active: isActive,
              mac: snMac,
              host: snHost,
              version: snVer,
              tokenStatus: tokStatus,
              hasBrother: hasBrother,
            ),
          );
          if (isActive || supernodeInfo.isEmpty) {
            supernodeInfo = snVer.isNotEmpty ? '$snHost ($snVer)' : snHost;
          }
        }
      }
      continue;
    }

    if (section == 'P2P' || section == 'PsP' || section == 'Relay') {
      final List<String> parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 4) {
        final String mac = parts[1];
        final String virtIp = parts[2];
        final String wanIp = cleanWanIp(parts[3]);
        String verStr = '-';
        String osName = '-';
        String natStr = '';
        if (version == 'v2') {
          verStr = 'v2.8.2';
          osName = parts.length >= 5 ? 'lseen ${parts[4]}s' : '-';
        } else {
          verStr = parts.length >= 5 ? parts[4] : '-';
          osName = parts.length >= 6 ? parts[5] : '-';
          natStr = parts.length >= 7 ? parts.sublist(6).join(' ') : '';
        }
        peers.add(
          PeerItem(
            id: '${section}_${mac}_$virtIp',
            mac: mac,
            virtIp: virtIp,
            wanIp: wanIp,
            version: verStr,
            osName: osName,
            nat: natStr,
            mode: section,
          ),
        );
        if (section == 'P2P') {
          p2pCount++;
        } else {
          pspCount++;
        }
      }
    }
  }

  return ParsedMgmtInfo(
    peers: peers,
    p2pCount: p2pCount,
    pspCount: pspCount,
    supernodeInfo: supernodeInfo,
    supernodes: supernodes,
  );
}
