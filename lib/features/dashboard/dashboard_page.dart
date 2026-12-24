import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/n2n_profile.dart';
import '../../core/models/peer_info.dart';
import '../../core/models/traffic_stats.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../engine/n2n_engine.dart';
import '../../providers/app_providers.dart';
import '../about/about_dialog.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  Timer? _uptimeTimer;

  @override
  void initState() {
    super.initState();
    _uptimeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final N2nEngineState st = ref.read(n2nEngineProvider).currentState;
      if (st.status == N2nConnectionStatus.connected && mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _uptimeTimer?.cancel();
    super.dispose();
  }

  Future<void> _onToggleConnection() async {
    final N2nEngine engine = ref.read(n2nEngineProvider);
    if (engine.currentState.isRunning) {
      await engine.stop();
      return;
    }
    final N2nProfile profile = ref.read(profilesProvider).activeProfile;
    if (profile.supernode.trim().isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在“配置”中填写中心节点地址')),
      );
      ref.read(selectedTabProvider.notifier).state = 3;
      return;
    }
    await engine.start(profile);
  }

  @override
  Widget build(BuildContext context) {
    final ProfilesState profilesState = ref.watch(profilesProvider);
    final N2nProfile profile = profilesState.activeProfile;
    final N2nEngineState engineState =
        ref.watch(engineStateProvider).valueOrNull ?? N2nEngineState.initial;
    final TrafficStats stats =
        ref.watch(trafficStatsProvider).valueOrNull ?? TrafficStats.zero;
    final ParsedMgmtInfo mgmt =
        ref.watch(mgmtInfoProvider).valueOrNull ?? ParsedMgmtInfo.empty;

    final bool isRunning = engineState.isRunning;
    final Duration uptime = engineState.connectedAt != null
        ? DateTime.now().difference(engineState.connectedAt!)
        : Duration.zero;
    final CipherOption cipher = getCipherOption(profile.cipher);
    final String ipDisplay =
        profile.ipv4Cidr.isNotEmpty ? profile.ipv4Cidr : 'DHCP';

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth >= 768;
        final double horizontalPadding = isWide ? 24 : 16;

        return Column(
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  14,
                  horizontalPadding,
                  16,
                ),
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text(
                        'n2nbox',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => showN2nAboutDialog(context),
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
                            '关于',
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
                  _SpeedChartCard(stats: stats),
                  const SizedBox(height: 12),
                  _MetricsGrid(
                    isWide: isWide,
                    stats: stats,
                    mgmt: mgmt,
                    profile: profile,
                    cipherLabel: cipher.label,
                    ipDisplay: ipDisplay,
                    onTapDevices: () =>
                        ref.read(selectedTabProvider.notifier).state = 1,
                  ),
                  const SizedBox(height: 12),
                  _SupernodeSummaryCard(
                    profile: profile,
                    mgmt: mgmt,
                    uptime: uptime,
                    isRunning: isRunning,
                  ),
                ],
              ),
            ),
            if (!isWide)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isRunning ? AppColors.danger : AppColors.primaryBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed: _onToggleConnection,
                    child: Text(
                      isRunning ? '停止连接' : '启动连接',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SpeedChartCard extends StatelessWidget {
  const _SpeedChartCard({required this.stats});

  final TrafficStats stats;

  @override
  Widget build(BuildContext context) {
    final List<FlSpot> txSpots = <FlSpot>[];
    final List<FlSpot> rxSpots = <FlSpot>[];
    double maxY = 1024;

    if (stats.history.isEmpty) {
      txSpots.add(const FlSpot(0, 0));
      txSpots.add(const FlSpot(1, 0));
      rxSpots.add(const FlSpot(0, 0));
      rxSpots.add(const FlSpot(1, 0));
    } else {
      for (int i = 0; i < stats.history.length; i++) {
        final TrafficPoint p = stats.history[i];
        txSpots.add(FlSpot(i.toDouble(), p.txBytesPerSec));
        rxSpots.add(FlSpot(i.toDouble(), p.rxBytesPerSec));
        if (p.txBytesPerSec > maxY) {
          maxY = p.txBytesPerSec;
        }
        if (p.rxBytesPerSec > maxY) {
          maxY = p.rxBytesPerSec;
        }
      }
      if (stats.history.length == 1) {
        txSpots.add(FlSpot(1, stats.history.first.txBytesPerSec));
        rxSpots.add(FlSpot(1, stats.history.first.rxBytesPerSec));
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              '网络速度',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 108,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxY * 1.2,
                  clipData: const FlClipData.all(),
                  titlesData: const FlTitlesData(show: false),
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppColors.border,
                      strokeWidth: 0.7,
                    ),
                  ),
                  lineTouchData: const LineTouchData(enabled: false),
                  lineBarsData: <LineChartBarData>[
                    LineChartBarData(
                      spots: txSpots,
                      isCurved: true,
                      curveSmoothness: 0.25,
                      preventCurveOverShooting: true,
                      color: AppColors.cyan,
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: AppColors.cyan.withOpacity(0.12),
                      ),
                    ),
                    LineChartBarData(
                      spots: rxSpots,
                      isCurved: true,
                      curveSmoothness: 0.25,
                      preventCurveOverShooting: true,
                      color: AppColors.primaryBlue,
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: AppColors.primaryBlue.withOpacity(0.10),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                _SpeedLegendDot(
                  color: AppColors.cyan,
                  label: '↑ 上传: ${formatSpeed(stats.txBytesPerSec)}',
                ),
                const Spacer(),
                _SpeedLegendDot(
                  color: AppColors.primaryBlue,
                  label: '↓ 下载: ${formatSpeed(stats.rxBytesPerSec)}',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedLegendDot extends StatelessWidget {
  const _SpeedLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.isWide,
    required this.stats,
    required this.mgmt,
    required this.profile,
    required this.cipherLabel,
    required this.ipDisplay,
    required this.onTapDevices,
  });

  final bool isWide;
  final TrafficStats stats;
  final ParsedMgmtInfo mgmt;
  final N2nProfile profile;
  final String cipherLabel;
  final String ipDisplay;
  final VoidCallback onTapDevices;

  @override
  Widget build(BuildContext context) {
    final int totalBytes = stats.txBytes + stats.rxBytes;
    final double txRatio = totalBytes > 0 ? stats.txBytes / totalBytes : 0.5;

    final List<Widget> cards = <Widget>[
      // 1. 流量统计
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const Text(
                '流量统计',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: (txRatio * 100).round().clamp(1, 99),
                      child: Container(height: 7, color: AppColors.cyan),
                    ),
                    Expanded(
                      flex: ((1 - txRatio) * 100).round().clamp(1, 99),
                      child: Container(height: 7, color: AppColors.primaryBlue),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '↑ 上传: ${formatBytes(stats.txBytes)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '↓ 下载: ${formatBytes(stats.rxBytes)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
      // 2. 连接设备
      Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTapDevices,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Text(
                      '连接设备',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${mgmt.totalPeers} 台',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${mgmt.p2pCount} 直连 / ${mgmt.pspCount} 中继',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      // 3. 当前配置
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const Text(
                '当前配置',
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                profile.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.greenSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${profile.version.toUpperCase()} · $cipherLabel',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.greenText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      // 4. 虚拟 IP
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const Text(
                '虚拟 IP',
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  ipDisplay,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '虚拟网段 / 自定义',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ];

    if (isWide) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(flex: 22, child: cards[0]),
            const SizedBox(width: 12),
            Expanded(flex: 18, child: cards[1]),
            const SizedBox(width: 12),
            Expanded(flex: 24, child: cards[2]),
            const SizedBox(width: 12),
            Expanded(flex: 36, child: cards[3]),
          ],
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.38,
      children: cards,
    );
  }
}

class _SupernodeSummaryCard extends StatelessWidget {
  const _SupernodeSummaryCard({
    required this.profile,
    required this.mgmt,
    required this.uptime,
    required this.isRunning,
  });

  final N2nProfile profile;
  final ParsedMgmtInfo mgmt;
  final Duration uptime;
  final bool isRunning;

  @override
  Widget build(BuildContext context) {
    final String snHost =
        profile.supernode.trim().isNotEmpty ? profile.supernode.trim() : '未配置';
    final String subText = mgmt.supernodeInfo.isNotEmpty
        ? mgmt.supernodeInfo
        : (isRunning ? '正在同步节点信息...' : '未连接');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Text(
                  '中心节点',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  '运行时长 ${formatDuration(uptime)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              snHost,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: isRunning ? AppColors.green : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
