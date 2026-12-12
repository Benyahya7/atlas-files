// Archive extraction/creation beyond plain ZIP (v1.8):
// password ZIPs (AES-256 create, AES + traditional extract),
// TAR, TAR.GZ, GZ, BZ2, XZ — via the archive package.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';

const extractableExts = {'zip', 'tar', 'gz', 'tgz', 'bz2', 'xz'};
const unsupportedArchiveExts = {'rar', '7z'};

String _base(String path) => path.split('/').last;

String _stripExt(String name) {
  final lower = name.toLowerCase();
  for (final ext in ['.tar.gz', '.tar.bz2', '.tar.xz', '.tgz']) {
    if (lower.endsWith(ext)) return name.substring(0, name.length - ext.length);
  }
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/// Runs in an isolate. args: {path, destDir, password?}
/// Returns {ok: bool, count: int, error: String?, passwordNeeded: bool}
Map<String, dynamic> extractArchiveIsolate(Map<String, dynamic> args) {
  final path = args['path'] as String;
  final destDir = args['destDir'] as String;
  final password = args['password'] as String?;
  try {
    final count = extractArchiveSync(path, destDir, password: password);
    return {'ok': true, 'count': count, 'passwordNeeded': false};
  } on ArchivePasswordException {
    return {
      'ok': false,
      'count': 0,
      'passwordNeeded': true,
      'error': password == null
          ? 'This archive is password protected.'
          : 'Wrong password.',
    };
  } catch (e) {
    return {'ok': false, 'count': 0, 'passwordNeeded': false, 'error': '$e'};
  }
}

int _writeArchive(Archive archive, String destDir) {
  Directory(destDir).createSync(recursive: true);
  final destNorm = Directory(destDir).absolute.path;
  var count = 0;
  for (final file in archive.files) {
    final clean = file.name.replaceAll('\\', '/');
    final target = '$destNorm/$clean';
    final normalized = Uri.file(target).normalizePath().toFilePath();
    if (!normalized.startsWith(destNorm)) continue; // traversal guard
    if (file.isDirectory) {
      Directory(normalized).createSync(recursive: true);
    } else {
      final out = File(normalized);
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(file.content as List<int>, flush: true);
      count++;
    }
  }
  return count;
}

int extractArchiveSync(String path, String destDir, {String? password}) {
  final bytes = File(path).readAsBytesSync();
  final name = _base(path).toLowerCase();

  bool magic(List<int> sig, [int offset = 0]) {
    if (bytes.length < offset + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (bytes[offset + i] != sig[i]) return false;
    }
    return true;
  }

  // ZIP (also jar/apk/docx-style containers)
  if (magic([0x50, 0x4B, 0x03, 0x04]) || name.endsWith('.zip')) {
    final archive =
        ZipDecoder().decodeBytes(bytes, password: password, verify: true);
    return _writeArchive(archive, destDir);
  }
  // GZIP (possibly tar inside)
  if (magic([0x1F, 0x8B]) || name.endsWith('.gz') || name.endsWith('.tgz')) {
    final inner = GZipDecoder().decodeBytes(bytes, verify: true);
    if (name.endsWith('.tar.gz') || name.endsWith('.tgz') ||
        _looksLikeTar(inner)) {
      return _writeArchive(TarDecoder().decodeBytes(inner), destDir);
    }
    return _writeSingle(inner, destDir, _stripExt(_base(path)));
  }
  // BZIP2
  if (magic([0x42, 0x5A, 0x68]) || name.endsWith('.bz2')) {
    final inner = BZip2Decoder().decodeBytes(bytes);
    if (name.endsWith('.tar.bz2') || _looksLikeTar(inner)) {
      return _writeArchive(TarDecoder().decodeBytes(inner), destDir);
    }
    return _writeSingle(inner, destDir, _stripExt(_base(path)));
  }
  // XZ
  if (magic([0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00]) || name.endsWith('.xz')) {
    final inner = XZDecoder().decodeBytes(bytes, verify: true);
    if (name.endsWith('.tar.xz') || _looksLikeTar(inner)) {
      return _writeArchive(TarDecoder().decodeBytes(inner), destDir);
    }
    return _writeSingle(inner, destDir, _stripExt(_base(path)));
  }
  // TAR
  if (name.endsWith('.tar') || _looksLikeTar(bytes)) {
    return _writeArchive(TarDecoder().decodeBytes(bytes), destDir);
  }
  throw 'Unsupported archive format.';
}

bool _looksLikeTar(List<int> bytes) {
  if (bytes.length < 262) return false;
  final magic = String.fromCharCodes(bytes.sublist(257, 262));
  return magic == 'ustar';
}

int _writeSingle(List<int> data, String destDir, String fileName) {
  Directory(destDir).createSync(recursive: true);
  File('$destDir/$fileName').writeAsBytesSync(data, flush: true);
  return 1;
}

/// Runs in an isolate. args: {paths, dest, password}
/// Creates an AES-256 password-protected ZIP. Returns file count.
int createPasswordZipIsolate(Map<String, dynamic> args) {
  final paths = List<String>.from(args['paths'] as List);
  final dest = args['dest'] as String;
  final password = args['password'] as String;
  final encoder = ZipFileEncoder(password: password);
  encoder.create(dest);
  var count = 0;
  for (final p in paths) {
    final type = FileSystemEntity.typeSync(p, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      encoder.addDirectorySync(Directory(p));
      count += Directory(p)
          .listSync(recursive: true)
          .whereType<File>()
          .length;
    } else if (type == FileSystemEntityType.file) {
      encoder.addFileSync(File(p));
      count++;
    }
  }
  encoder.closeSync();
  return count;
}
