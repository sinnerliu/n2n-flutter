import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// 判断当前是否为桌面端平台（Windows / macOS / Linux）
bool get isDesktopPlatform {
  if (kIsWeb) {
    return false;
  }
  return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}

/// 初始化桌面端窗口属性（阶段 4 将继续补充托盘图标资源与右键菜单）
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
      backgroundColor: Color(0xFFF1F3F5),
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  } catch (_) {
    // 桌面插件未就绪时忽略，确保主界面正常启动
  }
}
