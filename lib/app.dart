import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/models/n2n_profile.dart';
import 'core/theme/app_theme.dart';
import 'engine/n2n_engine.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/devices/devices_page.dart';
import 'features/logs/logs_page.dart';
import 'features/profiles/profiles_page.dart';
import 'platform/desktop_tray.dart';
import 'providers/app_providers.dart';

class N2nBoxApp extends StatelessWidget {
  const N2nBoxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'n2nbox',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const _AdaptiveShell(),
    );
  }
}

class _NavItemData {
  const _NavItemData({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const List<_NavItemData> _kNavItems = <_NavItemData>[
  _NavItemData(
    label: '仪表盘',
    icon: Icons.dashboard_outlined,
    activeIcon: Icons.dashboard_rounded,
  ),
  _NavItemData(
    label: '设备',
    icon: Icons.devices_outlined,
    activeIcon: Icons.devices_rounded,
  ),
  _NavItemData(
    label: '日志',
    icon: Icons.article_outlined,
    activeIcon: Icons.article_rounded,
  ),
  _NavItemData(
    label: '配置',
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_rounded,
  ),
];

class _AdaptiveShell extends ConsumerStatefulWidget {
  const _AdaptiveShell();

  @override
  ConsumerState<_AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends ConsumerState<_AdaptiveShell>
    with WidgetsBindingObserver {
  DesktopTrayController? _trayController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (isDesktopPlatform) {
      _trayController = DesktopTrayController(
        onBeforeExit: () async {
          await ref.read(n2nEngineProvider).stop();
        },
        onVisibilityChanged: (bool visible) {
          ref.read(n2nEngineProvider).setForeground(visible);
        },
      );
      _trayController!.init();
    }
  }

  @override
  void dispose() {
    _trayController?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 桌面端窗口仅失去焦点（inactive）仍保持可见，不应停止网速与设备轮询
    final bool isForeground = isDesktopPlatform
        ? (state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive)
        : state == AppLifecycleState.resumed;
    ref.read(n2nEngineProvider).setForeground(isForeground);
  }

  Future<void> _toggleConnection() async {
    final N2nEngine engine = ref.read(n2nEngineProvider);
    final N2nEngineState engineState = engine.currentState;
    if (engineState.isRunning) {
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
    final int currentIndex = ref.watch(selectedTabProvider);
    final AsyncValue<N2nEngineState> engineStateAsync =
        ref.watch(engineStateProvider);
    final N2nEngineState engineState =
        engineStateAsync.valueOrNull ?? N2nEngineState.initial;
    final ProfilesState profilesState = ref.watch(profilesProvider);

    const List<Widget> pages = <Widget>[
      DashboardPage(),
      DevicesPage(),
      LogsPage(),
      ProfilesPage(),
    ];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth >= 768;

        if (!isWide) {
          return Scaffold(
            body: SafeArea(
              child: IndexedStack(
                index: currentIndex,
                children: pages,
              ),
            ),
            bottomNavigationBar: _MobileBottomBar(
              currentIndex: currentIndex,
              onTap: (int idx) =>
                  ref.read(selectedTabProvider.notifier).state = idx,
            ),
          );
        }

        return Scaffold(
          body: Row(
            children: <Widget>[
              _DesktopSidebar(
                currentIndex: currentIndex,
                engineState: engineState,
                activeProfile: profilesState.activeProfile,
                onSelectTab: (int idx) =>
                    ref.read(selectedTabProvider.notifier).state = idx,
                onToggleConnection: _toggleConnection,
              ),
              const VerticalDivider(width: 1, thickness: 1, color: AppColors.border),
              Expanded(
                child: IndexedStack(
                  index: currentIndex,
                  children: pages,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MobileBottomBar extends StatelessWidget {
  const _MobileBottomBar({
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border, width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: List<Widget>.generate(_kNavItems.length, (int i) {
              final _NavItemData item = _kNavItems[i];
              final bool selected = i == currentIndex;
              final Color color =
                  selected ? AppColors.primaryBlue : AppColors.textSecondary;
              return Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        selected ? item.activeIcon : item.icon,
                        size: 21,
                        color: color,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.currentIndex,
    required this.engineState,
    required this.activeProfile,
    required this.onSelectTab,
    required this.onToggleConnection,
  });

  final int currentIndex;
  final N2nEngineState engineState;
  final N2nProfile activeProfile;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onToggleConnection;

  @override
  Widget build(BuildContext context) {
    final bool isRunning = engineState.isRunning;
    return Container(
      width: 204,
      color: AppColors.card,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: <Widget>[
                Image.asset(
                  'assets/icon/logo.png',
                  width: 26,
                  height: 26,
                ),
                const SizedBox(width: 8),
                const Text(
                  'n2nbox',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          ...List<Widget>.generate(_kNavItems.length, (int i) {
            final _NavItemData item = _kNavItems[i];
            final bool selected = i == currentIndex;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onSelectTab(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primaryBlueSoft
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        selected ? item.activeIcon : item.icon,
                        size: 20,
                        color: selected
                            ? AppColors.primaryBlue
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? AppColors.primaryBlue
                              : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: isRunning
                            ? AppColors.green
                            : AppColors.textSecondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isRunning ? '已连接' : '未连接',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  activeProfile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 36,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isRunning ? AppColors.danger : AppColors.primaryBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: onToggleConnection,
                    child: Text(
                      isRunning ? '停止连接' : '启动连接',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
