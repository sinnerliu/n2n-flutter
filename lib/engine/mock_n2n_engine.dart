import 'dart:async';
import 'dart:math';

import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';
import '../core/parsers/mgmt_parser.dart';
import 'n2n_engine.dart';

/// 阶段 1 联调用 Mock 引擎：完整模拟 v26 / v2 启动日志、实时流量曲线与管理端口解析
class MockN2nEngine implements N2nEngine {
  MockN2nEngine();

  final StreamController<N2nEngineState> _stateController =
      StreamController<N2nEngineState>.broadcast();
  final StreamController<LogEntry> _logController =
      StreamController<LogEntry>.broadcast();
  final StreamController<TrafficStats> _statsController =
      StreamController<TrafficStats>.broadcast();
  final StreamController<ParsedMgmtInfo> _peersController =
      StreamController<ParsedMgmtInfo>.broadcast();

  final Random _random = Random();
  final List<TrafficPoint> _history = <TrafficPoint>[];

  N2nEngineState _state = N2nEngineState.initial;
  N2nProfile? _activeProfile;
  Timer? _tickTimer;
  bool _isForeground = true;
  int _txBytes = 0;
  int _rxBytes = 0;

  static const int _maxHistoryPoints = 30;

  @override
  Stream<N2nEngineState> get stateStream => _stateController.stream;

  @override
  Stream<LogEntry> get logStream => _logController.stream;

  @override
  Stream<TrafficStats> get statsStream => _statsController.stream;

  @override
  Stream<ParsedMgmtInfo> get peersStream => _peersController.stream;

  @override
  N2nEngineState get currentState => _state;

