import 'dart:async';

import 'package:flutter/services.dart';

import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';
import '../core/parsers/mgmt_parser.dart';
import 'n2n_engine.dart';

/// 阶段 3 Android VpnService + JNI 双内核桥接骨架
class AndroidVpnEngine implements N2nEngine {
  AndroidVpnEngine();

  static const MethodChannel _method = MethodChannel('com.n2nbox/vpn_method');
  static const EventChannel _events = EventChannel('com.n2nbox/vpn_event');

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

  void _ensureListening() {
    _eventSub ??= _events.receiveBroadcastStream().listen(
      (dynamic rawEvent) {
        if (rawEvent is! Map) {
          return;
        }
        final String type = rawEvent['type']?.toString() ?? '';
        if (type == 'log') {
          _logController.add(
            LogEntry(
              timestamp: DateTime.now(),
              level: (rawEvent['level'] as num?)?.toInt() ?? 2,
              message: rawEvent['message']?.toString() ?? '',
            ),
          );
        } else if (type == 'peers') {
          _peersController.add(
            parseMgmtOutput(
              rawEvent['raw']?.toString() ?? '',
              version: _currentVersion,
            ),
          );
        }
      },
      onError: (_) {},
    );
  }

  @override
  Future<void> start(N2nProfile profile) async {
    _currentVersion = profile.version;
    _ensureListening();
    try {
      await _method.invokeMethod<void>('startVpn', profile.toJson());
      _state = N2nEngineState(
        status: N2nConnectionStatus.connected,
        detail: profile.supernode,
        connectedAt: DateTime.now(),
      );
      _stateController.add(_state);
    } on PlatformException catch (e) {
      _state = N2nEngineState(
        status: N2nConnectionStatus.error,
        detail: e.message ?? 'Android VPN 启动失败',
      );
      _stateController.add(_state);
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _method.invokeMethod<void>('stopVpn');
    } catch (_) {}
    _state = N2nEngineState.initial;
    _stateController.add(_state);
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
