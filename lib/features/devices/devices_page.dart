import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/n2n_profile.dart';
import '../../core/models/peer_info.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';

class DevicesPage extends ConsumerWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ParsedMgmtInfo mgmt =
        ref.watch(mgmtInfoProvider).valueOrNull ?? ParsedMgmtInfo.empty;
    final N2nProfile profile = ref.watch(profilesProvider).activeProfile;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth >= 768;
        final double horizontalPadding = isWide ? 24 : 16;

        return ListView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            14,
            horizontalPadding,
            20,
          ),
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '设备',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '在线 ${mgmt.totalPeers} 台 · ${mgmt.p2pCount} 直连 / ${mgmt.pspCount} 中继',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => ref.read(n2nEngineProvider).refreshPeers(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      '刷新',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (mgmt.supernodes.isNotEmpty) ...<Widget>[
              _SupernodesCard(
                supernodes: mgmt.supernodes,
                isV2: profile.version == 'v2',
              ),
              const SizedBox(height: 12),
            ],
            if (mgmt.peers.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 34,
                  ),
                  child: Column(
                    children: <Widget>[
                      const Icon(
                        Icons.devices_other_rounded,
                        size: 36,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '暂无在线设备',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '启动连接后将通过本地管理端口 ${profile.managementPort} 查询设备列表',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (isWide && mgmt.peers.length > 1)
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: mgmt.peers.map((PeerItem peer) {
                  final double cardWidth =
                      (constraints.maxWidth - horizontalPadding * 2 - 12) / 2;
                  return SizedBox(
                    width: cardWidth,
                    child: _PeerCard(peer: peer),
                  );
                }).toList(),
              )
            else
              ...mgmt.peers.map(
                (PeerItem peer) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _PeerCard(peer: peer),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SupernodesCard extends StatelessWidget {
  const _SupernodesCard({
    required this.supernodes,
    required this.isV2,
  });

  final List<SupernodeItem> supernodes;
  final bool isV2;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[
            AppColors.supernodeCardStart,
            AppColors.supernodeCardEnd,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primaryBlue.withOpacity(0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            isV2 ? '中心节点' : '中心节点 / 兄弟节点',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          ...List<Widget>.generate(supernodes.length, (int i) {
            final SupernodeItem sn = supernodes[i];
            return Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          sn.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: sn.active
                                ? AppColors.primaryBlue
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (sn.active)
                        const _StatusPill(
                          label: '活跃',
                          bgColor: AppColors.greenSoft,
                          textColor: AppColors.greenText,
                        )
                      else
                        _StatusPill(
                          label: isV2 ? '备用' : '兄弟/备用',
                          bgColor: AppColors.primaryBlueSoft,
                          textColor: AppColors.primaryBlue,
                        ),
                      if (!isV2 && sn.hasBrother) ...<Widget>[
                        const SizedBox(width: 6),
                        const _StatusPill(
                          label: '-b',
                          bgColor: AppColors.warningSoft,
                          textColor: AppColors.warningText,
                        ),
                      ],
                    ],
                  ),
                  if (sn.mac != '-' || sn.version.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      <String>[
                        if (sn.mac != '-') 'MAC: ${sn.mac}',
                        if (sn.version.isNotEmpty && sn.version != '-')
                          '版本: ${sn.version}',
                        if (sn.tokenStatus.isNotEmpty && sn.tokenStatus != '-')
                          sn.tokenStatus,
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _PeerCard extends StatelessWidget {
  const _PeerCard({required this.peer});

  final PeerItem peer;

  @override
  Widget build(BuildContext context) {
    final bool isDirect = peer.isDirect;
    final String badgeText = isDirect ? 'P2P 直连' : 'PsP 中继';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    peer.virtIp,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _StatusPill(
                  label: badgeText,
                  bgColor:
                      isDirect ? AppColors.greenSoft : AppColors.warningSoft,
                  textColor:
                      isDirect ? AppColors.greenText : AppColors.warningText,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'MAC: ${peer.mac}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'WAN: ${peer.wanIp}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              <String>[
                '版本: ${peer.version}',
                '系统: ${peer.osName}',
                if (peer.nat.isNotEmpty) 'NAT: ${peer.nat}',
              ].join(' · '),
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}
