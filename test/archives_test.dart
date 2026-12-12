import 'dart:io';

import 'package:archive/archive.dart';
import 'package:atlas_files/archives.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('atlas_arch_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('AES password zip: create, extract, wrong/no password refused', () {
    final src = File('${tmp.path}/secret.txt')
      ..writeAsStringSync('top secret contents');
    final zipPath = '${tmp.path}/locked.zip';
    final count = createPasswordZipIsolate({
      'paths': [src.path],
      'dest': zipPath,
      'password': 'hunter2',
    });
    expect(count, 1);

    final noPass = extractArchiveIsolate(
        {'path': zipPath, 'destDir': '${tmp.path}/out1'});
    expect(noPass['ok'], isFalse);
    expect(noPass['passwordNeeded'], isTrue);

    final wrong = extractArchiveIsolate({
      'path': zipPath,
      'destDir': '${tmp.path}/out2',
      'password': 'wrong',
    });
    expect(wrong['ok'], isFalse);
    expect(wrong['passwordNeeded'], isTrue);

    final ok = extractArchiveIsolate({
      'path': zipPath,
      'destDir': '${tmp.path}/out3',
      'password': 'hunter2',
    });
    expect(ok['ok'], isTrue);
    expect(File('${tmp.path}/out3/secret.txt').readAsStringSync(),
        'top secret contents');
  });

  test('tar.gz, bz2, xz extraction', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('hello.txt', 'hello tar'));
    final tarBytes = TarEncoder().encodeBytes(archive);
    File('${tmp.path}/a.tar.gz')
        .writeAsBytesSync(GZipEncoder().encodeBytes(tarBytes));
    var r = extractArchiveIsolate(
        {'path': '${tmp.path}/a.tar.gz', 'destDir': '${tmp.path}/tgz'});
    expect(r['ok'], isTrue, reason: '${r['error']}');
    expect(File('${tmp.path}/tgz/hello.txt').readAsStringSync(), 'hello tar');

    File('${tmp.path}/note.txt.bz2')
        .writeAsBytesSync(BZip2Encoder().encodeBytes('bz2 data'.codeUnits));
    r = extractArchiveIsolate(
        {'path': '${tmp.path}/note.txt.bz2', 'destDir': '${tmp.path}/bz'});
    expect(r['ok'], isTrue, reason: '${r['error']}');
    expect(File('${tmp.path}/bz/note.txt').readAsStringSync(), 'bz2 data');

    File('${tmp.path}/note2.txt.xz')
        .writeAsBytesSync(XZEncoder().encodeBytes('xz data'.codeUnits));
    r = extractArchiveIsolate(
        {'path': '${tmp.path}/note2.txt.xz', 'destDir': '${tmp.path}/xz'});
    expect(r['ok'], isTrue, reason: '${r['error']}');
    expect(File('${tmp.path}/xz/note2.txt').readAsStringSync(), 'xz data');
  });
}
