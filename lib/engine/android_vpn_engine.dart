import 'dart:async';

import 'package:flutter/services.dart';

import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';
import '../core/parsers/mgmt_parser.dart';
import 'n2n_engine.dart';

/// Android VpnService + JNI 双内核桥接引擎
class AndroidVpnEngine implements N2nEngine {
  AndroidVpnEngine();

  static const MethodChannel _method = MethodChannel('com.n2nbox/vpn_method');
  static const EventChannel _events = EventChannel('com.n2nbox/vpn_event');

  static const int _maxHistoryPoints = 30;
  final List<TrafficPoint> _history = <TrafficPoint>[];

  final StreamController<N2nEngineState> _stateController =
      StreamController<N2nEngineState>.broadcast();
  final StreamController<LogEntry> _logController =
      StreamController<LogEntry>.broadcast();
  final StreamController<TrafficStats> _statsController =
      StreamController<TrafficStats>.broadcast();
  final StreamController<ParsedMgmtInfo> _peersController =
      StreamController<ParsedMgmtInfo>.broadcast();

  StreamSubscription<dynamic>? _eventSub;
  N2nEngineState _state = N2nEngineState.initial;
  String _currentVersion = 'v26';
  int _lastTxBytes = 0;
  int _lastRxBytes = 0;
  DateTime? _lastStatsAt;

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

  void _ensureListening() {
    _eventSub ??= _events.receiveBroadcastStream().listen(
      (dynamic rawEvent) {
        if (rawEvent is! Map) {
          return;
        }
        final String type = rawEvent['type']?.toString() ?? '';
        switch (type) {
          case 'state':
            _handleStateEvent(
              rawEvent['status']?.toString() ?? '',
              rawEvent['detail']?.toString() ?? '',
            );
            break;
          case 'log':
            _emitLog(
              (rawEvent['level'] as num?)?.toInt() ?? 2,
              rawEvent['message']?.toString() ?? '',
            );
            break;
          case 'stats':
            _handleStatsEvent(
              (rawEvent['txBytes'] as num?)?.toInt() ?? 0,
              (rawEvent['rxBytes'] as num?)?.toInt() ?? 0,
            );
            break;
          case 'peers':
            if (!_peersController.isClosed) {
              _peersController.add(
                parseMgmtOutput(
                  rawEvent['raw']?.toString() ?? '',
                  version: _currentVersion,
                ),
              );
            }
            break;
        }
      },
      onError: (_) {},
    );
  }

  void _handleStateEvent(String status, String detail) {
    switch (status) {
      case 'connecting':
        _emitState(
          N2nEngineState(
            status: N2nConnectionStatus.connecting,
            detail: detail,
          ),
        );
        break;
      case 'connected':
        _emitState(
          N2nEngineState(
            status: N2nConnectionStatus.connected,
            detail: detail,
            connectedAt: _state.connectedAt ?? DateTime.now(),
          ),
        );
        break;
      case 'disconnecting':
        _emitState(
          N2nEngineState(
            status: N2nConnectionStatus.disconnecting,
            detail: detail,
          ),
        );
        break;
      case 'error':
        _emitState(
          N2nEngineState(
            status: N2nConnectionStatus.error,
            detail: detail,
          ),
        );
        break;
      default:
        _resetStats();
        _emitState(N2nEngineState.initial);
        if (!_peersController.isClosed) {
          _peersController.add(ParsedMgmtInfo.empty);
        }
        break;
    }
  }

  void _handleStatsEvent(int txBytes, int rxBytes) {
    final DateTime now = DateTime.now();
    double txRate = 0;
    double rxRate = 0;

    if (_lastStatsAt != null) {
      final double elapsedSec =
          now.difference(_lastStatsAt!).inMilliseconds / 1000.0;
      if (elapsedSec > 0.2) {
        txRate = txBytes >= _lastTxBytes ? (txBytes - _lastTxBytes) / elapsedSec : 0;
        rxRate = rxBytes >= _lastRxBytes ? (rxBytes - _lastRxBytes) / elapsedSec : 0;
      }
    }
    _lastTxBytes = txBytes;
    _lastRxBytes = rxBytes;
    _lastStatsAt = now;

    _history.add(TrafficPoint(txBytesPerSec: txRate, rxBytesPerSec: rxRate));
    if (_history.length > _maxHistoryPoints) {
      _history.removeAt(0);
    }

    if (!_statsController.isClosed) {
      _statsController.add(
        TrafficStats(
          txBytes: txBytes,
          rxBytes: rxBytes,
          txBytesPerSec: txRate,
          rxBytesPerSec: rxRate,
          history: List<TrafficPoint>.unmodifiable(_history),
        ),
      );
    }
  }

  void _resetStats() {
    _lastTxBytes = 0;
    _lastRxBytes = 0;
    _lastStatsAt = null;
    _history.clear();
    if (!_statsController.isClosed) {
      _statsController.add(TrafficStats.zero);
    }
  }

  @override
  Future<void> start(N2nProfile profile) async {
    _currentVersion = profile.version;
    _resetStats();
    _ensureListening();
    _emitState(
      const N2nEngineState(
        status: N2nConnectionStatus.connecting,
        detail: '正在请求 VPN 授权...',
      ),
    );
    try {
      await _method.invokeMethod<void>('startVpn', profile.toJson());
    } on PlatformException catch (e) {
      _emitLog(0, '[AndroidEngine] ${e.message ?? 'VPN 启动失败'}');
      _emitState(
        N2nEngineState(
          status: N2nConnectionStatus.error,
          detail: e.message ?? 'Android VPN 启动失败',
        ),
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _method.invokeMethod<void>('stopVpn');
    } catch (_) {}
    _resetStats();
    _emitState(N2nEngineState.initial);
    if (!_peersController.isClosed) {
      _peersController.add(ParsedMgmtInfo.empty);
    }
  }

  @override
  Future<void> refreshPeers() async {
    try {
      await _method.invokeMethod<void>('refreshPeers');
    } catch (_) {}
  }

  @override
  void setForeground(bool isForeground) {
    try {
      _method.invokeMethod<void>('setForeground', isForeground);
    } catch (_) {}
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _stateController.close();
    _logController.close();
    _statsController.close();
    _peersController.close();
  }
}
