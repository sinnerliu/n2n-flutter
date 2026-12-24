/// 字节数格式化（例如 562 B / 1.2 KB / 3.4 MB）
String formatBytes(num bytes) {
  if (bytes < 0) {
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
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unitIndex]}';
}

/// 速率格式化（例如 0 B/s / 18.4 KB/s）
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
