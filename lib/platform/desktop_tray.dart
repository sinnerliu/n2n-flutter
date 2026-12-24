import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 判断当前是否为桌面端平台（Windows / macOS / Linux）
bool get isDesktopPlatform {
  if (kIsWeb) {
    return false;
  }
  return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}

/// 初始化桌面端窗口属性：
/// - 显式使用原生正常标题栏（确保 Windows 右上角最小化/最大化/关闭按钮清晰可见）
/// - 启用关闭拦截，交给托盘控制器将窗口隐藏到系统托盘
Future<void> initDesktopWindow() async {
  if (!isDesktopPlatform) {
    return;
  }
  try {
    await windowManager.ensureInitialized();
    const WindowOptions options = WindowOptions(
      size: Size(1040, 720),
      minimumSize: Size(820, 560),
      center: true,
      title: 'n2nbox',
      titleBarStyle: TitleBarStyle.normal,
      windowButtonVisibility: true,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setPreventClose(true);
      await windowManager.show();
      await windowManager.focus();
    });
  } catch (_) {
    // 桌面插件未就绪时忽略，确保主界面正常启动
  }
}

/// 桌面端系统托盘与窗口关闭拦截控制器
class DesktopTrayController with WindowListener, TrayListener {
  DesktopTrayController({
    required this.onBeforeExit,
    this.onVisibilityChanged,
  });

  final Future<void> Function() onBeforeExit;
  final void Function(bool isVisible)? onVisibilityChanged;

  bool _initialized = false;
  bool _trayReady = false;
  bool _exiting = false;

  Future<void> init() async {
    if (!isDesktopPlatform || _initialized) {
      return;
    }
    _initialized = true;
    try {
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
    } catch (_) {}

    try {
      trayManager.addListener(this);
      final String iconPath = Platform.isWindows
          ? 'assets/icon/logo.ico'
          : 'assets/icon/logo.png';
      await trayManager.setIcon(iconPath);
      await trayManager.setToolTip('n2nbox');
      await trayManager.setContextMenu(
        Menu(
          items: <MenuItem>[
            MenuItem(key: 'show', label: '显示主窗口'),
            MenuItem.separator(),
            MenuItem(key: 'exit', label: '退出 n2nbox'),
          ],
        ),
      );
      _trayReady = true;
    } catch (_) {
      // 个别 Linux 桌面环境缺少托盘指示器时不阻塞主程序
      _trayReady = false;
    }
  }

  Future<void> showWindow() async {
    if (!isDesktopPlatform) {
      return;
    }
    try {
      await windowManager.show();
      if (await windowManager.isMinimized()) {
        await windowManager.restore();
      }
      await windowManager.focus();
      onVisibilityChanged?.call(true);
    } catch (_) {}
  }

  Future<void> hideToTray() async {
    if (!isDesktopPlatform) {
      return;
    }
    try {
      if (_trayReady) {
        await windowManager.hide();
      } else {
        // 无系统托盘时退化为最小化，防止窗口无法找回且不退出程序
        await windowManager.minimize();
      }
      onVisibilityChanged?.call(false);
    } catch (_) {}
  }

  Future<void> exitApp() async {
    if (_exiting) {
      return;
    }
    _exiting = true;
    try {
      await onBeforeExit();
    } catch (_) {}
    try {
      await trayManager.destroy();
    } catch (_) {}
    try {
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } catch (_) {
      exit(0);
    }
  }

  @override
  void onWindowClose() {
    if (_exiting) {
      return;
    }
    // 点击右上角关闭按钮：隐藏到托盘，不退出程序
    hideToTray();
  }

  @override
  void onWindowMinimize() {
    onVisibilityChanged?.call(false);
  }

  @override
  void onWindowRestore() {
    onVisibilityChanged?.call(true);
  }

  @override
  void onTrayIconMouseDown() {
    showWindow();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key == 'show') {
      showWindow();
    } else if (menuItem.key == 'exit') {
      exitApp();
    }
  }

  void dispose() {
    if (!_initialized) {
      return;
    }
    windowManager.removeListener(this);
    trayManager.removeListener(this);
  }
}
