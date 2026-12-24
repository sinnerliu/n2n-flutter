import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/n2n_profile.dart';
import '../core/models/peer_info.dart';
import '../core/models/traffic_stats.dart';
import '../core/storage/profile_store.dart';
import '../engine/android_vpn_engine.dart';
import '../engine/desktop_process_engine.dart';
import '../engine/mock_n2n_engine.dart';
import '../engine/n2n_engine.dart';
import '../platform/desktop_tray.dart';

/// 引擎 Provider：
/// - Android：启用 AndroidVpnEngine（VpnService + 双内核 .so 桥接）
/// - 桌面端：检测到内置 `bin/edge_v26` 或 `bin/edge_v2` 二进制时启用 DesktopProcessEngine
/// - 其他情况：回退 MockN2nEngine 方便界面联调与预览
final Provider<N2nEngine> n2nEngineProvider = Provider<N2nEngine>((Ref ref) {
  final N2nEngine engine;
  if (!kIsWeb && Platform.isAndroid) {
    engine = AndroidVpnEngine();
  } else if (isDesktopPlatform &&
      (resolveDesktopEdgeBinary('v26') != null ||
          resolveDesktopEdgeBinary('v2') != null)) {
    engine = DesktopProcessEngine();
  } else {
    engine = MockN2nEngine();
  }
  ref.onDispose(engine.dispose);
  return engine;
});

final Provider<ProfileStore> profileStoreProvider =
    Provider<ProfileStore>((Ref ref) => const ProfileStore());

/// 当前选中的底部/侧边 Tab 索引（0:仪表盘 1:设备 2:日志 3:配置）
final StateProvider<int> selectedTabProvider = StateProvider<int>((Ref ref) => 0);

/// 配置列表与激活项状态
class ProfilesState {
  const ProfilesState({
    required this.profiles,
    required this.activeId,
    this.isLoaded = false,
  });

  final List<N2nProfile> profiles;
  final String activeId;
  final bool isLoaded;

  N2nProfile get activeProfile {
    for (final N2nProfile p in profiles) {
      if (p.id == activeId) {
        return p;
      }
    }
    if (profiles.isNotEmpty) {
      return profiles.first;
    }
    return N2nProfile.defaultProfile();
  }

  ProfilesState copyWith({
    List<N2nProfile>? profiles,
    String? activeId,
    bool? isLoaded,
  }) {
    return ProfilesState(
      profiles: profiles ?? this.profiles,
      activeId: activeId ?? this.activeId,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }
}

class ProfilesNotifier extends StateNotifier<ProfilesState> {
  ProfilesNotifier(this._store)
      : super(
          ProfilesState(
            profiles: <N2nProfile>[N2nProfile.defaultProfile()],
            activeId: 'default-profile',
          ),
        ) {
    load();
  }

  final ProfileStore _store;

  Future<void> load() async {
    final ProfileStoreData data = await _store.load();
    state = ProfilesState(
      profiles: data.profiles,
      activeId: data.activeId,
      isLoaded: true,
    );
  }

  Future<void> select(String id) async {
    if (!state.profiles.any((N2nProfile p) => p.id == id)) {
      return;
    }
    state = state.copyWith(activeId: id);
    await _store.save(state.profiles, state.activeId);
  }

  Future<void> upsert(N2nProfile profile) async {
    final List<N2nProfile> next = List<N2nProfile>.from(state.profiles);
    final int idx = next.indexWhere((N2nProfile p) => p.id == profile.id);
    if (idx >= 0) {
      next[idx] = profile;
    } else {
      next.add(profile);
    }
    state = state.copyWith(profiles: next);
    await _store.save(state.profiles, state.activeId);
  }

  Future<void> duplicate(N2nProfile source) async {
    final int ts = DateTime.now().millisecondsSinceEpoch;
    final N2nProfile copy = source.copyWith(
      id: 'profile-$ts',
      name: '${source.name} (副本)',
      mac: generateRandomMac(),
    );
    final List<N2nProfile> next = List<N2nProfile>.from(state.profiles)..add(copy);
    state = state.copyWith(profiles: next);
    await _store.save(state.profiles, state.activeId);
  }

  Future<void> delete(String id) async {
    if (state.profiles.length <= 1) {
      return;
    }
    final List<N2nProfile> next =
        state.profiles.where((N2nProfile p) => p.id != id).toList();
    final String nextActiveId =
        state.activeId == id ? next.first.id : state.activeId;
    state = state.copyWith(profiles: next, activeId: nextActiveId);
    await _store.save(state.profiles, state.activeId);
  }

  Future<int> importProfiles(List<N2nProfile> incoming) async {
    final List<N2nProfile> next = List<N2nProfile>.from(state.profiles);
    final int baseTs = DateTime.now().millisecondsSinceEpoch;
    for (int i = 0; i < incoming.length; i++) {
      final N2nProfile item = incoming[i];
      final bool idExists = next.any((N2nProfile p) => p.id == item.id);
      next.add(
        idExists
            ? item.copyWith(id: 'import-$baseTs-$i')
            : item,
      );
    }
    state = state.copyWith(profiles: next);
    await _store.save(state.profiles, state.activeId);
    return incoming.length;
  }
}

final StateNotifierProvider<ProfilesNotifier, ProfilesState> profilesProvider =
    StateNotifierProvider<ProfilesNotifier, ProfilesState>((Ref ref) {
  return ProfilesNotifier(ref.watch(profileStoreProvider));
});

/// 引擎连接状态
final StreamProvider<N2nEngineState> engineStateProvider =
    StreamProvider<N2nEngineState>((Ref ref) async* {
  final N2nEngine engine = ref.watch(n2nEngineProvider);
  yield engine.currentState;
  yield* engine.stateStream;
});

/// 实时流量统计
final StreamProvider<TrafficStats> trafficStatsProvider =
    StreamProvider<TrafficStats>((Ref ref) async* {
  final N2nEngine engine = ref.watch(n2nEngineProvider);
  yield TrafficStats.zero;
  yield* engine.statsStream;
});

/// 设备列表与中心节点信息
final StreamProvider<ParsedMgmtInfo> mgmtInfoProvider =
    StreamProvider<ParsedMgmtInfo>((Ref ref) async* {
  final N2nEngine engine = ref.watch(n2nEngineProvider);
  yield ParsedMgmtInfo.empty;
  yield* engine.peersStream;
});

/// 日志环形缓冲控制器（上限 2000 条）
class LogsNotifier extends StateNotifier<List<LogEntry>> {
  LogsNotifier(this._engine) : super(const <LogEntry>[]) {
    _sub = _engine.logStream.listen(_append);
  }

  static const int maxEntries = 2000;
  final N2nEngine _engine;
  StreamSubscription<LogEntry>? _sub;

  void _append(LogEntry entry) {
    final List<LogEntry> next = List<LogEntry>.from(state)..add(entry);
    if (next.length > maxEntries) {
      next.removeRange(0, next.length - maxEntries);
    }
    state = next;
  }

  void clear() {
    state = const <LogEntry>[];
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final StateNotifierProvider<LogsNotifier, List<LogEntry>> logsProvider =
    StateNotifierProvider<LogsNotifier, List<LogEntry>>((Ref ref) {
  return LogsNotifier(ref.watch(n2nEngineProvider));
});
