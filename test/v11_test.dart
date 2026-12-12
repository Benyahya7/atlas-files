import 'dart:io';

import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('batchName keeps extension and pads numbers', () {
    expect(batchName('Photo_{n}', 0, 12, 'IMG_9.jpg'), 'Photo_01.jpg');
    expect(batchName('Photo_{n}', 11, 12, 'IMG_9.jpg'), 'Photo_12.jpg');
    expect(batchName('Doc_{n}.pdf', 0, 3, 'a.txt'), 'Doc_1.pdf');
    expect(batchName('Trip_{n}', 0, 3, 'folder', start: 5), 'Trip_5');
  });

  test('duplicate scan finds identical files only', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_dup_test');
    addTearDown(() => tmp.delete(recursive: true));
    Directory('${tmp.path}/a').createSync();
    Directory('${tmp.path}/b').createSync();
    final content = 'same content here ' * 200;
    File('${tmp.path}/a/photo.jpg').writeAsStringSync(content);
    File('${tmp.path}/b/copy.jpg').writeAsStringSync(content);
    File('${tmp.path}/b/different.jpg')
        .writeAsStringSync('other content ' * 200);
    File('${tmp.path}/unique.txt').writeAsStringSync('unique');

    final groups = duplicateScanIsolate(tmp.path);
    expect(groups.length, 1);
    expect(groups.first.length, 2);
    final paths = groups.first.map((m) => m['path'] as String).toSet();
    expect(paths, {'${tmp.path}/a/photo.jpg', '${tmp.path}/b/copy.jpg'});
  });

  test('empty folders scan', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_empty_test');
    addTearDown(() => tmp.delete(recursive: true));
    Directory('${tmp.path}/full').createSync();
    File('${tmp.path}/full/file.txt').writeAsStringSync('x');
    Directory('${tmp.path}/empty1').createSync();
    Directory('${tmp.path}/nested/inner').createSync(recursive: true);

    final empty = emptyFoldersIsolate(tmp.path);
    expect(empty, contains('${tmp.path}/empty1'));
    expect(empty, contains('${tmp.path}/nested'));
    expect(empty, contains('${tmp.path}/nested/inner'));
    expect(empty, isNot(contains('${tmp.path}/full')));
  });

  test('top folders sorted by size', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_top_test');
    addTearDown(() => tmp.delete(recursive: true));
    Directory('${tmp.path}/small').createSync();
    Directory('${tmp.path}/big').createSync();
    File('${tmp.path}/small/a.bin').writeAsBytesSync(List.filled(100, 1));
    File('${tmp.path}/big/b.bin').writeAsBytesSync(List.filled(5000, 2));

    final top = topFoldersIsolate(tmp.path);
    expect(top.length, 2);
    expect(baseName(top.first['path'] as String), 'big');
    expect(top.first['size'], 5000);
  });
}

void cleanerScanTests() {}
