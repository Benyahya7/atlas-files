import 'dart:io';

import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('zip create + extract round trip', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_zip_test');
    addTearDown(() => tmp.delete(recursive: true));
    final src = Directory('${tmp.path}/src')..createSync();
    File('${src.path}/hello.txt')
        .writeAsStringSync('Hello Atlas Files! ' * 100);
    Directory('${src.path}/sub').createSync();
    File('${src.path}/sub/notes.md').writeAsStringSync('# Notes\ncafé ☕');
    File('${tmp.path}/single.bin')
        .writeAsBytesSync(List.generate(5000, (i) => i % 251));

    final zipPath = '${tmp.path}/out.zip';
    final count = zipCreateIsolate({
      'paths': [src.path, '${tmp.path}/single.bin'],
      'dest': zipPath,
    });
    expect(count, 3);
    expect(File(zipPath).lengthSync(), greaterThan(0));

    // Validate with the system unzip if available
    final check = await Process.run('unzip', ['-t', zipPath]);
    if (check.exitCode == 0) {
      expect(check.stdout.toString(), contains('No errors'));
    }

    final dest = '${tmp.path}/extracted';
    final extracted = zipExtractIsolate({'zip': zipPath, 'destDir': dest});
    expect(extracted, 3);
    expect(File('$dest/src/hello.txt').readAsStringSync(),
        'Hello Atlas Files! ' * 100);
    expect(File('$dest/src/sub/notes.md').readAsStringSync(),
        '# Notes\ncafé ☕');
    expect(File('$dest/single.bin').lengthSync(), 5000);
  });

  test('extract a zip made by system zip (deflate)', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_zip_test2');
    addTearDown(() => tmp.delete(recursive: true));
    File('${tmp.path}/a.txt').writeAsStringSync('system zip content ' * 50);
    final r = await Process.run(
        'zip', ['-q', '${tmp.path}/sys.zip', 'a.txt'],
        workingDirectory: tmp.path);
    if (r.exitCode != 0) return; // zip not installed; skip
    final dest = '${tmp.path}/out';
    final n = zipExtractIsolate(
        {'zip': '${tmp.path}/sys.zip', 'destDir': dest});
    expect(n, 1);
    expect(File('$dest/a.txt').readAsStringSync(),
        'system zip content ' * 50);
  });
}
