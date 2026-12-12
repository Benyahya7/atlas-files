import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fmtSize formats bytes', () {
    expect(fmtSize(512), '512 B');
    expect(fmtSize(2048), '2.0 KB');
    expect(fmtSize(5 * 1024 * 1024), '5.0 MB');
  });

  test('path helpers', () {
    expect(baseName('/storage/emulated/0/Download/a.zip'), 'a.zip');
    expect(parentPath('/storage/emulated/0/Download/a.zip'),
        '/storage/emulated/0/Download');
    expect(extOf('Photo.JPG'), 'jpg');
    expect(stripExt('archive.tar.gz'), 'archive');
  });

  test('crc32 known value', () {
    // CRC32 of "123456789" is 0xCBF43926
    expect(crc32('123456789'.codeUnits), 0xCBF43926);
  });
}

// ZIP round-trip is exercised in zip_test.dart
