import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';
import '../core/parsers/mgmt_parser.dart';
import 'n2n_engine.dart';

/// 阶段 2 桌面端真实内核引擎骨架（Windows / macOS / Linux）
/// 后续通过 GitHub Actions 编译的 edge_v26 / edge_v2 可执行文件接入。
class DesktopProcessEngine implements N2nEngine {
  DesktopProcessEngine({this.binaryResolver});

  final String? Function(String version)? binaryResolver;

  final StreamController<N2nEngineState> _stateController =
      StreamController<N2nEngineState>.broadcast();
  final StreamController<LogEntry> _logController =
      StreamController<LogEntry>.broadcast();
  final StreamController<TrafficStats> _statsController =
      StreamController<TrafficStats>.broadcast();
  final StreamController<ParsedMgmtInfo> _peersController =
      StreamController<ParsedMgmtInfo>.broadcast();

  N2nEngineState _state = N2nEngineState.initial;
  Process? _process;
  N2nProfile? _activeProfile;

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

  /// 根据配置生成 edge 启动参数（兼容 v26 与 v2）
  List<String> buildEdgeArgs(N2nProfile profile) {
    final List<String> args = <String>[
      '-f',
      '-c',
      profile.community,
      '-l',
      profile.supernode,
      '-M',
      profile.mtu.toString(),
      '-t',
      profile.managementPort.toString(),
    ];

    if (profile.supernode2.trim().isNotEmpty) {
      args.addAll(<String>['-l', profile.supernode2.trim()]);
    }
    if (profile.key.isNotEmpty) {
      args.addAll(<String>['-k', profile.key]);
    }
    final CipherOption cipher = getCipherOption(profile.cipher);
    args.add(cipher.flag);
    if (profile.ipv4Cidr.isNotEmpty) {
      args.addAll(<String>['-a', profile.ipv4Cidr]);
    }
    if (profile.mac.trim().isNotEmpty) {
      args.addAll(<String>['-m', profile.mac.trim()]);
    }
    if (profile.localPort > 0) {
      args.addAll(<String>['-p', profile.localPort.toString()]);
    }
    if (profile.enableRouting) {
      args.add('-r');
    }
    if (profile.enableMulticast) {
      args.add('-E');
    }
    if (profile.version == 'v2') {
      if (profile.headerEncryption) {
        args.add('-H');
      }
      if (profile.enableCompress) {
        args.add('-z1');
      }
    } else {
      if (profile.ipv6.trim().isNotEmpty) {
        args.addAll(<String>['-y', profile.ipv6.trim()]);
      }
      if (profile.ipFamily == 4) {
        args.add('-4');
      } else if (profile.ipFamily == 6) {
        args.add('-6');
      }
      if (profile.token.trim().isNotEmpty) {
        args.addAll(<String>['-T', profile.token.trim()]);
      }
      if (profile.enableWebSocket) {
        args.add('-w');
      }
      if (profile.enableGamingMode) {
        args.add('-G');
      }
      args.addAll(<String>['-Z', profile.relayStance.toString()]);
    }
    return args;
  }

  @override
  Future<void> start(N2nProfile profile) async {
    _activeProfile = profile;
    final String? binPath = binaryResolver?.call(profile.version);
    if (binPath == null || !File(binPath).existsSync()) {
      _state = N2nEngineState(
        status: N2nConnectionStatus.error,
        detail: '未找到 ${profile.version} 内核二进制文件',
      );
      _stateController.add(_state);
      _logController.add(
        LogEntry(
          timestamp: DateTime.now(),
          level: 0,
          message: '[DesktopEngine] 未找到 ${profile.version} 内核二进制文件，请先完成阶段 2 原生构建。',
        ),
      );
      return;
    }

    _state = const N2nEngineState(status: N2nConnectionStatus.connecting);
    _stateController.add(_state);
    _process = await Process.start(binPath, buildEdgeArgs(profile));
    _process!.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((String line) {
      _logController.add(
        LogEntry(timestamp: DateTime.now(), level: 2, message: line),
      );
    });
    _process!.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((String line) {
      _logController.add(
        LogEntry(timestamp: DateTime.now(), level: 1, message: line),
      );
    });

    _state = N2nEngineState(
      status: N2nConnectionStatus.connected,
      detail: profile.supernode,
      connectedAt: DateTime.now(),
    );
    _stateController.add(_state);
  }

  @override
  Future<void> stop() async {
    _process?.kill();
    _process = null;
    _state = N2nEngineState.initial;
    _stateController.add(_state);
  }

  @override
  Future<void> refreshPeers() async {
    final N2nProfile? profile = _activeProfile;
    if (profile == null) {
      return;
    }
    try {
      final RawDatagramSocket socket =
          await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      socket.send(
        utf8.encode('r\n'),
        InternetAddress.loopbackIPv4,
        profile.managementPort,
      );
      final Completer<String> completer = Completer<String>();
      final StringBuffer buffer = StringBuffer();
      socket.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final Datagram? datagram = socket.receive();
          if (datagram != null) {
            buffer.write(utf8.decode(datagram.data, allowMalformed: true));
          }
        }
      });
      await Future<void>.delayed(const Duration(milliseconds: 250));
      socket.close();
      if (!completer.isCompleted) {
        completer.complete(buffer.toString());
      }
      final String raw = await completer.future;
      _peersController.add(parseMgmtOutput(raw, version: profile.version));
    } catch (e) {
      _logController.add(
        LogEntry(
          timestamp: DateTime.now(),
          level: 1,
          message: '[DesktopEngine] 管理端口查询失败: $e',
        ),
      );
    }
  }

  @override
  void setForeground(bool isForeground) {
    // 阶段 2 接入周期性轮询后在此控制启停
  }

  @override
  void dispose() {
    _process?.kill();
    _stateController.close();
    _logController.close();
    _statsController.close();
    _peersController.close();
  }
}
