import 'package:flutter_test/flutter_test.dart';
import 'package:n2n_flutter/core/utils/formatters.dart';

void main() {
  group('formatBytes / formatSpeed 单位自动切换测试', () {
    test('按大小自动切换 B / KB / MB / GB / TB 并去掉尾随零', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(562), '562 B');
      expect(formatBytes(1024), '1 KB');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(1024 * 18.4), '18.4 KB');
      expect(formatBytes(1024 * 512), '512 KB');
      expect(formatBytes(1024 * 1024), '1 MB');
      expect(formatBytes(1024 * 1024 * 3.42), '3.42 MB');
      expect(formatBytes(1024 * 1024 * 1024 * 1.25), '1.25 GB');
      expect(formatSpeed(double.nan), '0 B/s');
      expect(formatSpeed(1024 * 256), '256 KB/s');
    });
  });
}
