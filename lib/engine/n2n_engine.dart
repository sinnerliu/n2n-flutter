import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';

/// 连接状态枚举
enum N2nConnectionStatus {
  disconnected,
  connecting,
  connected,
  disconnecting,
  error,
}

/// 引擎状态快照
class N2nEngineState {
  const N2nEngineState({
    required this.status,
    this.detail = '',
    this.connectedAt,
  });

  final N2nConnectionStatus status;
  final String detail;
  final DateTime? connectedAt;

  bool get isRunning =>
      status == N2nConnectionStatus.connecting ||
      status == N2nConnectionStatus.connected;

  static const N2nEngineState initial = N2nEngineState(
    status: N2nConnectionStatus.disconnected,
  );
}

/// 四端统一 n2n 内核驱动抽象接口
abstract class N2nEngine {
  Stream<N2nEngineState> get stateStream;
  Stream<LogEntry> get logStream;
  Stream<TrafficStats> get statsStream;
  Stream<ParsedMgmtInfo> get peersStream;

  N2nEngineState get currentState;

  Future<void> start(N2nProfile profile);
  Future<void> stop();
  Future<void> refreshPeers();
  void setForeground(bool isForeground);
  void dispose();
}
