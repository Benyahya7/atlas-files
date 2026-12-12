import 'dart:io';

import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('partial-hash twins with different middle are NOT duplicates',
      () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_verify_test');
    addTearDown(() => tmp.delete(recursive: true));
    final head = List<int>.filled(16384, 1);
    final tail = List<int>.filled(16384, 2);
    File('${tmp.path}/a.bin')
        .writeAsBytesSync([...head, ...List.filled(50000, 3), ...tail]);
    File('${tmp.path}/b.bin')
        .writeAsBytesSync([...head, ...List.filled(50000, 9), ...tail]);
    File('${tmp.path}/c.bin')
        .writeAsBytesSync([...head, ...List.filled(50000, 3), ...tail]);

    final r = cleanerScan(tmp.path);
    final groups = r['dupGroups'] as List;
    expect(groups.length, 1);
    final paths =
        (groups.first as List).map((m) => (m as Map)['path']).toSet();
    expect(paths, {'${tmp.path}/a.bin', '${tmp.path}/c.bin'});
  });

  test('safe-to-clear categories', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_junk_test');
    addTearDown(() => tmp.delete(recursive: true));
    // thumbnails
    Directory('${tmp.path}/DCIM/.thumbnails').createSync(recursive: true);
    File('${tmp.path}/DCIM/.thumbnails/t1.jpg')
        .writeAsBytesSync(List.filled(5000, 1));
    File('${tmp.path}/DCIM/photo.jpg')
        .writeAsBytesSync(List.filled(60000, 2));
    // WhatsApp sent
    Directory('${tmp.path}/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/Sent')
        .createSync(recursive: true);
    File('${tmp.path}/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/Sent/s.jpg')
        .writeAsBytesSync(List.filled(70000, 3));
    // leftover app folder (not installed)
    Directory('${tmp.path}/Android/media/com.old.game/files')
        .createSync(recursive: true);
    File('${tmp.path}/Android/media/com.old.game/files/data.bin')
        .writeAsBytesSync(List.filled(80000, 4));
    // temp + empty + old apk in Download
    Directory('${tmp.path}/Download').createSync();
    File('${tmp.path}/Download/setup.apk')
        .writeAsBytesSync(List.filled(90000, 5));
    File('${tmp.path}/Download/x.part').writeAsBytesSync(List.filled(100, 6));
    File('${tmp.path}/Download/empty.txt').writeAsBytesSync([]);

    final r = cleanerScan(tmp.path,
        installedPackages: {'com.whatsapp', 'com.atlasfiles.atlas_files'});
    final junk = {
      for (final j in r['junk'] as List) (j as Map)['id']: j,
    };
    expect(junk.keys,
        containsAll(['thumbnails', 'whatsapp_sent', 'leftover_apps', 'old_apks', 'temp', 'empty_files']));
    expect(junk['thumbnails']!['size'], 5000);
    expect(junk['whatsapp_sent']!['size'], 70000);
    expect(junk['leftover_apps']!['size'], 80000);
    expect(junk['old_apks']!['size'], 90000);
    // WhatsApp itself is installed, so it is not a leftover
    final leftoverPaths =
        List<String>.from(junk['leftover_apps']!['paths'] as List);
    expect(leftoverPaths, ['${tmp.path}/Android/media/com.old.game']);
  });
}
