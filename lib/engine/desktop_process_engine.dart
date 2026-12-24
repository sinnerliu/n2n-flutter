import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';
import '../core/parsers/mgmt_parser.dart';
import '../core/storage/profile_store.dart';
import '../platform/desktop_net_stats.dart';
import 'n2n_engine.dart';

/// 解析桌面端软件内置内核可执行文件路径：
/// - Windows: `<appDir>/bin/edge_<version>.exe`
/// - Linux: `<appDir>/bin/edge_<version>`
/// - macOS: 优先 `.app/Contents/Resources/bin/edge_<version>`，其次 `<appDir>/bin/edge_<version>`
String? resolveDesktopEdgeBinary(String version) {
  final String normalized = version == 'v2' ? 'v2' : 'v26';
  final String exeName =
      Platform.isWindows ? 'edge_$normalized.exe' : 'edge_$normalized';
  final String sep = Platform.pathSeparator;
  final List<String> candidates = <String>[];

  if (Platform.isMacOS) {
    final Directory exeDir = File(Platform.resolvedExecutable).parent;
    final String exeDirPath = exeDir.path.replaceAll('\\', '/');
    if (exeDirPath.endsWith('.app/Contents/MacOS')) {
      candidates.add(<String>[exeDir.parent.path, 'Resources', 'bin', exeName].join(sep));
    }
  }

  final Directory appDir = resolvePortableAppDir();
  candidates.add('${appDir.path}${sep}bin$sep$exeName');

  for (final String path in candidates) {
    if (File(path).existsSync()) {
      return path;
    }
  }
  return null;
}

