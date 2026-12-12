import 'dart:io';

import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('combined cleaner scan: duplicates, empty, top folders in one pass',
      () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_clean_test');
    addTearDown(() => tmp.delete(recursive: true));
    Directory('${tmp.path}/Photos').createSync();
    Directory('${tmp.path}/Backup').createSync();
    Directory('${tmp.path}/Empty').createSync();
    final big = List<int>.filled(200 * 1024, 7);
    File('${tmp.path}/Photos/a.jpg').writeAsBytesSync(big);
    File('${tmp.path}/Backup/a-copy.jpg').writeAsBytesSync(big);
    File('${tmp.path}/Photos/small.txt').writeAsStringSync('hi');
    // small duplicates under 50KB are skipped on purpose
    File('${tmp.path}/Photos/tiny1.bin')
        .writeAsBytesSync(List.filled(1000, 3));
    File('${tmp.path}/Backup/tiny2.bin')
        .writeAsBytesSync(List.filled(1000, 3));

    var progressCalls = 0;
    final r = cleanerScan(tmp.path, onProgress: (_, __) => progressCalls++);
    final groups = r['dupGroups'] as List;
    expect(groups.length, 1);
    expect((groups.first as List).length, 2);
    expect(r['emptyFolders'], contains('${tmp.path}/Empty'));
    final top = r['topFolders'] as List;
    expect(top.length, 3);
    expect(r['filesScanned'], 5);
    expect(r['partial'], false);
  });

  test('cleaner scan speed on 3000 files', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_speed_test');
    addTearDown(() => tmp.delete(recursive: true));
    for (var d = 0; d < 30; d++) {
      final dir = Directory('${tmp.path}/dir$d')..createSync();
      for (var f = 0; f < 100; f++) {
        File('${dir.path}/file$f.bin')
            .writeAsBytesSync(List.filled(60 * 1024, f % 251));
      }
    }
    final sw = Stopwatch()..start();
    final r = cleanerScan(tmp.path);
    sw.stop();
    // ignore: avoid_print
    print('cleanerScan 3000 files: ${sw.elapsedMilliseconds}ms, '
        'groups=${(r['dupGroups'] as List).length}');
    expect(r['filesScanned'], 3000);
    expect(sw.elapsedMilliseconds, lessThan(20000));
  });
}
