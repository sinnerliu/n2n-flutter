/// 自动切换到易读的流量单位（B / KB / MB / GB / TB）
/// - < 10：最多 2 位小数（去掉尾随零）
/// - 10 ~ 100：最多 1 位小数（去掉尾随零）
/// - >= 100：整数
String formatBytes(num bytes) {
  if (!bytes.isFinite || bytes <= 0) {
    return '0 B';
  }
  const List<String> units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  double value = bytes.toDouble();
  int unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  if (unitIndex == 0) {
    return '${value.round()} B';
  }

  final int digits = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  String numStr = value.toStringAsFixed(digits);
  if (digits > 0 && numStr.contains('.')) {
    numStr = numStr.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return '$numStr ${units[unitIndex]}';
}

/// 自动切换到易读的速率单位（B/s / KB/s / MB/s / GB/s / TB/s）
String formatSpeed(double bytesPerSec) {
  return '${formatBytes(bytesPerSec)}/s';
}

/// 运行时长格式化（HH:MM:SS）
String formatDuration(Duration duration) {
  final int totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final int hours = totalSeconds ~/ 3600;
  final int minutes = (totalSeconds % 3600) ~/ 60;
  final int seconds = totalSeconds % 60;
  final String h = hours.toString().padLeft(2, '0');
  final String m = minutes.toString().padLeft(2, '0');
  final String s = seconds.toString().padLeft(2, '0');
  return '$h:$m:$s';
}

/// 日志时间前缀格式化（HH:MM:SS）
String formatLogTime(DateTime dt) {
  final String h = dt.hour.toString().padLeft(2, '0');
  final String m = dt.minute.toString().padLeft(2, '0');
  final String s = dt.second.toString().padLeft(2, '0');
  return '$h:$m:$s';
}
