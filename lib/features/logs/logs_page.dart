import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/traffic_stats.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/app_providers.dart';

class LogsPage extends ConsumerStatefulWidget {
  const LogsPage({super.key});

  @override
  ConsumerState<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends ConsumerState<LogsPage> {
  final ScrollController _scrollController = ScrollController();
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (!_scrollController.hasClients) {
        return;
      }
      final double distanceToBottom =
          _scrollController.position.maxScrollExtent - _scrollController.offset;
      _autoScroll = distanceToBottom < 48;
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_autoScroll || !_scrollController.hasClients) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _copyLogs(List<LogEntry> logs) async {
    final String text = logs
        .map((LogEntry e) => '${formatLogTime(e.timestamp)} ${e.message}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制全部日志到剪贴板')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<LogEntry> logs = ref.watch(logsProvider);
    ref.listen<List<LogEntry>>(logsProvider, (_, __) => _scrollToBottom());

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth >= 768;
        final double horizontalPadding = isWide ? 24 : 16;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            14,
            horizontalPadding,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        '日志',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '共 ${logs.length} 条记录',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  _HeaderPillButton(
                    label: '复制',
                    bgColor: AppColors.primaryBlueSoft,
                    textColor: AppColors.primaryBlue,
                    onTap: logs.isEmpty ? null : () => _copyLogs(logs),
                  ),
                  const SizedBox(width: 8),
                  _HeaderPillButton(
                    label: '清空',
                    bgColor: const Color(0xFFE9ECEF),
                    textColor: AppColors.textPrimary,
                    onTap: logs.isEmpty
                        ? null
                        : () => ref.read(logsProvider.notifier).clear(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.terminalBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: logs.isEmpty
                      ? const Center(
                          child: Text(
                            '暂无运行日志',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF7D8590),
                            ),
                          ),
                        )
                      : SelectionArea(
                          child: ListView.builder(
                            controller: _scrollController,
                            itemCount: logs.length,
                            itemBuilder: (BuildContext context, int index) {
                              final LogEntry entry = logs[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '${formatLogTime(entry.timestamp)} ${entry.message}',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    height: 1.4,
                                    color: entry.level == 0
                                        ? const Color(0xFFFF7B72)
                                        : entry.level == 1
                                            ? const Color(0xFFF2CC60)
                                            : AppColors.terminalText,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeaderPillButton extends StatelessWidget {
  const _HeaderPillButton({
    required this.label,
    required this.bgColor,
    required this.textColor,
    required this.onTap,
  });

  final String label;
  final Color bgColor;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}
