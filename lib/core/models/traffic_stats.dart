/// 单个速率采样点（单位：B/s）
class TrafficPoint {
  const TrafficPoint({
    required this.txBytesPerSec,
    required this.rxBytesPerSec,
  });

  final double txBytesPerSec;
  final double rxBytesPerSec;
}

/// 累计流量与当前瞬时速率
class TrafficStats {
  const TrafficStats({
    required this.txBytes,
    required this.rxBytes,
    required this.txBytesPerSec,
    required this.rxBytesPerSec,
    required this.history,
  });

  final int txBytes;
  final int rxBytes;
  final double txBytesPerSec;
  final double rxBytesPerSec;
  final List<TrafficPoint> history;

  static const TrafficStats zero = TrafficStats(
    txBytes: 0,
    rxBytes: 0,
    txBytesPerSec: 0,
    rxBytesPerSec: 0,
    history: <TrafficPoint>[],
  );
}

/// 运行态日志条目
class LogEntry {
  const LogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });

  final DateTime timestamp;
  final int level; // 0..4
  final String message;
}