  void _emitState(N2nEngineState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void _emitLog(int level, String message) {
    if (!_logController.isClosed) {
      _logController.add(
        LogEntry(timestamp: DateTime.now(), level: level, message: message),
      );
    }
  }

  @override
  Future<void> start(N2nProfile profile) async {
    if (_state.isRunning) {
      await stop();
    }
    _activeProfile = profile;
    _txBytes = 0;
    _rxBytes = 0;
    _history.clear();

    _emitState(
      const N2nEngineState(
        status: N2nConnectionStatus.connecting,
        detail: '正在初始化隧道...',
      ),
    );

    final String ipText = profile.ipv4Cidr.isEmpty ? '192.168.254.10/24' : profile.ipv4Cidr;
    _emitLog(
      2,
      '[tun2tap] 初始化: ip=$ipText default_gw=${profile.defaultGateway} routes=2',
    );
    _emitLog(
      2,
      '[ edge.c: 512] Using ${getCipherOption(profile.cipher).label} encryption (${profile.version})',
    );
    _emitLog(
      2,
      profile.version == 'v26'
          ? '[ edge.c: 669] Edge support: IPv4+IPv6 (dual-stack)'
          : '[ edge_utils.c: 418] Starting n2n v2.8.2 engine (mgmt port 5644)',
    );

    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (_state.status != N2nConnectionStatus.connecting) {
      return;
    }

    _emitLog(2, '[ edge.c:7508] Edge started');
    _emitLog(
      2,
      '[ edge.c:5878] [OK] edge <<< === >>> supernode ${profile.supernode}',
    );
    if (profile.supernode2.trim().isNotEmpty) {
      _emitLog(
        2,
        '[ edge.c:5856] Brother supernode: *${profile.supernode2.trim()}',
      );
    }
    _emitLog(
      2,
      '[ edge.c:2393] P2P direct with 192.168.254.8 at 2409:8a00::12:46810',
    );
    _emitLog(2, '[提示] 当前运行在阶段 1 Mock 联调引擎，待阶段 2/3 接入原生内核。');

    _emitState(
      N2nEngineState(
        status: N2nConnectionStatus.connected,
        detail: profile.supernode,
        connectedAt: DateTime.now(),
      ),
    );

    await refreshPeers();
    _restartTimer();
  }

  @override
  Future<void> stop() async {
    _tickTimer?.cancel();
    _tickTimer = null;
    if (_state.status == N2nConnectionStatus.disconnected) {
      return;
    }
    _emitState(
      const N2nEngineState(
        status: N2nConnectionStatus.disconnecting,
        detail: '正在停止隧道...',
      ),
    );
    _emitLog(2, '[n2nbox] 收到停止指令，正在释放虚拟网卡与套接字...');
    await Future<void>.delayed(const Duration(milliseconds: 180));
    _emitState(N2nEngineState.initial);
    _statsController.add(TrafficStats.zero);
    _peersController.add(ParsedMgmtInfo.empty);
    _emitLog(2, '[n2nbox] 已断开连接');
  }

  @override
  Future<void> refreshPeers() async {
    final N2nProfile? profile = _activeProfile;
    if (profile == null || _state.status != N2nConnectionStatus.connected) {
      _peersController.add(ParsedMgmtInfo.empty);
      return;
    }

    final String snHost =
        profile.supernode.trim().isNotEmpty ? profile.supernode.trim() : '127.0.0.1:7654';
    final String sn2Host = profile.supernode2.trim().isNotEmpty
        ? profile.supernode2.trim()
        : 'backup.n2n.example:10084';

    if (profile.version == 'v2') {
      final String mockV2Output = '''
community: ${profile.community}
PsP_with:
id  mac                ip               edge                  lseen
0   FE:11:22:33:44:02  192.168.254.9    183.12.45.67:51748    4
P2P_with:
0   02:AA:BB:CC:DD:08  192.168.254.8    112.45.88.91:46810    1
Supernodes
l* | $snHost
''';
      _peersController.add(parseMgmtOutput(mockV2Output, version: 'v2'));
      return;
    }

    final String mockV26Output = '''
community: ${profile.community}
PsP_with:
id  mac                ip               edge                        ver      os      nat
0   FE:11:22:33:44:02  192.168.254.9    183.12.45.67:51748          2.3_7.8  Linux   port-restr
1   4E:22:33:44:55:14  192.168.254.134  114.25.91.102:39812         2.3_7.8  Linux   symmetric
2   00:33:44:55:66:11  192.168.254.11   210.82.19.65:44120          2.3_7.8  Windows port-restr
P2P_with:
0   02:AA:BB:CC:DD:08  192.168.254.8    112.45.88.91:46810/[2409:8a00::1]:46810  2.3_7.8  Linux   full-cone
Supernodes
 *  1A:2B:3C:4D:EF:63  $snHost   2.3_7.8  NoTok  -b
 -  2C:3D:4E:5F:AA:10  $sn2Host  2.3_7.8  Pass   -
''';
    _peersController.add(parseMgmtOutput(mockV26Output, version: 'v26'));
  }

  @override
  void setForeground(bool isForeground) {
    _isForeground = isForeground;
    if (_state.status == N2nConnectionStatus.connected) {
      _restartTimer();
    }
  }

  void _restartTimer() {
    _tickTimer?.cancel();
    if (!_isForeground) {
      // 切后台或最小化到托盘时暂停高频 UI 刷新
      return;
    }
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state.status != N2nConnectionStatus.connected) {
        return;
      }
      final double tx = (_random.nextDouble() * 4800) + (_random.nextInt(10) == 0 ? 12000 : 80);
      final double rx = (_random.nextDouble() * 3600) + (_random.nextInt(8) == 0 ? 16000 : 40);
      _txBytes += tx.round();
      _rxBytes += rx.round();
      _history.add(TrafficPoint(txBytesPerSec: tx, rxBytesPerSec: rx));
      if (_history.length > _maxHistoryPoints) {
        _history.removeAt(0);
      }
      if (!_statsController.isClosed) {
        _statsController.add(
          TrafficStats(
            txBytes: _txBytes,
            rxBytes: _rxBytes,
            txBytesPerSec: tx,
            rxBytesPerSec: rx,
            history: List<TrafficPoint>.unmodifiable(_history),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _stateController.close();
    _logController.close();
    _statsController.close();
    _peersController.close();
  }
}