/// 阶段 2 桌面端真实内核引擎（Windows / macOS / Linux）
/// 直接驱动随包分发的 `edge_v26` / `edge_v2` 子进程，并通过本地 UDP 管理端口查询状态与设备列表。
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

  static const int _maxHistoryPoints = 30;
  final List<TrafficPoint> _history = <TrafficPoint>[];
  final DesktopNetStatsReader _netStatsReader = DesktopNetStatsReader();

  N2nEngineState _state = N2nEngineState.initial;
  Process? _process;
  N2nProfile? _activeProfile;
  Timer? _pollTimer;
  bool _isForeground = true;
  bool _stopping = false;
  bool _polling = false;
  bool _loggedStatsSource = false;
  int _lastTxBytes = 0;
  int _lastRxBytes = 0;
  int? _baseTxBytes;
  int? _baseRxBytes;
  DateTime? _lastTxChangeAt;
  DateTime? _lastRxChangeAt;
  double _smoothTxRate = 0;
  double _smoothRxRate = 0;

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

  /// 根据配置生成与真实 `n2n6 (v26)` / `cnn2n (v2)` 完全一致的启动参数
  List<String> buildEdgeArgs(N2nProfile profile) {
    final List<String> args = <String>[
      '-f',
      '-c',
      profile.community,
      '-l',
      profile.supernode,
    ];

    if (profile.supernode2.trim().isNotEmpty) {
      args.addAll(<String>['-l', profile.supernode2.trim()]);
    }
    if (profile.key.isNotEmpty) {
      args.addAll(<String>['-k', profile.key]);
    }
    final CipherOption cipher = getCipherOption(profile.cipher);
    args.add(cipher.flag);

    if (profile.localPort > 0) {
      args.addAll(<String>['-p', profile.localPort.toString()]);
    }
    if (profile.mac.trim().isNotEmpty) {
      args.addAll(<String>['-m', profile.mac.trim()]);
    }
    if (profile.mtu > 0) {
      args.addAll(<String>['-M', profile.mtu.toString()]);
    }
    if (profile.enableRouting) {
      args.add('-r');
    }
    if (profile.enableMulticast) {
      args.add('-E');
    }

    if (profile.version == 'v2') {
      // cnn2n v2.8.2：静态 IPv4 使用 -a static:<ip> -s <netmask>
      final String ipRaw = profile.ipv4.trim();
      if (ipRaw.isNotEmpty) {
        if (ipRaw == 'dhcp') {
          args.addAll(<String>['-a', 'dhcp:0.0.0.0']);
        } else {
          final String ipOnly = ipRaw.contains('/') ? ipRaw.split('/').first : ipRaw;
          String mask = profile.netmask.trim().isEmpty
              ? '255.255.255.0'
              : profile.netmask.trim();
          if (ipRaw.contains('/')) {
            final int? plen = int.tryParse(ipRaw.split('/').last.trim());
            if (plen != null && plen >= 0 && plen <= 32) {
              mask = prefixToNetmask(plen);
            }
          }
          args.addAll(<String>['-a', 'static:$ipOnly', '-s', mask]);
        }
      }
      if (profile.headerEncryption) {
        args.add('-H');
      }
      if (profile.enableCompress) {
        args.add('-z1');
      }
    } else {
      // n2n6 v2.3_7.8：已移除 -y；静态 IPv4 不得带 static: 前缀（含 ':' 会被识别为 IPv6）
      if (profile.ipFamily == 4) {
        args.add('-4');
      } else if (profile.ipFamily == 6) {
        args.add('-6');
      }
      final String ipRaw = profile.ipv4.trim();
      if (ipRaw.isNotEmpty && ipRaw != 'dhcp') {
        args.addAll(<String>['-a', profile.ipv4Cidr]);
      }
      if (profile.ipv6.trim().isNotEmpty) {
        args.addAll(<String>['-a', profile.ipv6.trim()]);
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
      if (profile.relayStance >= 0 &&
          profile.relayStance <= 3 &&
          profile.relayStance != 1) {
        args.addAll(<String>['-Z', profile.relayStance.toString()]);
      }
    }

    return args;
  }

  /// 解析带单位缩写或纯数字的字节字符串（对齐 n2n6 fmt_bytes：0 / 562B / 1.2K / 3.4M / 1.1G / 2T）
  static int? _parseHumanBytes(String input) {
    final String s = input.trim();
    final RegExp re = RegExp(r'^(\d+(?:\.\d+)?)\s*([BKMGT]i?B?)?$', caseSensitive: false);
    final Match? m = re.firstMatch(s);
    if (m == null) {
      return null;
    }
    final double? value = double.tryParse(m.group(1) ?? '');
    if (value == null) {
      return null;
    }
    final String unit = (m.group(2) ?? '').toUpperCase();
    double multiplier = 1;
    if (unit.startsWith('K')) {
      multiplier = 1024;
    } else if (unit.startsWith('M')) {
      multiplier = 1024 * 1024;
    } else if (unit.startsWith('G')) {
      multiplier = 1024 * 1024 * 1024;
    } else if (unit.startsWith('T')) {
      multiplier = 1024 * 1024 * 1024 * 1024;
    }
    return (value * multiplier).round();
  }

  /// 解析管理端口 `Tx/rx:` 统计行：
  /// - n2n6 格式：`Tx/rx: total 1.2K/3.4M | psp 512B/1.1K | p2p 700B/3.4M`
  /// - 兼容纯数字：`Tx/rx: 1234/5678`
  static List<int>? parseTxRxBytes(String raw) {
    final RegExp re = RegExp(
      r'Tx/rx:\s*(?:total\s+)?([0-9.]+\s*[BKMGT]?i?B?)\s*/\s*([0-9.]+\s*[BKMGT]?i?B?)',
      caseSensitive: false,
    );
    final Match? m = re.firstMatch(raw);
    if (m == null) {
      return null;
    }
    final int? tx = _parseHumanBytes(m.group(1) ?? '');
    final int? rx = _parseHumanBytes(m.group(2) ?? '');
    if (tx == null || rx == null) {
      return null;
    }
    return <int>[tx, rx];
  }

  @override
  Future<void> start(N2nProfile profile) async {
    if (_state.isRunning) {
      await stop();
    }
    _stopping = false;
    _activeProfile = profile;
    _lastTxBytes = 0;
    _lastRxBytes = 0;
    _baseTxBytes = null;
    _baseRxBytes = null;
    _lastTxChangeAt = null;
    _lastRxChangeAt = null;
    _smoothTxRate = 0;
    _smoothRxRate = 0;
    _loggedStatsSource = false;
    _netStatsReader.reset();
    _history.clear();

    final String? binPath =
        (binaryResolver ?? resolveDesktopEdgeBinary)(profile.version);
    if (binPath == null || !File(binPath).existsSync()) {
      _emitState(
        N2nEngineState(
          status: N2nConnectionStatus.error,
          detail: '未找到 ${profile.version} 内核文件',
        ),
      );
      _emitLog(
        0,
        '[DesktopEngine] 未找到 ${profile.version} 内核可执行文件（bin/edge_${profile.version}）。',
      );
      return;
    }

    final List<String> args = buildEdgeArgs(profile);
    _emitState(
      const N2nEngineState(
        status: N2nConnectionStatus.connecting,
        detail: '正在启动 edge 进程...',
      ),
    );
    _emitLog(2, '[DesktopEngine] 启动内核: $binPath ${args.join(' ')}');

    try {
      final Process proc = await Process.start(binPath, args);
      _process = proc;

      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((String line) => _emitLog(2, line));
      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((String line) => _emitLog(1, line));

      proc.exitCode.then((int code) {
        if (_stopping) {
          return;
        }
        _pollTimer?.cancel();
        _pollTimer = null;
        _process = null;
        _emitLog(
          code == 0 ? 2 : 0,
          '[DesktopEngine] edge 进程已退出，退出码=$code',
        );
        _emitState(
          code == 0
              ? N2nEngineState.initial
              : N2nEngineState(
                  status: N2nConnectionStatus.error,
                  detail: 'edge 退出码: $code',
                ),
        );
        if (!_statsController.isClosed) {
          _statsController.add(TrafficStats.zero);
        }
        if (!_peersController.isClosed) {
          _peersController.add(ParsedMgmtInfo.empty);
        }
      });

      _emitState(
        N2nEngineState(
          status: N2nConnectionStatus.connected,
          detail: profile.supernode,
          connectedAt: DateTime.now(),
        ),
      );
      _restartPollTimer();
      await refreshPeers();
    } catch (e) {
      _emitLog(0, '[DesktopEngine] 启动失败（请检查虚拟网卡驱动或权限）: $e');
      _emitState(
        N2nEngineState(
          status: N2nConnectionStatus.error,
          detail: '启动失败: $e',
        ),
      );
    }
  }

  @override
  Future<void> stop() async {
    _stopping = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_process != null) {
      _emitState(
        const N2nEngineState(
          status: N2nConnectionStatus.disconnecting,
          detail: '正在停止 edge 进程...',
        ),
      );
      _process?.kill();
      _process = null;
      _emitLog(2, '[DesktopEngine] 已停止 edge 进程');
    }
    _emitState(N2nEngineState.initial);
    if (!_statsController.isClosed) {
      _statsController.add(TrafficStats.zero);
    }
    if (!_peersController.isClosed) {
      _peersController.add(ParsedMgmtInfo.empty);
    }
  }

  @override
  Future<void> refreshPeers() async {
    final N2nProfile? profile = _activeProfile;
    if (profile == null ||
        _state.status != N2nConnectionStatus.connected ||
        _polling) {
      return;
    }
    _polling = true;

    RawDatagramSocket? socket;
    try {
      // 1. 读取系统虚拟网卡计数（Windows GetIfEntry / Linux sysfs）
      int? osSessionTx;
      int? osSessionRx;
      final List<int>? osStats =
          await _netStatsReader.readTxRxByIp(profile.ipv4);
      if (osStats != null) {
        _baseTxBytes ??= osStats[0];
        _baseRxBytes ??= osStats[1];
        osSessionTx = osStats[0] >= _baseTxBytes!
            ? osStats[0] - _baseTxBytes!
            : osStats[0];
        osSessionRx = osStats[1] >= _baseRxBytes!
            ? osStats[1] - _baseRxBytes!
            : osStats[1];
      }

      // 2. 查询本地管理端口（设备列表 + Tx/rx 兜底）
      socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      final String command = profile.version == 'v2' ? '\n' : 'status\n';
      socket.send(
        utf8.encode(command),
        InternetAddress.loopbackIPv4,
        profile.managementPort,
      );

      final StringBuffer buffer = StringBuffer();
      final StreamSubscription<RawSocketEvent> sub = socket.listen(
        (RawSocketEvent event) {
          if (event == RawSocketEvent.read) {
            final Datagram? datagram = socket?.receive();
            if (datagram != null) {
              buffer.write(utf8.decode(datagram.data, allowMalformed: true));
            }
          }
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 220));
      await sub.cancel();

      final String raw = buffer.toString();
      List<int>? mgmtStats;
      if (raw.trim().isNotEmpty) {
        if (!_peersController.isClosed) {
          _peersController.add(parseMgmtOutput(raw, version: profile.version));
        }
        mgmtStats = parseTxRxBytes(raw);
      }

      // 3. 合并统计：上/下载分别取系统网卡与管理端口的较大值，防止单一数据源偏小或 TAP-Windows dwInOctets 恒为 0
      final int mgmtTx = mgmtStats?[0] ?? 0;
      final int mgmtRx = mgmtStats?[1] ?? 0;
      if (osSessionTx != null && osSessionRx != null) {
        final int mergedTx = osSessionTx > mgmtTx ? osSessionTx : mgmtTx;
        final int mergedRx = osSessionRx > mgmtRx ? osSessionRx : mgmtRx;
        if (!_loggedStatsSource && (mergedTx > 0 || mergedRx > 0)) {
          _loggedStatsSource = true;
          _emitLog(
            2,
            '[统计诊断] os=($osSessionTx,$osSessionRx) mgmt=($mgmtTx,$mgmtRx) -> ($mergedTx,$mergedRx)',
          );
        }
        _emitTrafficSample(mergedTx, mergedRx);
      } else if (mgmtStats != null) {
        if (!_loggedStatsSource && (mgmtTx > 0 || mgmtRx > 0)) {
          _loggedStatsSource = true;
          _emitLog(
            2,
            '[统计诊断] 未匹配虚拟网卡，使用 mgmt=($mgmtTx,$mgmtRx)',
          );
        }
        _emitTrafficSample(mgmtTx, mgmtRx);
      }
    } catch (e) {
      _emitLog(1, '[DesktopEngine] 管理端口(${profile.managementPort})查询失败: $e');
    } finally {
      socket?.close();
      _polling = false;
    }
  }

  void _emitTrafficSample(int txBytes, int rxBytes) {
    final DateTime now = DateTime.now();
    // 会话内严格单调保护，避免双源误差导致瞬时回退归零
    final int safeTx = txBytes >= _lastTxBytes ? txBytes : _lastTxBytes;
    final int safeRx = rxBytes >= _lastRxBytes ? rxBytes : _lastRxBytes;

    // 针对 n2n6 管理端口量化跳变（0.1K / 0.1M），按真实跳变时间间隔计算并做轻量 EMA 平滑，
    // 避免持续流量在两次跳变之间反复归零形成锯齿。
    if (_lastTxChangeAt == null) {
      _lastTxChangeAt = now;
      _lastTxBytes = safeTx;
    } else if (safeTx > _lastTxBytes) {
      final double dt = now.difference(_lastTxChangeAt!).inMilliseconds / 1000.0;
      if (dt > 0.2) {
        final double rawTx = (safeTx - _lastTxBytes) / dt;
        _smoothTxRate = _smoothTxRate == 0 ? rawTx : (_smoothTxRate * 0.4 + rawTx * 0.6);
      }
      _lastTxBytes = safeTx;
      _lastTxChangeAt = now;
    } else {
      final double idleSec =
          now.difference(_lastTxChangeAt!).inMilliseconds / 1000.0;
      if (idleSec >= 3.0) {
        _smoothTxRate = idleSec >= 6.0 ? 0 : _smoothTxRate * 0.5;
      }
    }

    if (_lastRxChangeAt == null) {
      _lastRxChangeAt = now;
      _lastRxBytes = safeRx;
    } else if (safeRx > _lastRxBytes) {
      final double dt = now.difference(_lastRxChangeAt!).inMilliseconds / 1000.0;
      if (dt > 0.2) {
        final double rawRx = (safeRx - _lastRxBytes) / dt;
        _smoothRxRate = _smoothRxRate == 0 ? rawRx : (_smoothRxRate * 0.4 + rawRx * 0.6);
      }
      _lastRxBytes = safeRx;
      _lastRxChangeAt = now;
    } else {
      final double idleSec =
          now.difference(_lastRxChangeAt!).inMilliseconds / 1000.0;
      if (idleSec >= 3.0) {
        _smoothRxRate = idleSec >= 6.0 ? 0 : _smoothRxRate * 0.5;
      }
    }

    _history.add(
      TrafficPoint(
        txBytesPerSec: _smoothTxRate,
        rxBytesPerSec: _smoothRxRate,
      ),
    );
    if (_history.length > _maxHistoryPoints) {
      _history.removeAt(0);
    }

    if (!_statsController.isClosed) {
      _statsController.add(
        TrafficStats(
          txBytes: safeTx,
          rxBytes: safeRx,
          txBytesPerSec: _smoothTxRate,
          rxBytesPerSec: _smoothRxRate,
          history: List<TrafficPoint>.unmodifiable(_history),
        ),
      );
    }
  }

  @override
  void setForeground(bool isForeground) {
    _isForeground = isForeground;
    if (_state.status == N2nConnectionStatus.connected) {
      _restartPollTimer();
    }
  }

  void _restartPollTimer() {
    _pollTimer?.cancel();
    if (!_isForeground) {
      return;
    }
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      refreshPeers();
    });
  }

  @override
  void dispose() {
    _stopping = true;
    _pollTimer?.cancel();
    _process?.kill();
    _stateController.close();
    _logController.close();
    _statsController.close();
    _peersController.close();
  }
}
