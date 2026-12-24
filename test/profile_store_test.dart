import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n2n_flutter/core/models/n2n_profile.dart';
import 'package:n2n_flutter/core/storage/profile_store.dart';

void main() {
  group('ProfileStore 绿色便携模式测试', () {
    test('桌面端读写软件目录下 config/profiles.json', () async {
      final Directory tempDir =
          await Directory.systemTemp.createTemp('n2nbox_portable_test_');
      try {
        final File configFile = File(
          '${tempDir.path}${Platform.pathSeparator}config${Platform.pathSeparator}profiles.json',
        );
        final ProfileStore store = ProfileStore(
          portableFileOverride: configFile,
          forcePortable: true,
        );

        final List<N2nProfile> items = <N2nProfile>[
          N2nProfile.defaultProfile().copyWith(id: 'a1', name: '公司'),
          N2nProfile.defaultProfile().copyWith(id: 'b2', name: '家里', version: 'v2'),
        ];
        await store.save(items, 'b2');

        expect(configFile.existsSync(), isTrue);

        final ProfileStoreData loaded = await store.load();
        expect(loaded.activeId, 'b2');
        expect(loaded.profiles.length, 2);
        expect(loaded.profiles[0].name, '公司');
        expect(loaded.profiles[1].name, '家里');
        expect(loaded.profiles[1].version, 'v2');
      } finally {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
