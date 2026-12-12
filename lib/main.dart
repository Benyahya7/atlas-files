// Atlas Files — a clean, fast Android file manager.
// No ads, no account, works offline. Nothing leaves the phone.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'archives.dart';
import 'documents.dart';
import 'similar.dart';

// ---------------------------------------------------------------------------
// Theme
// ---------------------------------------------------------------------------
const kBg = Color(0xFF0B1220);
const kSurface = Color(0xFF131C2E);
const kCard = Color(0xFF182238);
const kAccent = Color(0xFF2DD4BF);
const kAmber = Color(0xFFFBBF24);
const kMuted = Color(0xFF94A3B8);
const kDanger = Color(0xFFF87171);

const String kRoot = '/storage/emulated/0';
const String kTrashDir = '$kRoot/.AtlasFilesTrash';

// ---------------------------------------------------------------------------
// Native bridge (MainActivity.kt)
// ---------------------------------------------------------------------------
class Native {
  static const _ch = MethodChannel('atlas_files/native');

  static Future<bool> hasAllFilesAccess() async {
    try {
      return await _ch.invokeMethod<bool>('hasAllFilesAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestAllFilesAccess() async {
    try {
      await _ch.invokeMethod('requestAllFilesAccess');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> storageInfo() async {
    try {
      final r = await _ch.invokeMethod('storageInfo');
      return Map<String, dynamic>.from(r as Map);
    } catch (_) {
      return {'root': kRoot, 'total': 0, 'free': 0};
    }
  }

  static Future<String?> appDir() async {
    try {
      return await _ch.invokeMethod<String>('appDir');
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> installedPackages() async {
    try {
      final r = await _ch.invokeMethod('installedPackages');
      return List<String>.from(r as List);
    } catch (_) {
      return [];
    }
  }

  static Future<Uint8List?> imageThumbnail(String path) async {
    try {
      return await _ch
          .invokeMethod<Uint8List>('imageThumbnail', {'path': path});
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> videoThumbnail(String path) async {
    try {
      return await _ch.invokeMethod<Uint8List>(
          'videoThumbnail', {'path': path});
    } catch (_) {
      return null;
    }
  }

  static Future<int> videoDurationMs(String path) async {
    try {
      return await _ch.invokeMethod<int>('videoInfo', {'path': path}) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> pdfPageCount(String path) async {
    try {
      return await _ch.invokeMethod<int>('pdfInfo', {'path': path}) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<Uint8List?> pdfPage(String path, int page, int width) async {
    try {
      return await _ch.invokeMethod<Uint8List>(
          'pdfPage', {'path': path, 'page': page, 'width': width});
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> listApps() async {
    final raw = await _ch.invokeListMethod<dynamic>('listApps');
    return [
      for (final m in raw ?? [])
        Map<String, dynamic>.from(m as Map)
    ];
  }

  static Future<Uint8List?> appIcon(String package) async {
    try {
      return await _ch
          .invokeMethod<Uint8List>('appIcon', {'package': package});
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasUsageAccess() async {
    try {
      return await _ch.invokeMethod<bool>('hasUsageAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestUsageAccess() async {
    try {
      await _ch.invokeMethod('requestUsageAccess');
    } catch (_) {}
  }

  static Future<bool> appAction(String method, String package) async {
    try {
      return await _ch.invokeMethod<bool>(method, {'package': package}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> hashImages(
      List<String> paths) async {
    final raw =
        await _ch.invokeListMethod<dynamic>('hashImages', {'paths': paths});
    return [
      for (final m in raw ?? []) Map<String, dynamic>.from(m as Map)
    ];
  }

  static Future<bool> openFile(String path) async {
    try {
      return await _ch.invokeMethod<bool>('openFile', {'path': path}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> shareFiles(List<String> paths) async {
    try {
      return await _ch.invokeMethod<bool>('shareFiles', {'paths': paths}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

// ---------------------------------------------------------------------------
// Settings (persisted as JSON in the app's private folder)
// ---------------------------------------------------------------------------
enum SortBy { name, date, size, type }

class Settings {
  bool showHidden = false;
  bool gridView = false;
  SortBy sortBy = SortBy.name;
  bool sortAsc = true;
  List<String> favorites = [];
  List<String> recentFolders = [];
  String? _filePath;

  Future<void> load() async {
    final dir = await Native.appDir();
    if (dir == null) return;
    _filePath = '$dir/settings.json';
    try {
      final f = File(_filePath!);
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        showHidden = j['showHidden'] == true;
        gridView = j['gridView'] == true;
        sortAsc = j['sortAsc'] != false;
        favorites = List<String>.from(j['favorites'] as List? ?? []);
        recentFolders = List<String>.from(j['recentFolders'] as List? ?? []);
        sortBy = SortBy.values.firstWhere(
          (s) => s.name == j['sortBy'],
          orElse: () => SortBy.name,
        );
      }
    } catch (_) {}
  }

  Future<void> save() async {
    if (_filePath == null) return;
    try {
      await File(_filePath!).writeAsString(jsonEncode({
        'showHidden': showHidden,
        'gridView': gridView,
        'sortAsc': sortAsc,
        'sortBy': sortBy.name,
        'favorites': favorites,
        'recentFolders': recentFolders,
      }));
    } catch (_) {}
  }

  bool isFavorite(String path) => favorites.contains(path);

  void toggleFavorite(String path) {
    if (favorites.contains(path)) {
      favorites.remove(path);
    } else {
      favorites.insert(0, path);
    }
    save();
  }

  void addRecent(String path) {
    if (path == kRoot) return;
    recentFolders.remove(path);
    recentFolders.insert(0, path);
    if (recentFolders.length > 8) {
      recentFolders = recentFolders.sublist(0, 8);
    }
    save();
  }
}

final settings = Settings();

// ---------------------------------------------------------------------------
// Clipboard for copy / cut
// ---------------------------------------------------------------------------
class FileClipboard extends ChangeNotifier {
  List<String> paths = [];
  bool isCut = false;
  bool get isEmpty => paths.isEmpty;
  void set(List<String> newPaths, bool cut) {
    paths = newPaths;
    isCut = cut;
    notifyListeners();
  }

  void clear() {
    paths = [];
    isCut = false;
    notifyListeners();
  }
}

final clipboard = FileClipboard();

// ---------------------------------------------------------------------------
// File helpers
// ---------------------------------------------------------------------------
String baseName(String path) {
  final p = path.endsWith('/') && path.length > 1
      ? path.substring(0, path.length - 1)
      : path;
  final i = p.lastIndexOf('/');
  return i < 0 ? p : p.substring(i + 1);
}

String parentPath(String path) {
  final p = path.endsWith('/') && path.length > 1
      ? path.substring(0, path.length - 1)
      : path;
  final i = p.lastIndexOf('/');
  return i <= 0 ? '/' : p.substring(0, i);
}

String extOf(String path) {
  final n = baseName(path);
  final i = n.lastIndexOf('.');
  if (i <= 0 || i == n.length - 1) return '';
  return n.substring(i + 1).toLowerCase();
}

String stripExt(String name) {
  final lower = name.toLowerCase();
  for (final ext in ['.tar.gz', '.tar.bz2', '.tar.xz']) {
    if (lower.endsWith(ext)) return name.substring(0, name.length - ext.length);
  }
  final i = name.lastIndexOf('.');
  return i <= 0 ? name : name.substring(0, i);
}

String fmtSize(num bytes) {
  if (bytes < 0) return '—';
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  double v = bytes / 1024;
  var u = 0;
  while (v >= 1024 && u < units.length - 1) {
    v /= 1024;
    u++;
  }
  return '${v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} ${units[u]}';
}

String fmtDuration(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String fmtDate(int ms) {
  if (ms <= 0) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(d.hour)}:${two(d.minute)}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) {
    return 'Today $time';
  }
  final yest = now.subtract(const Duration(days: 1));
  if (d.year == yest.year && d.month == yest.month && d.day == yest.day) {
    return 'Yesterday $time';
  }
  return '${d.year}-${two(d.month)}-${two(d.day)} $time';
}

const imageExts = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif'};
const videoExts = {'mp4', 'mkv', 'avi', 'mov', 'webm', '3gp', 'm4v'};
const audioExts = {'mp3', 'wav', 'ogg', 'flac', 'm4a', 'aac', 'opus'};
const docExts = {
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md', 'csv',
  'odt', 'rtf', 'epub'
};
const archiveExts = {'zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz'};
const textExts = {
  'txt', 'md', 'json', 'xml', 'csv', 'log', 'ini', 'yaml', 'yml', 'dart',
  'java', 'kt', 'py', 'js', 'ts', 'html', 'css', 'sh', 'gradle', 'properties'
};

bool isImage(String path) => imageExts.contains(extOf(path));
bool isVideo(String path) => videoExts.contains(extOf(path));

IconData iconFor(String path, bool isDir) {
  if (isDir) return Icons.folder_rounded;
  final e = extOf(path);
  if (imageExts.contains(e)) return Icons.image_rounded;
  if (videoExts.contains(e)) return Icons.movie_rounded;
  if (audioExts.contains(e)) return Icons.music_note_rounded;
  if (e == 'pdf') return Icons.picture_as_pdf_rounded;
  if (docExts.contains(e)) return Icons.description_rounded;
  if (archiveExts.contains(e)) return Icons.folder_zip_rounded;
  if (e == 'apk') return Icons.android_rounded;
  return Icons.insert_drive_file_rounded;
}

Color colorFor(String path, bool isDir) {
  if (isDir) return kAmber;
  final e = extOf(path);
  if (imageExts.contains(e)) return const Color(0xFF38BDF8);
  if (videoExts.contains(e)) return const Color(0xFFF472B6);
  if (audioExts.contains(e)) return const Color(0xFFA78BFA);
  if (e == 'pdf') return kDanger;
  if (docExts.contains(e)) return const Color(0xFF60A5FA);
  if (archiveExts.contains(e)) return const Color(0xFFFB923C);
  if (e == 'apk') return const Color(0xFF4ADE80);
  return kMuted;
}

class Entry {
  final String path;
  final bool isDir;
  final int size; // -1 for folders
  final int modified;
  const Entry(this.path, this.isDir, this.size, this.modified);
  String get name => baseName(path);
}

int compareEntries(Entry a, Entry b) {
  if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
  int r;
  switch (settings.sortBy) {
    case SortBy.name:
      r = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      break;
    case SortBy.date:
      r = a.modified.compareTo(b.modified);
      break;
    case SortBy.size:
      r = a.size.compareTo(b.size);
      break;
    case SortBy.type:
      r = extOf(a.path).compareTo(extOf(b.path));
      if (r == 0) r = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      break;
  }
  return settings.sortAsc ? r : -r;
}

void snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );
}

// ---------------------------------------------------------------------------
// ZIP engine (create + extract, store/deflate, UTF-8 names)
// ---------------------------------------------------------------------------
final List<int> _crcTable = () {
  final t = List<int>.filled(256, 0);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    t[n] = c;
  }
  return t;
}();

int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

void _le16(BytesBuilder b, int v) {
  b.addByte(v & 0xFF);
  b.addByte((v >> 8) & 0xFF);
}

void _le32(BytesBuilder b, int v) {
  b.addByte(v & 0xFF);
  b.addByte((v >> 8) & 0xFF);
  b.addByte((v >> 16) & 0xFF);
  b.addByte((v >> 24) & 0xFF);
}

/// Runs in an isolate. args: {paths: List<String>, dest: String}
/// Returns number of files zipped.
int zipCreateIsolate(Map<String, dynamic> args) {
  final paths = List<String>.from(args['paths'] as List);
  final dest = args['dest'] as String;

  // Collect (file, archiveName)
  final items = <(File, String)>[];
  void addDir(Directory dir, String prefix) {
    for (final e in dir.listSync(followLinks: false)) {
      final name = baseName(e.path);
      if (e is Directory) {
        addDir(e, '$prefix$name/');
      } else if (e is File) {
        items.add((e, '$prefix$name'));
      }
    }
  }

  for (final p in paths) {
    final type = FileSystemEntity.typeSync(p, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      addDir(Directory(p), '${baseName(p)}/');
    } else if (type == FileSystemEntityType.file) {
      items.add((File(p), baseName(p)));
    }
  }
  if (items.isEmpty) throw 'Nothing to zip.';

  final out = BytesBuilder();
  final central = BytesBuilder();
  var offset = 0;

  for (final (file, arcName) in items) {
    final data = file.readAsBytesSync();
    final crc = crc32(data);
    List<int> compressed;
    int method;
    try {
      compressed = ZLibEncoder(raw: true, level: 6).convert(data);
      if (compressed.length >= data.length) {
        compressed = data;
        method = 0;
      } else {
        method = 8;
      }
    } catch (_) {
      compressed = data;
      method = 0;
    }
    final nameBytes = utf8.encode(arcName);
    final mod = file.lastModifiedSync();
    final dosTime =
        (mod.hour << 11) | (mod.minute << 5) | (mod.second ~/ 2);
    final dosDate =
        (((mod.year - 1980).clamp(0, 127)) << 9) | (mod.month << 5) | mod.day;

    final local = BytesBuilder();
    _le32(local, 0x04034b50);
    _le16(local, 20); // version needed
    _le16(local, 0x0800); // UTF-8 flag
    _le16(local, method);
    _le16(local, dosTime);
    _le16(local, dosDate);
    _le32(local, crc);
    _le32(local, compressed.length);
    _le32(local, data.length);
    _le16(local, nameBytes.length);
    _le16(local, 0); // extra
    local.add(nameBytes);
    local.add(compressed);
    final localBytes = local.toBytes();
    out.add(localBytes);

    _le32(central, 0x02014b50);
    _le16(central, 20); // version made by
    _le16(central, 20); // version needed
    _le16(central, 0x0800);
    _le16(central, method);
    _le16(central, dosTime);
    _le16(central, dosDate);
    _le32(central, crc);
    _le32(central, compressed.length);
    _le32(central, data.length);
    _le16(central, nameBytes.length);
    _le16(central, 0); // extra
    _le16(central, 0); // comment
    _le16(central, 0); // disk
    _le16(central, 0); // internal attrs
    _le32(central, 0); // external attrs
    _le32(central, offset);
    central.add(nameBytes);

    offset += localBytes.length;
  }

  final centralBytes = central.toBytes();
  out.add(centralBytes);
  _le32(out, 0x06054b50);
  _le16(out, 0);
  _le16(out, 0);
  _le16(out, items.length);
  _le16(out, items.length);
  _le32(out, centralBytes.length);
  _le32(out, offset);
  _le16(out, 0);

  File(dest).writeAsBytesSync(out.toBytes(), flush: true);
  return items.length;
}

/// Runs in an isolate. args: {zip: String, destDir: String}
/// Returns number of files extracted.
int zipExtractIsolate(Map<String, dynamic> args) {
  final zipPath = args['zip'] as String;
  final destDir = args['destDir'] as String;
  final bytes = File(zipPath).readAsBytesSync();
  final bd = ByteData.sublistView(bytes);

  // Find End Of Central Directory
  var eocd = -1;
  final minPos = math.max(0, bytes.length - 22 - 65536);
  for (var i = bytes.length - 22; i >= minPos; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw 'Not a valid ZIP file.';
  final count = bd.getUint16(eocd + 10, Endian.little);
  var pos = bd.getUint32(eocd + 16, Endian.little);
  if (count == 0xFFFF || pos == 0xFFFFFFFF) {
    throw 'ZIP64 archives are not supported yet.';
  }

  Directory(destDir).createSync(recursive: true);
  final destNorm = Directory(destDir).absolute.path;
  var extracted = 0;

  for (var n = 0; n < count; n++) {
    if (bd.getUint32(pos, Endian.little) != 0x02014b50) {
      throw 'Corrupt ZIP file.';
    }
    final method = bd.getUint16(pos + 10, Endian.little);
    final compSize = bd.getUint32(pos + 20, Endian.little);
    final nameLen = bd.getUint16(pos + 28, Endian.little);
    final extraLen = bd.getUint16(pos + 30, Endian.little);
    final commentLen = bd.getUint16(pos + 32, Endian.little);
    final localOff = bd.getUint32(pos + 42, Endian.little);
    final name = utf8.decode(
      bytes.sublist(pos + 46, pos + 46 + nameLen),
      allowMalformed: true,
    );
    pos += 46 + nameLen + extraLen + commentLen;

    if (compSize == 0xFFFFFFFF || localOff == 0xFFFFFFFF) {
      throw 'ZIP64 archives are not supported yet.';
    }
    // Path traversal guard
    final clean = name.replaceAll('\\', '/');
    final target = '$destNorm/$clean';
    final normalized = Uri.file(target).normalizePath().toFilePath();
    if (!normalized.startsWith(destNorm)) continue;
    if (clean.endsWith('/')) {
      Directory(normalized).createSync(recursive: true);
      continue;
    }
    // Local header -> data start
    if (bd.getUint32(localOff, Endian.little) != 0x04034b50) {
      throw 'Corrupt ZIP file.';
    }
    final lNameLen = bd.getUint16(localOff + 26, Endian.little);
    final lExtraLen = bd.getUint16(localOff + 28, Endian.little);
    final dataStart = localOff + 30 + lNameLen + lExtraLen;
    final comp = bytes.sublist(dataStart, dataStart + compSize);
    List<int> data;
    if (method == 0) {
      data = comp;
    } else if (method == 8) {
      data = ZLibDecoder(raw: true).convert(comp);
    } else {
      throw 'Unsupported ZIP compression method $method.';
    }
    final outFile = File(normalized);
    outFile.parent.createSync(recursive: true);
    outFile.writeAsBytesSync(data, flush: true);
    extracted++;
  }
  return extracted;
}

// ---------------------------------------------------------------------------
// Scanning isolates (categories, counts, search, folder size)
// ---------------------------------------------------------------------------
bool _skipDir(String path) {
  final name = baseName(path);
  if (name.startsWith('.')) return true;
  if (path == kTrashDir) return true;
  if (path == '$kRoot/Android/data' || path == '$kRoot/Android/obb') {
    return true;
  }
  return false;
}

void _walkFiles(String root, void Function(File f) onFile) {
  final stack = <String>[root];
  while (stack.isNotEmpty) {
    final dirPath = stack.removeLast();
    List<FileSystemEntity> children;
    try {
      children = Directory(dirPath).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final e in children) {
      if (e is Directory) {
        if (!_skipDir(e.path)) stack.add(e.path);
      } else if (e is File) {
        onFile(e);
      }
    }
  }
}

Set<String>? _categoryExts(String category) {
  switch (category) {
    case 'images':
      return imageExts;
    case 'videos':
      return videoExts;
    case 'audio':
      return audioExts;
    case 'documents':
      return docExts;
    case 'apks':
      return {'apk'};
    case 'archives':
      return archiveExts;
    default:
      return null; // recent / large
  }
}

/// args: {category: String, root: String}
/// Returns List of {path, size, modified}
List<Map<String, dynamic>> scanCategoryIsolate(Map<String, dynamic> args) {
  final category = args['category'] as String;
  final root = args['root'] as String;
  final exts = _categoryExts(category);
  final now = DateTime.now().millisecondsSinceEpoch;
  final recentCutoff = now - 30 * 24 * 3600 * 1000;
  const largeMin = 50 * 1024 * 1024;
  final results = <Map<String, dynamic>>[];

  _walkFiles(root, (f) {
    try {
      final e = extOf(f.path);
      if (exts != null && !exts.contains(e)) return;
      final size = f.lengthSync();
      final mod = f.lastModifiedSync().millisecondsSinceEpoch;
      if (category == 'recent' && mod < recentCutoff) return;
      if (category == 'large' && size < largeMin) return;
      results.add({'path': f.path, 'size': size, 'modified': mod});
    } catch (_) {}
  });

  if (category == 'large') {
    results.sort((a, b) => (b['size'] as int).compareTo(a['size'] as int));
  } else {
    results.sort(
        (a, b) => (b['modified'] as int).compareTo(a['modified'] as int));
  }
  final cap = (category == 'recent' || category == 'large') ? 300 : 1000;
  return results.length > cap ? results.sublist(0, cap) : results;
}

/// One pass over storage for home-screen category counts.
/// Returns {category: [count, totalSize]}
Map<String, List<int>> scanCountsIsolate(String root) {
  final cats = <String, Set<String>?>{
    'images': imageExts,
    'videos': videoExts,
    'audio': audioExts,
    'documents': docExts,
    'apks': {'apk'},
    'archives': archiveExts,
  };
  final out = <String, List<int>>{
    for (final k in [...cats.keys, 'recent', 'large']) k: [0, 0],
  };
  final now = DateTime.now().millisecondsSinceEpoch;
  final recentCutoff = now - 30 * 24 * 3600 * 1000;
  const largeMin = 50 * 1024 * 1024;

  _walkFiles(root, (f) {
    try {
      final e = extOf(f.path);
      var matched = false;
      for (final entry in cats.entries) {
        if (entry.value!.contains(e)) {
          matched = true;
          break;
        }
      }
      final size = f.lengthSync();
      if (matched) {
        for (final entry in cats.entries) {
          if (entry.value!.contains(e)) {
            out[entry.key]![0]++;
            out[entry.key]![1] += size;
          }
        }
      }
      if (size >= largeMin) {
        out['large']![0]++;
        out['large']![1] += size;
      }
      final mod = f.lastModifiedSync().millisecondsSinceEpoch;
      if (mod >= recentCutoff) {
        out['recent']![0]++;
        out['recent']![1] += size;
      }
    } catch (_) {}
  });
  return out;
}

/// args: {query: String, root: String}
List<Map<String, dynamic>> searchIsolate(Map<String, dynamic> args) {
  final query = (args['query'] as String).toLowerCase();
  final root = args['root'] as String;
  final results = <Map<String, dynamic>>[];
  final stack = <String>[root];
  while (stack.isNotEmpty && results.length < 500) {
    final dirPath = stack.removeLast();
    List<FileSystemEntity> children;
    try {
      children = Directory(dirPath).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final e in children) {
      final name = baseName(e.path);
      if (e is Directory) {
        if (!_skipDir(e.path)) stack.add(e.path);
        if (name.toLowerCase().contains(query)) {
          var mod = 0;
          try {
            mod = e.statSync().modified.millisecondsSinceEpoch;
          } catch (_) {}
          results.add(
              {'path': e.path, 'isDir': true, 'size': -1, 'modified': mod});
        }
      } else if (e is File && name.toLowerCase().contains(query)) {
        try {
          results.add({
            'path': e.path,
            'isDir': false,
            'size': e.lengthSync(),
            'modified': e.lastModifiedSync().millisecondsSinceEpoch,
          });
        } catch (_) {}
      }
      if (results.length >= 500) break;
    }
  }
  results.sort((a, b) =>
      baseName(a['path'] as String).toLowerCase().compareTo(
            baseName(b['path'] as String).toLowerCase(),
          ));
  return results;
}

/// Builds the full file index once; searches then filter it in memory.
List<Map<String, dynamic>> buildIndexIsolate(String root) {
  final out = <Map<String, dynamic>>[];
  final stack = <String>[root];
  while (stack.isNotEmpty) {
    final dirPath = stack.removeLast();
    List<FileSystemEntity> children;
    try {
      children = Directory(dirPath).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final e in children) {
      if (e is Directory) {
        if (!_skipDir(e.path)) stack.add(e.path);
        out.add({'path': e.path, 'isDir': true, 'size': -1, 'modified': 0});
      } else if (e is File) {
        try {
          out.add({
            'path': e.path,
            'isDir': false,
            'size': e.lengthSync(),
            'modified': e.lastModifiedSync().millisecondsSinceEpoch,
          });
        } catch (_) {}
      }
    }
  }
  return out;
}

/// Instant in-memory filter over the index, best matches first.
List<Entry> searchIndexFilter(
    List<Entry> index, String query, String root) {
  final q = query.toLowerCase();
  final scored = <(int, Entry)>[];
  for (final e in index) {
    if (!e.path.startsWith(root)) continue;
    final name = e.name.toLowerCase();
    final at = name.indexOf(q);
    if (at < 0) continue;
    final score = at == 0 ? 0 : (name.contains(' $q') || name.contains('_$q') ? 1 : 2);
    scored.add((score, e));
  }
  scored.sort((a, b) {
    final byScore = a.$1.compareTo(b.$1);
    if (byScore != 0) return byScore;
    return a.$2.name.toLowerCase().compareTo(b.$2.name.toLowerCase());
  });
  return [for (final s in scored.take(300)) s.$2];
}

class SearchIndex {
  static List<Entry>? _entries;
  static int _builtAt = 0;
  static bool _refreshing = false;
  static bool _dirty = false;
  static final List<void Function()> _listeners = [];

  static bool get hasIndex => _entries != null;
  static bool get refreshing => _refreshing;
  static List<Entry> get entries => _entries ?? const [];

  static void markDirty() => _dirty = true;

  static void addListener(void Function() fn) => _listeners.add(fn);
  static void removeListener(void Function() fn) => _listeners.remove(fn);

  static void _notify() {
    for (final fn in List.of(_listeners)) {
      fn();
    }
  }

  /// Load cached index from disk instantly, refresh in background if stale.
  static Future<void> ensure() async {
    if (_entries == null) {
      try {
        final dir = await Native.appDir();
        if (dir != null) {
          final file = File('$dir/search_index.json');
          if (await file.exists()) {
            final decoded = jsonDecode(await file.readAsString());
            _builtAt = decoded['builtAt'] as int? ?? 0;
            _entries = [
              for (final m in decoded['entries'] as List)
                Entry(m['path'] as String, m['isDir'] as bool,
                    m['size'] as int, m['modified'] as int)
            ];
            _notify();
          }
        }
      } catch (_) {}
    }
    final age = DateTime.now().millisecondsSinceEpoch - _builtAt;
    if ((_entries == null || _dirty || age > 30 * 60 * 1000) &&
        !_refreshing) {
      _refresh();
    }
  }

  static Future<void> _refresh() async {
    _refreshing = true;
    _notify();
    try {
      final raw = await compute(buildIndexIsolate, kRoot);
      _entries = [
        for (final m in raw)
          Entry(m['path'] as String, m['isDir'] as bool, m['size'] as int,
              m['modified'] as int)
      ];
      _builtAt = DateTime.now().millisecondsSinceEpoch;
      _dirty = false;
      _notify();
      final dir = await Native.appDir();
      if (dir != null) {
        await File('$dir/search_index.json').writeAsString(jsonEncode({
          'builtAt': _builtAt,
          'entries': [
            for (final e in _entries!)
              {
                'path': e.path,
                'isDir': e.isDir,
                'size': e.size,
                'modified': e.modified,
              }
          ],
        }));
      }
    } catch (_) {
    } finally {
      _refreshing = false;
      _notify();
    }
  }
}

/// Returns [totalSize, fileCount, folderCount]
List<int> folderSizeIsolate(String root) {
  var size = 0, files = 0, folders = 0;
  final stack = <String>[root];
  while (stack.isNotEmpty) {
    final dirPath = stack.removeLast();
    List<FileSystemEntity> children;
    try {
      children = Directory(dirPath).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final e in children) {
      if (e is Directory) {
        folders++;
        stack.add(e.path);
      } else if (e is File) {
        files++;
        try {
          size += e.lengthSync();
        } catch (_) {}
      }
    }
  }
  return [size, files, folders];
}

// ---------------------------------------------------------------------------
// App
// ---------------------------------------------------------------------------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await settings.load();
  runApp(const AtlasFilesApp());
}

class AtlasFilesApp extends StatelessWidget {
  const AtlasFilesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Atlas Files',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(
          primary: kAccent,
          surface: kSurface,
          onSurface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBg,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        cardColor: kCard,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------------------------------------------------------------------
// Home
// ---------------------------------------------------------------------------
class Category {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const Category(this.id, this.label, this.icon, this.color);
}

const categories = <Category>[
  Category('images', 'Images', Icons.image_rounded, Color(0xFF38BDF8)),
  Category('videos', 'Videos', Icons.movie_rounded, Color(0xFFF472B6)),
  Category('audio', 'Audio', Icons.music_note_rounded, Color(0xFFA78BFA)),
  Category('documents', 'Documents', Icons.description_rounded,
      Color(0xFF60A5FA)),
  Category('apks', 'APKs', Icons.android_rounded, Color(0xFF4ADE80)),
  Category('archives', 'Archives', Icons.folder_zip_rounded,
      Color(0xFFFB923C)),
  Category('recent', 'Recent', Icons.schedule_rounded, kAccent),
  Category('large', 'Large files', Icons.data_usage_rounded, kDanger),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool? _hasAccess;
  int _total = 0;
  int _free = 0;
  Map<String, List<int>>? _counts;
  bool _scanning = false;
  int _trashCount = 0;
  int _trashSize = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    SearchIndex.ensure();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh({bool light = false}) async {
    final access = await Native.hasAllFilesAccess();
    if (access) {
      await autoCleanTrash();
      final trash = readTrashRecords();
      _trashCount = trash.length;
      _trashSize = trash.fold(0, (s, r) => s + r.size);
    }
    final info = await Native.storageInfo();
    if (!mounted) return;
    setState(() {
      _hasAccess = access;
      _total = (info['total'] as num?)?.toInt() ?? 0;
      _free = (info['free'] as num?)?.toInt() ?? 0;
    });
    if (access && !light && !_scanning) {
      _scanning = true;
      try {
        final counts = await compute(scanCountsIsolate, kRoot);
        if (mounted) setState(() => _counts = counts);
      } catch (_) {
      } finally {
        _scanning = false;
      }
    }
  }

  Future<void> _openFolder(String title, String path) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => BrowserScreen(title: title, initialPath: path),
    ));
    if (mounted) _refresh(light: true);
  }

  Future<void> _openCategory(Category c) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => BrowserScreen(title: c.label, category: c.id),
    ));
    if (mounted) _refresh(light: true);
  }

  Future<void> _openTrash() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const TrashScreen(),
    ));
    if (mounted) _refresh(light: true);
  }

  Future<void> _openCleaner() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const CleanerScreen(),
    ));
    if (mounted) _refresh(light: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_hasAccess == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: kAccent)),
      );
    }
    if (_hasAccess == false) return _permissionScreen();
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.folder_rounded, color: kAmber),
            SizedBox(width: 10),
            Text('Atlas Files',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Search all files',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const SearchScreen(rootPath: kRoot),
            )),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              setState(() => _counts = null);
              _refresh();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: kAccent,
        onRefresh: () async {
          setState(() => _counts = null);
          await _refresh();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _storageCard(),
            const SizedBox(height: 14),
            _cleanerTrashRow(),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const WifiTransferScreen(),
              )),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.wifi_rounded, color: kAccent, size: 30),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Wi-Fi transfer',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                          SizedBox(height: 3),
                          Text('Send files to your laptop, no cable',
                              style:
                                  TextStyle(color: kMuted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: kMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const DualPaneScreen(),
              )),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.vertical_split_rounded,
                        color: kAccent, size: 30),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dual pane',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                          SizedBox(height: 3),
                          Text('Two folders side by side — copy across',
                              style:
                                  TextStyle(color: kMuted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: kMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AppManagerScreen(),
              )),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.apps_rounded, color: kAccent, size: 30),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Apps',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                          SizedBox(height: 3),
                          Text('Installed apps by size — uninstall, back up APK',
                              style:
                                  TextStyle(color: kMuted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: kMuted),
                  ],
                ),
              ),
            ),
            if (settings.favorites.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text('Favorites',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _pathChips(settings.favorites, Icons.star_rounded,
                  removable: true),
            ],
            if (settings.recentFolders.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text('Recent folders',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _pathChips(settings.recentFolders, Icons.history_rounded),
            ],
            const SizedBox(height: 20),
            const Text('Folders',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _folderShortcuts(),
            const SizedBox(height: 20),
            const Text('Categories',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _categoryGrid(),
          ],
        ),
      ),
    );
  }

  Widget _permissionScreen() {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.folder_rounded, size: 84, color: kAmber),
              const SizedBox(height: 24),
              const Text(
                'Atlas Files needs access to your files',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              const Text(
                'A file manager can only work if it can see your files. '
                'Tap below, then turn on "Allow access to manage all files" '
                'for Atlas Files.\n\n'
                'No ads, no account, works offline. Nothing leaves your phone.',
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, height: 1.45),
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: const Color(0xFF04241E),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Allow file access',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                onPressed: () => Native.requestAllFilesAccess(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _storageCard() {
    final used = _total - _free;
    final frac = _total > 0 ? (used / _total).clamp(0.0, 1.0) : 0.0;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _openFolder('Internal storage', kRoot),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.phone_android_rounded, color: kAccent),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Internal storage',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                const Icon(Icons.chevron_right_rounded, color: kMuted),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: frac,
                minHeight: 10,
                backgroundColor: kBg,
                valueColor: AlwaysStoppedAnimation(
                    frac > 0.9 ? kDanger : kAccent),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _total > 0
                  ? '${fmtSize(used)} used of ${fmtSize(_total)}  ·  ${fmtSize(_free)} free'
                  : 'Tap to browse',
              style: const TextStyle(color: kMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cleanerTrashRow() {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _openCleaner,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cleaning_services_rounded,
                      color: kAccent, size: 28),
                  SizedBox(height: 10),
                  Text('Storage cleaner',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  SizedBox(height: 3),
                  Text('Duplicates & empty folders',
                      style: TextStyle(color: kMuted, fontSize: 12.5)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _openTrash,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.delete_outline_rounded,
                      color: kDanger, size: 28),
                  const SizedBox(height: 10),
                  const Text('Trash',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 3),
                  Text(
                    _trashCount == 0
                        ? 'Empty'
                        : '$_trashCount items · ${fmtSize(_trashSize)}',
                    style: const TextStyle(color: kMuted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pathChips(List<String> paths, IconData icon,
      {bool removable = false}) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final path in paths)
          InputChip(
            avatar: Icon(icon, size: 18, color: kAmber),
            label: Text(baseName(path)),
            backgroundColor: kCard,
            side: BorderSide.none,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            onPressed: () => _openFolder(baseName(path), path),
            onDeleted: removable
                ? () => setState(() => settings.toggleFavorite(path))
                : null,
            deleteIconColor: kMuted,
          ),
      ],
    );
  }

  Widget _folderShortcuts() {
    final folders = <(String, String, IconData)>[
      ('Downloads', '$kRoot/Download', Icons.download_rounded),
      ('Pictures', '$kRoot/Pictures', Icons.photo_library_rounded),
      ('Camera', '$kRoot/DCIM', Icons.photo_camera_rounded),
      ('Documents', '$kRoot/Documents', Icons.description_rounded),
      ('Music', '$kRoot/Music', Icons.library_music_rounded),
      ('Movies', '$kRoot/Movies', Icons.movie_rounded),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (label, path, icon) in folders)
          ActionChip(
            avatar: Icon(icon, size: 18, color: kAmber),
            label: Text(label),
            backgroundColor: kCard,
            side: BorderSide.none,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            onPressed: () => _openFolder(label, path),
          ),
      ],
    );
  }

  Widget _categoryGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: categories.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.55,
      ),
      itemBuilder: (context, i) {
        final c = categories[i];
        final info = _counts?[c.id];
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openCategory(c),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(c.icon, color: c.color, size: 30),
                const SizedBox(height: 10),
                Text(c.label,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                  info == null
                      ? 'Counting…'
                      : '${info[0]} files · ${fmtSize(info[1])}',
                  style: const TextStyle(color: kMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Browser (folder view or category view)
// ---------------------------------------------------------------------------
class BrowserScreen extends StatefulWidget {
  final String title;
  final String? initialPath; // folder mode
  final String? category; // category mode
  final bool embedded; // inside dual pane: no back button
  final void Function(String path)? onPathChanged;
  const BrowserScreen({
    super.key,
    required this.title,
    this.initialPath,
    this.category,
    this.embedded = false,
    this.onPathChanged,
  });

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  String? _path;
  List<Entry> _entries = [];
  bool _loading = true;
  String? _error;
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;
  bool get _isCategory => widget.category != null;

  @override
  void initState() {
    super.initState();
    _path = widget.initialPath;
    if (_path != null) settings.addRecent(_path!);
    clipboard.addListener(_onClipboardChanged);
    _load();
  }

  void _onClipboardChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    clipboard.removeListener(_onClipboardChanged);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      List<Entry> entries;
      if (_isCategory) {
        final raw = await compute(scanCategoryIsolate, {
          'category': widget.category!,
          'root': kRoot,
        });
        entries = raw
            .map((m) => Entry(m['path'] as String, false, m['size'] as int,
                m['modified'] as int))
            .toList();
        // Categories keep their natural order (newest / largest first)
        // unless the user picked a different sort in this screen.
        if (settings.sortBy != SortBy.name || !settings.sortAsc) {
          entries.sort(compareEntries);
        }
      } else {
        final dir = Directory(_path!);
        if (!await dir.exists()) {
          entries = [];
          _error = 'This folder does not exist yet.';
        } else {
          entries = [];
          await for (final e in dir.list(followLinks: false)) {
            final name = baseName(e.path);
            if (!settings.showHidden && name.startsWith('.')) continue;
            try {
              final stat = await e.stat();
              final isDir = stat.type == FileSystemEntityType.directory;
              entries.add(Entry(
                e.path,
                isDir,
                isDir ? -1 : stat.size,
                stat.modified.millisecondsSinceEpoch,
              ));
            } catch (_) {}
          }
          entries.sort(compareEntries);
        }
      }
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
        _selected.removeWhere(
            (p) => !entries.any((e) => e.path == p));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read this folder.\n$e';
      });
    }
  }

  String get _title {
    if (_selecting) return '${_selected.length} selected';
    if (_isCategory) return widget.title;
    if (_path == kRoot) return 'Internal storage';
    return baseName(_path!);
  }

  void _goUpOrPop() {
    if (_selecting) {
      setState(_selected.clear);
      return;
    }
    if (!_isCategory && _path != null && _path != kRoot &&
        (widget.embedded || _path != widget.initialPath)) {
      setState(() => _path = parentPath(_path!));
      widget.onPathChanged?.call(_path!);
      _load();
      return;
    }
    if (!widget.embedded) Navigator.of(context).pop();
  }

  void _openEntry(Entry e) {
    if (_selecting) {
      _toggleSelect(e);
      return;
    }
    if (e.isDir) {
      if (_isCategory) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) =>
              BrowserScreen(title: e.name, initialPath: e.path),
        ));
      } else {
        setState(() => _path = e.path);
        settings.addRecent(e.path);
        widget.onPathChanged?.call(e.path);
        _load();
      }
      return;
    }
    _openFile(e);
  }

  Future<void> _openFile(Entry e) async {
    final ext = extOf(e.path);
    if (imageExts.contains(ext)) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ImageViewerScreen(
          path: e.path,
          siblings: [
            for (final x in _entries)
              if (!x.isDir && isImage(x.path)) x.path
          ],
        ),
      ));
    } else if (videoExts.contains(ext)) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(path: e.path),
      ));
    } else if (ext == 'pdf') {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PdfViewerScreen(path: e.path),
      ));
    } else if (documentViewerExts.contains(ext)) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DocumentViewerScreen(path: e.path),
      ));
    } else if (textExts.contains(ext) && e.size >= 0 && e.size < 2 * 1024 * 1024) {
      final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => TextEditorScreen(path: e.path),
      ));
      if (changed == true) _load();
    } else if (extractableExts.contains(ext)) {
      _zipOpenDialog(e);
    } else if (unsupportedArchiveExts.contains(ext)) {
      _unsupportedArchiveDialog(e);
    } else {
      final ok = await Native.openFile(e.path);
      if (!ok && mounted) {
        snack(context, 'No app on this phone can open .${ext.isEmpty ? 'this' : ext} files.');
      }
    }
  }

  void _toggleSelect(Entry e) {
    setState(() {
      if (_selected.contains(e.path)) {
        _selected.remove(e.path);
      } else {
        _selected.add(e.path);
      }
    });
  }

  List<Entry> get _selectedEntries =>
      _entries.where((e) => _selected.contains(e.path)).toList();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.embedded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goUpOrPop();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: Icon(_selecting
                ? Icons.close_rounded
                : widget.embedded
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_back_rounded),
            tooltip: widget.embedded && !_selecting ? 'Up one folder' : null,
            onPressed: _goUpOrPop,
          ),
          title: Text(_title, overflow: TextOverflow.ellipsis),
          actions: _selecting
              ? [
                  if (_selected.length > 1)
                    IconButton(
                      icon: const Icon(
                          Icons.drive_file_rename_outline_rounded),
                      tooltip: 'Batch rename',
                      onPressed: () => _batchRenameDialog(_selectedEntries),
                    ),
                  IconButton(
                    icon: const Icon(Icons.select_all_rounded),
                    tooltip: 'Select all',
                    onPressed: () => setState(() =>
                        _selected.addAll(_entries.map((e) => e.path))),
                  ),
                ]
              : [
                  IconButton(
                    icon: const Icon(Icons.search_rounded),
                    tooltip: 'Search here',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            SearchScreen(rootPath: _path ?? kRoot),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(settings.gridView
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded),
                    tooltip: settings.gridView ? 'List view' : 'Grid view',
                    onPressed: () {
                      setState(() => settings.gridView = !settings.gridView);
                      settings.save();
                    },
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: _onMenu,
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                          value: 'sort', child: Text('Sort by…')),
                      PopupMenuItem(
                        value: 'hidden',
                        child: Text(settings.showHidden
                            ? 'Hide hidden files'
                            : 'Show hidden files'),
                      ),
                      if (!_isCategory)
                        PopupMenuItem(
                          value: 'favorite',
                          child: Text(settings.isFavorite(_path!)
                              ? 'Remove from favorites'
                              : 'Add to favorites'),
                        ),
                      if (!_isCategory)
                        const PopupMenuItem(
                            value: 'newfolder', child: Text('New folder')),
                      if (!_isCategory)
                        const PopupMenuItem(
                            value: 'newfile', child: Text('New text file')),
                      const PopupMenuItem(
                          value: 'refresh', child: Text('Refresh')),
                    ],
                  ),
                ],
        ),
        body: Column(
          children: [
            if (!_isCategory) _breadcrumb(),
            if (_isCategory && !_loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.category == 'large'
                        ? '${_entries.length} files over 50 MB, largest first'
                        : widget.category == 'recent'
                            ? '${_entries.length} files from the last 30 days'
                            : '${_entries.length} files',
                    style: const TextStyle(color: kMuted, fontSize: 13),
                  ),
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
        bottomNavigationBar: _bottomBar(),
        floatingActionButton:
            (!_isCategory && !_selecting && clipboard.isEmpty)
                ? FloatingActionButton(
                    backgroundColor: kAccent,
                    foregroundColor: const Color(0xFF04241E),
                    onPressed: _createMenu,
                    child: const Icon(Icons.add_rounded),
                  )
                : null,
      ),
    );
  }

  void _onMenu(String v) {
    switch (v) {
      case 'sort':
        _sortSheet();
        break;
      case 'hidden':
        setState(() => settings.showHidden = !settings.showHidden);
        settings.save();
        _load();
        break;
      case 'favorite':
        setState(() => settings.toggleFavorite(_path!));
        snack(
            context,
            settings.isFavorite(_path!)
                ? 'Added to favorites.'
                : 'Removed from favorites.');
        break;
      case 'newfolder':
        _createFolderDialog();
        break;
      case 'newfile':
        _createFileDialog();
        break;
      case 'refresh':
        _load();
        break;
    }
  }

  Widget _breadcrumb() {
    final path = _path!;
    final rel = path.startsWith(kRoot) ? path.substring(kRoot.length) : path;
    final parts = rel.split('/').where((s) => s.isNotEmpty).toList();
    final crumbs = <(String, String)>[('Internal storage', kRoot)];
    var acc = kRoot;
    for (final p in parts) {
      acc = '$acc/$p';
      crumbs.add((p, acc));
    }
    return Container(
      height: 44,
      alignment: Alignment.centerLeft,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: crumbs.length,
        separatorBuilder: (_, __) =>
            const Icon(Icons.chevron_right_rounded, size: 18, color: kMuted),
        itemBuilder: (_, i) {
          final (label, target) = crumbs[i];
          final isLast = i == crumbs.length - 1;
          return Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: isLast
                  ? null
                  : () {
                      setState(() => _path = target);
                      _load();
                    },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Text(
                  label,
                  style: TextStyle(
                    color: isLast ? Colors.white : kAccent,
                    fontWeight: isLast ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: kAccent));
    }
    if (_error != null && _entries.isEmpty) {
      return _emptyState(Icons.folder_off_rounded, _error!);
    }
    if (_entries.isEmpty) {
      return _emptyState(
        Icons.folder_open_rounded,
        _isCategory ? 'Nothing here yet.' : 'This folder is empty.',
      );
    }
    return RefreshIndicator(
      color: kAccent,
      onRefresh: _load,
      child: settings.gridView ? _grid() : _list(),
    );
  }

  Widget _emptyState(IconData icon, String msg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: kMuted),
            const SizedBox(height: 16),
            Text(msg,
                textAlign: TextAlign.center,
                style: const TextStyle(color: kMuted, height: 1.4)),
          ],
        ),
      ),
    );
  }

  Widget _thumb(Entry e, double size) {
    if (!e.isDir && videoExts.contains(extOf(e.path))) {
      return FutureBuilder<Uint8List?>(
        future: VideoThumbs.get(e.path, e.modified),
        builder: (_, snap) {
          if (snap.data == null) return _iconBox(e, size);
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(snap.data!,
                    width: size, height: size, fit: BoxFit.cover),
              ),
              Positioned.fill(
                child: Icon(Icons.play_circle_fill_rounded,
                    color: Colors.white.withValues(alpha: 0.9),
                    size: size * 0.45),
              ),
              Positioned(
                right: 2,
                bottom: 2,
                child: FutureBuilder<int>(
                  future: VideoThumbs.duration(e.path),
                  builder: (_, d) {
                    if (d.data == null || d.data == 0) {
                      return const SizedBox.shrink();
                    }
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(fmtDuration(d.data!),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 9)),
                    );
                  },
                ),
              ),
            ],
          );
        },
      );
    }
    if (!e.isDir && isImage(e.path)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(e.path),
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: 240,
          errorBuilder: (_, __, ___) => _iconBox(e, size),
        ),
      );
    }
    return _iconBox(e, size);
  }

  Widget _iconBox(Entry e, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(iconFor(e.path, e.isDir),
          color: colorFor(e.path, e.isDir), size: size * 0.58),
    );
  }

  Widget _list() {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: _entries.length,
      itemBuilder: (_, i) {
        final e = _entries[i];
        final selected = _selected.contains(e.path);
        return ListTile(
          selected: selected,
          selectedTileColor: kAccent.withValues(alpha: 0.14),
          leading: Stack(
            children: [
              _thumb(e, 56),
              if (selected)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    decoration: const BoxDecoration(
                        color: kAccent, shape: BoxShape.circle),
                    padding: const EdgeInsets.all(2),
                    child: const Icon(Icons.check_rounded,
                        size: 14, color: Color(0xFF04241E)),
                  ),
                ),
            ],
          ),
          title: Text(e.name,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            e.isDir
                ? 'Folder · ${fmtDate(e.modified)}'
                : '${fmtSize(e.size)} · ${fmtDate(e.modified)}',
            style: const TextStyle(color: kMuted, fontSize: 12.5),
          ),
          trailing: _selecting
              ? null
              : IconButton(
                  icon: const Icon(Icons.more_vert_rounded, color: kMuted),
                  onPressed: () => _entryMenu(e),
                ),
          onTap: () => _openEntry(e),
          onLongPress: () => _toggleSelect(e),
        );
      },
    );
  }

  Widget _grid() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
      itemCount: _entries.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemBuilder: (_, i) {
        final e = _entries[i];
        final selected = _selected.contains(e.path);
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openEntry(e),
          onLongPress: () => _toggleSelect(e),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: selected
                  ? kAccent.withValues(alpha: 0.16)
                  : kSurface,
              borderRadius: BorderRadius.circular(14),
              border: selected
                  ? Border.all(color: kAccent, width: 1.5)
                  : null,
            ),
            child: Column(
              children: [
                Expanded(child: Center(child: _thumb(e, 84))),
                const SizedBox(height: 8),
                Text(e.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5)),
                Text(e.isDir ? 'Folder' : fmtSize(e.size),
                    style:
                        const TextStyle(color: kMuted, fontSize: 11.5)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget? _bottomBar() {
    if (_selecting) {
      final sel = _selectedEntries;
      return SafeArea(
        child: Container(
          color: kSurface,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _barBtn(Icons.copy_rounded, 'Copy',
                  () => _copyCut(sel, false)),
              _barBtn(Icons.content_cut_rounded, 'Cut',
                  () => _copyCut(sel, true)),
              _barBtn(Icons.share_rounded, 'Share',
                  () => _sharePaths(sel)),
              _barBtn(Icons.folder_zip_rounded, 'ZIP',
                  () => _zipDialog(sel)),
              _barBtn(Icons.delete_rounded, 'Delete',
                  () => _deleteConfirm(sel), danger: true),
            ],
          ),
        ),
      );
    }
    if (!clipboard.isEmpty && !_isCategory) {
      return SafeArea(
        child: Container(
          color: kSurface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${clipboard.paths.length} item${clipboard.paths.length == 1 ? '' : 's'} ready to ${clipboard.isCut ? 'move' : 'paste'}',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
              TextButton(
                onPressed: clipboard.clear,
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: const Color(0xFF04241E),
                ),
                icon: const Icon(Icons.content_paste_rounded, size: 18),
                label: Text(clipboard.isCut ? 'Move here' : 'Paste here'),
                onPressed: _pasteHere,
              ),
            ],
          ),
        ),
      );
    }
    return null;
  }

  Widget _barBtn(IconData icon, String label, VoidCallback onTap,
      {bool danger = false}) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: danger ? kDanger : Colors.white, size: 23),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(
                    fontSize: 11.5,
                    color: danger ? kDanger : Colors.white)),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- operations
  void _entryMenu(Entry e) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: _thumb(e, 50),
              title: Text(e.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  e.isDir ? 'Folder' : fmtSize(e.size),
                  style: const TextStyle(color: kMuted)),
            ),
            const Divider(height: 1),
            _sheetItem(sheetCtx, Icons.open_in_new_rounded, 'Open',
                () => _openEntry(e)),
            if (!e.isDir)
              _sheetItem(sheetCtx, Icons.share_rounded, 'Share',
                  () => _sharePaths([e])),
            if (e.isDir)
              _sheetItem(
                  sheetCtx,
                  settings.isFavorite(e.path)
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  settings.isFavorite(e.path)
                      ? 'Remove from favorites'
                      : 'Add to favorites', () {
                settings.toggleFavorite(e.path);
                snack(
                    context,
                    settings.isFavorite(e.path)
                        ? 'Added to favorites.'
                        : 'Removed from favorites.');
              }),
            _sheetItem(sheetCtx, Icons.copy_rounded, 'Copy',
                () => _copyCut([e], false)),
            _sheetItem(sheetCtx, Icons.content_cut_rounded, 'Cut',
                () => _copyCut([e], true)),
            _sheetItem(sheetCtx, Icons.drive_file_rename_outline_rounded,
                'Rename', () => _renameDialog(e)),
            _sheetItem(sheetCtx, Icons.folder_zip_rounded, 'Compress to ZIP',
                () => _zipDialog([e])),
            if (!e.isDir && extOf(e.path) == 'zip')
              _sheetItem(sheetCtx, Icons.unarchive_rounded, 'Extract here',
                  () => _extractZip(e, namedFolder: false)),
            _sheetItem(sheetCtx, Icons.info_outline_rounded, 'Details',
                () => _detailsSheet(e)),
            _sheetItem(sheetCtx, Icons.delete_rounded, 'Delete',
                () => _deleteConfirm([e]),
                danger: true),
          ],
        ),
      ),
    );
  }

  Widget _sheetItem(
      BuildContext sheetCtx, IconData icon, String label, VoidCallback fn,
      {bool danger = false}) {
    return ListTile(
      leading: Icon(icon, color: danger ? kDanger : Colors.white),
      title: Text(label,
          style: TextStyle(color: danger ? kDanger : Colors.white)),
      onTap: () {
        Navigator.of(sheetCtx).pop();
        fn();
      },
    );
  }

  void _createMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _sheetItem(sheetCtx, Icons.create_new_folder_rounded,
                'New folder', _createFolderDialog),
            _sheetItem(sheetCtx, Icons.note_add_rounded, 'New text file',
                _createFileDialog),
          ],
        ),
      ),
    );
  }

  Future<String?> _textDialog({
    required String title,
    required String label,
    String initial = '',
    String action = 'OK',
    bool obscure = false,
  }) async {
    final controller = TextEditingController(text: initial);
    controller.selection =
        TextSelection(baseOffset: 0, extentOffset: initial.length);
    final result = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: obscure,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (v) => Navigator.of(dCtx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: const Color(0xFF04241E)),
            onPressed: () =>
                Navigator.of(dCtx).pop(controller.text.trim()),
            child: Text(action),
          ),
        ],
      ),
    );
    return (result == null || result.isEmpty) ? null : result;
  }

  bool _validName(String name) =>
      !name.contains('/') && name != '.' && name != '..';

  Future<void> _createFolderDialog() async {
    final name = await _textDialog(
        title: 'New folder', label: 'Folder name', action: 'Create');
    if (name == null || !mounted) return;
    if (!_validName(name)) {
      snack(context, 'That name is not allowed.');
      return;
    }
    try {
      await Directory('$_path/$name').create();
      if (!mounted) return;
      snack(context, 'Folder "$name" created.');
      _load();
    } catch (e) {
      if (mounted) snack(context, 'Could not create folder: $e');
    }
  }

  Future<void> _createFileDialog() async {
    final name = await _textDialog(
        title: 'New text file',
        label: 'File name',
        initial: 'note.txt',
        action: 'Create');
    if (name == null || !mounted) return;
    if (!_validName(name)) {
      snack(context, 'That name is not allowed.');
      return;
    }
    final f = File('$_path/$name');
    if (await f.exists()) {
      if (mounted) snack(context, '"$name" already exists.');
      return;
    }
    try {
      await f.create();
      _load();
      if (mounted) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => TextEditorScreen(path: f.path),
        ));
      }
    } catch (e) {
      if (mounted) snack(context, 'Could not create file: $e');
    }
  }

  Future<void> _renameDialog(Entry e) async {
    final name = await _textDialog(
        title: 'Rename',
        label: 'New name',
        initial: e.name,
        action: 'Rename');
    if (name == null || name == e.name || !mounted) return;
    if (!_validName(name)) {
      snack(context, 'That name is not allowed.');
      return;
    }
    final dest = '${parentPath(e.path)}/$name';
    if (await FileSystemEntity.type(dest) !=
        FileSystemEntityType.notFound) {
      if (mounted) snack(context, '"$name" already exists here.');
      return;
    }
    try {
      if (e.isDir) {
        await Directory(e.path).rename(dest);
      } else {
        await File(e.path).rename(dest);
      }
      if (!mounted) return;
      snack(context, 'Renamed to "$name".');
      _load();
    } catch (err) {
      if (mounted) snack(context, 'Rename failed: $err');
    }
  }

  Future<void> _deleteConfirm(List<Entry> items) async {
    final totalSize =
        items.where((e) => !e.isDir).fold<int>(0, (s, e) => s + e.size);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text(
            'Move ${items.length} item${items.length == 1 ? '' : 's'} to trash?'),
        content: Text(
          items.length == 1
              ? '"${items.first.name}" goes to Trash. You can restore it '
                  'for 30 days.'
                  '${items.first.isDir ? ' Everything inside it goes too.' : ''}'
              : 'These ${items.length} items (${fmtSize(totalSize)} of files) '
                  'go to Trash. You can restore them for 30 days.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kDanger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('Move to trash'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final records = <TrashRecord>[];
    await _withProgress('Moving to trash…', () async {
      for (final e in items) {
        try {
          records.add(await moveToTrash(e));
        } catch (_) {}
      }
    });
    if (!mounted) return;
    setState(_selected.clear);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Moved ${records.length} item${records.length == 1 ? '' : 's'} to trash.'),
        behavior: SnackBarBehavior.floating,
        action: records.isEmpty
            ? null
            : SnackBarAction(
                label: 'Undo',
                textColor: kAccent,
                onPressed: () async {
                  for (final r in records) {
                    try {
                      await restoreFromTrash(r);
                    } catch (_) {}
                  }
                  if (mounted) _load();
                },
              ),
      ),
    );
    _load();
  }

  void _copyCut(List<Entry> items, bool cut) {
    clipboard.set(items.map((e) => e.path).toList(), cut);
    setState(_selected.clear);
    snack(
      context,
      cut
          ? '${items.length} item${items.length == 1 ? '' : 's'} ready to move. Go to the destination folder and tap "Move here".'
          : '${items.length} item${items.length == 1 ? '' : 's'} copied. Go to the destination folder and tap "Paste here".',
    );
  }

  String _uniqueDest(String dir, String name) {
    var dest = '$dir/$name';
    if (FileSystemEntity.typeSync(dest) == FileSystemEntityType.notFound) {
      return dest;
    }
    final base = stripExt(name);
    final ext = extOf(name);
    var i = 1;
    while (true) {
      final candidate =
          ext.isEmpty ? '$base ($i)' : '$base ($i).$ext';
      dest = '$dir/$candidate';
      if (FileSystemEntity.typeSync(dest) ==
          FileSystemEntityType.notFound) {
        return dest;
      }
      i++;
    }
  }

  Future<void> _copyRecursive(String src, String dest) async {
    final type = await FileSystemEntity.type(src, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await Directory(dest).create(recursive: true);
      await for (final e in Directory(src).list(followLinks: false)) {
        await _copyRecursive(e.path, '$dest/${baseName(e.path)}');
      }
    } else if (type == FileSystemEntityType.file) {
      await File(src).copy(dest);
    }
  }

  Future<void> _pasteHere() async {
    final destDir = _path!;
    final items = List<String>.from(clipboard.paths);
    final cut = clipboard.isCut;
    var done = 0;
    final errors = <String>[];
    await _withProgress(cut ? 'Moving…' : 'Copying…', () async {
      for (final src in items) {
        try {
          if (cut && parentPath(src) == destDir) {
            done++;
            continue;
          }
          if (destDir == src || destDir.startsWith('$src/')) {
            errors.add('${baseName(src)}: cannot paste a folder into itself');
            continue;
          }
          final dest = _uniqueDest(destDir, baseName(src));
          if (cut) {
            try {
              final type =
                  await FileSystemEntity.type(src, followLinks: false);
              if (type == FileSystemEntityType.directory) {
                await Directory(src).rename(dest);
              } else {
                await File(src).rename(dest);
              }
            } catch (_) {
              await _copyRecursive(src, dest);
              final type =
                  await FileSystemEntity.type(src, followLinks: false);
              if (type == FileSystemEntityType.directory) {
                await Directory(src).delete(recursive: true);
              } else {
                await File(src).delete();
              }
            }
          } else {
            await _copyRecursive(src, dest);
          }
          done++;
        } catch (e) {
          errors.add('${baseName(src)}: $e');
        }
      }
    });
    SearchIndex.markDirty();
    if (!mounted) return;
    if (cut && errors.isEmpty) clipboard.clear();
    setState(() {});
    snack(
      context,
      errors.isEmpty
          ? '${cut ? 'Moved' : 'Pasted'} $done item${done == 1 ? '' : 's'}.'
          : 'Done $done, failed ${errors.length}: ${errors.first}',
    );
    _load();
  }

  Future<void> _sharePaths(List<Entry> items) async {
    final files = items.where((e) => !e.isDir).map((e) => e.path).toList();
    if (files.isEmpty) {
      snack(context, 'Folders cannot be shared directly. ZIP the folder first, then share the ZIP.');
      return;
    }
    final ok = await Native.shareFiles(files);
    if (!ok && mounted) snack(context, 'Sharing failed.');
    if (mounted) setState(_selected.clear);
  }

  Future<void> _zipDialog(List<Entry> items) async {
    final defaultName = items.length == 1
        ? '${stripExt(items.first.name)}.zip'
        : 'Archive.zip';
    final name = await _textDialog(
        title: 'Compress to ZIP',
        label: 'ZIP file name',
        initial: defaultName,
        action: 'Compress');
    if (name == null || !mounted) return;
    final password = await _optionalPasswordDialog();
    if (password == null || !mounted) return; // cancelled
    final zipName = name.toLowerCase().endsWith('.zip') ? name : '$name.zip';
    final destDir = _isCategory ? '$kRoot/Download' : _path!;
    final dest = _uniqueDest(destDir, zipName);
    try {
      final count = await _withProgress(
        'Compressing…',
        () => password.isEmpty
            ? compute(zipCreateIsolate, {
                'paths': items.map((e) => e.path).toList(),
                'dest': dest,
              })
            : compute(createPasswordZipIsolate, {
                'paths': items.map((e) => e.path).toList(),
                'dest': dest,
                'password': password,
              }),
      );
      if (!mounted) return;
      setState(_selected.clear);
      snack(context,
          'Created ${baseName(dest)} with $count file${count == 1 ? '' : 's'}${password.isEmpty ? '' : ' (AES-256 password)'}${_isCategory ? ' in Downloads' : ''}.');
      _load();
    } catch (e) {
      if (mounted) snack(context, 'Compress failed: $e');
    }
  }

  void _zipOpenDialog(Entry e) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: _thumb(e, 50),
              title: Text(e.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(fmtSize(e.size),
                  style: const TextStyle(color: kMuted)),
            ),
            const Divider(height: 1),
            _sheetItem(sheetCtx, Icons.unarchive_rounded,
                'Extract to folder "${stripExt(e.name)}"',
                () => _extractZip(e, namedFolder: true)),
            _sheetItem(sheetCtx, Icons.folder_open_rounded, 'Extract here',
                () => _extractZip(e, namedFolder: false)),
            _sheetItem(sheetCtx, Icons.open_in_new_rounded,
                'Open with another app', () async {
              final ok = await Native.openFile(e.path);
              if (!ok && mounted) {
                snack(context, 'No other app can open ZIP files.');
              }
            }),
            _sheetItem(sheetCtx, Icons.share_rounded, 'Share',
                () => _sharePaths([e])),
          ],
        ),
      ),
    );
  }

  /// Returns '' for no password, the password, or null if cancelled.
  Future<String?> _optionalPasswordDialog() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: kSurface,
          title: const Text('Password (optional)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Leave empty for a normal ZIP, or set a password '
                'for AES-256 encryption.',
                style: TextStyle(color: kMuted, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
                onChanged: (_) => setDlg(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(''),
              child: const Text('No password'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: const Color(0xFF04241E)),
              onPressed: controller.text.isEmpty
                  ? null
                  : () => Navigator.of(dCtx).pop(controller.text),
              child: const Text('Use password'),
            ),
          ],
        ),
      ),
    );
  }

  void _unsupportedArchiveDialog(Entry e) {
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text('${extOf(e.path).toUpperCase()} files'),
        content: const Text(
          'Atlas Files cannot open RAR or 7z yet — those formats need a '
          'native engine. ZIP (with password), TAR, GZ, BZ2 and XZ work '
          'inside the app.',
          style: TextStyle(color: kMuted, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: const Color(0xFF04241E)),
            onPressed: () async {
              Navigator.of(dCtx).pop();
              final ok = await Native.openFile(e.path);
              if (!ok && mounted) {
                snack(context, 'No other app can open this file either.');
              }
            },
            child: const Text('Open with another app'),
          ),
        ],
      ),
    );
  }

  Future<void> _extractZip(Entry e, {required bool namedFolder}) async {
    final parent = parentPath(e.path);
    final destDir = namedFolder ? '$parent/${stripExt(e.name)}' : parent;
    String? password;
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        final result = await _withProgress(
          'Extracting…',
          () => compute(extractArchiveIsolate, {
            'path': e.path,
            'destDir': destDir,
            'password': password,
          }),
        );
        if (!mounted) return;
        if (result['ok'] == true) {
          final count = result['count'] as int;
          snack(context,
              'Extracted $count file${count == 1 ? '' : 's'}${namedFolder ? ' to "${stripExt(e.name)}"' : ''}.');
          _load();
          return;
        }
        if (result['passwordNeeded'] == true) {
          final entered = await _textDialog(
            title: password == null
                ? 'Password required'
                : 'Wrong password — try again',
            label: 'Archive password',
            action: 'Extract',
            obscure: true,
          );
          if (entered == null || !mounted) return;
          password = entered;
          continue;
        }
        snack(context, 'Extract failed: ${result['error']}');
        return;
      } catch (err) {
        if (mounted) snack(context, 'Extract failed: $err');
        return;
      }
    }
    if (mounted) snack(context, 'Too many wrong password attempts.');
  }

  Future<void> _detailsSheet(Entry e) async {
    var sizeText = e.isDir ? 'Counting…' : fmtSize(e.size);
    String? extra;
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          if (e.isDir && extra == null) {
            compute(folderSizeIsolate, e.path).then((r) {
              sizeText = fmtSize(r[0]);
              extra = '${r[1]} files, ${r[2]} folders inside';
              if (ctx.mounted) setSheet(() {});
            });
          }
          Widget row(String k, String v) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                        width: 92,
                        child: Text(k,
                            style: const TextStyle(color: kMuted))),
                    Expanded(child: SelectableText(v)),
                  ],
                ),
              );
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _thumb(e, 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(e.name,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  row('Type',
                      e.isDir ? 'Folder' : '.${extOf(e.path)} file'),
                  row('Size', sizeText),
                  if (extra != null) row('Contains', extra!),
                  row('Modified', fmtDate(e.modified)),
                  row('Path', e.path),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _sortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Widget option(SortBy s, String label, IconData icon) {
            final active = settings.sortBy == s;
            return ListTile(
              leading: Icon(icon, color: active ? kAccent : Colors.white),
              title: Text(label,
                  style: TextStyle(
                      color: active ? kAccent : Colors.white,
                      fontWeight:
                          active ? FontWeight.w700 : FontWeight.normal)),
              trailing: active
                  ? const Icon(Icons.check_rounded, color: kAccent)
                  : null,
              onTap: () {
                setState(() => settings.sortBy = s);
                settings.save();
                Navigator.of(sheetCtx).pop();
                _load();
              },
            );
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Sort by',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                ),
                option(SortBy.name, 'Name', Icons.sort_by_alpha_rounded),
                option(SortBy.date, 'Date modified', Icons.schedule_rounded),
                option(SortBy.size, 'Size', Icons.data_usage_rounded),
                option(SortBy.type, 'Type', Icons.category_rounded),
                SwitchListTile(
                  title: const Text('Ascending order'),
                  value: settings.sortAsc,
                  activeThumbColor: kAccent,
                  onChanged: (v) {
                    setSheet(() => settings.sortAsc = v);
                    setState(() {});
                    settings.save();
                    _load();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _batchRenameDialog(List<Entry> items) async {
    final patternController = TextEditingController(text: 'File_{n}');
    final startController = TextEditingController(text: '1');
    final sorted = List<Entry>.from(items)
      ..sort((a, b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final pattern = patternController.text.trim();
          final start = int.tryParse(startController.text.trim()) ?? 1;
          String preview(int i) => pattern.isEmpty
              ? '—'
              : batchName(pattern, i, sorted.length, sorted[i].name,
                  start: start);
          return AlertDialog(
            backgroundColor: kSurface,
            title: Text('Rename ${sorted.length} items'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: patternController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Name pattern',
                    helperText: '{n} = number. Extension is kept.',
                  ),
                  onChanged: (_) => setDlg(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: startController,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Start number'),
                  onChanged: (_) => setDlg(() {}),
                ),
                const SizedBox(height: 16),
                const Text('Preview',
                    style: TextStyle(
                        color: kMuted, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (var i = 0; i < sorted.length && i < 3; i++)
                  Text('${sorted[i].name}  →  ${preview(i)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13)),
                if (sorted.length > 3)
                  Text('…and ${sorted.length - 3} more',
                      style: const TextStyle(color: kMuted, fontSize: 13)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: kAccent,
                    foregroundColor: const Color(0xFF04241E)),
                onPressed: pattern.isEmpty
                    ? null
                    : () => Navigator.of(dCtx).pop(true),
                child: const Text('Rename all'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    final pattern = patternController.text.trim();
    final start = int.tryParse(startController.text.trim()) ?? 1;
    if (!_validName(pattern.replaceAll('{n}', '1'))) {
      snack(context, 'That pattern is not allowed.');
      return;
    }
    // Plan all renames first; abort on conflict with files not in the batch.
    final batchPaths = sorted.map((e) => e.path).toSet();
    final plan = <(Entry, String)>[];
    for (var i = 0; i < sorted.length; i++) {
      final e = sorted[i];
      final newName =
          batchName(pattern, i, sorted.length, e.name, start: start);
      final dest = '${parentPath(e.path)}/$newName';
      if (dest != e.path &&
          !batchPaths.contains(dest) &&
          await FileSystemEntity.type(dest) !=
              FileSystemEntityType.notFound) {
        if (mounted) {
          snack(context, 'Stopped: "$newName" already exists here.');
        }
        return;
      }
      plan.add((e, dest));
    }
    var done = 0;
    try {
      // Two phases via temp names so swaps cannot collide.
      final temps = <(String, String, bool)>[];
      for (var i = 0; i < plan.length; i++) {
        final (e, dest) = plan[i];
        if (dest == e.path) continue;
        final tmp = '${parentPath(e.path)}/.atlas_rename_${DateTime.now().millisecondsSinceEpoch}_$i';
        if (e.isDir) {
          await Directory(e.path).rename(tmp);
        } else {
          await File(e.path).rename(tmp);
        }
        temps.add((tmp, dest, e.isDir));
      }
      for (final (tmp, dest, isDir) in temps) {
        if (isDir) {
          await Directory(tmp).rename(dest);
        } else {
          await File(tmp).rename(dest);
        }
        done++;
      }
    } catch (err) {
      if (mounted) snack(context, 'Batch rename failed partway: $err');
      _load();
      return;
    }
    if (!mounted) return;
    setState(_selected.clear);
    snack(context, 'Renamed $done item${done == 1 ? '' : 's'}.');
    _load();
  }

  Future<T> _withProgress<T>(String label, Future<T> Function() fn) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: kSurface,
        content: Row(
          children: [
            const CircularProgressIndicator(color: kAccent),
            const SizedBox(width: 20),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    );
    try {
      return await fn();
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }
}

// ---------------------------------------------------------------------------
// Search
// ---------------------------------------------------------------------------
class SearchScreen extends StatefulWidget {
  final String rootPath;
  const SearchScreen({super.key, required this.rootPath});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Entry> _results = [];
  bool _searched = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    SearchIndex.addListener(_onIndexChanged);
    SearchIndex.ensure();
  }

  void _onIndexChanged() {
    if (!mounted) return;
    if (_query.length >= 2) {
      setState(() {
        _results =
            searchIndexFilter(SearchIndex.entries, _query, widget.rootPath);
        _searched = SearchIndex.hasIndex;
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    SearchIndex.removeListener(_onIndexChanged);
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _query = q.trim();
    if (_query.length < 2) {
      setState(() {
        _results = [];
        _searched = false;
      });
      return;
    }
    // Instant: filter the in-memory index, no storage walk.
    _debounce = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      setState(() {
        _results =
            searchIndexFilter(SearchIndex.entries, _query, widget.rootPath);
        _searched = SearchIndex.hasIndex;
      });
    });
  }

  bool get _searching => !SearchIndex.hasIndex && SearchIndex.refreshing;

  void _open(Entry e) {
    if (e.isDir) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => BrowserScreen(title: e.name, initialPath: e.path),
      ));
    } else if (isImage(e.path)) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ImageViewerScreen(
          path: e.path,
          siblings: [
            for (final x in _results)
              if (isImage(x.path)) x.path
          ],
        ),
      ));
    } else if (videoExts.contains(extOf(e.path))) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(path: e.path),
      ));
    } else if (extOf(e.path) == 'pdf') {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PdfViewerScreen(path: e.path),
      ));
    } else if (documentViewerExts.contains(extOf(e.path))) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DocumentViewerScreen(path: e.path),
      ));
    } else if (textExts.contains(extOf(e.path)) && e.size < 2 * 1024 * 1024) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TextEditorScreen(path: e.path),
      ));
    } else if (extractableExts.contains(extOf(e.path))) {
      _extractFromSearch(e);
    } else if (unsupportedArchiveExts.contains(extOf(e.path))) {
      showDialog<void>(
        context: context,
        builder: (dCtx) => AlertDialog(
          backgroundColor: kSurface,
          title: const Text('Cannot open this archive yet'),
          content: const Text(
            'RAR and 7z need a native engine Atlas Files does not '
            'include yet. ZIP, TAR, GZ, BZ2 and XZ extract in the app.',
            style: TextStyle(color: kMuted, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dCtx).pop();
                Native.openFile(e.path);
              },
              child: const Text('Open with another app'),
            ),
          ],
        ),
      );
    } else {
      Native.openFile(e.path).then((ok) {
        if (!ok && mounted) {
          snack(context, 'No app on this phone can open this file.');
        }
      });
    }
  }

  Future<void> _extractFromSearch(Entry e) async {
    final destDir = '${parentPath(e.path)}/${stripExt(e.name)}';
    String? password;
    for (var attempt = 0; attempt < 4; attempt++) {
      final r = await compute(extractArchiveIsolate, {
        'path': e.path,
        'destDir': destDir,
        'password': password,
      });
      if (!mounted) return;
      if (r['ok'] == true) {
        SearchIndex.markDirty();
        snack(context,
            'Extracted ${r['count']} files to "${stripExt(e.name)}".');
        return;
      }
      if (r['passwordNeeded'] == true) {
        final controller = TextEditingController();
        final entered = await showDialog<String>(
          context: context,
          builder: (dCtx) => AlertDialog(
            backgroundColor: kSurface,
            title: const Text('Password needed'),
            content: TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Archive password',
                errorText: attempt > 0 ? 'Wrong password — try again' : null,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dCtx).pop(controller.text),
                child: const Text('Extract'),
              ),
            ],
          ),
        );
        if (entered == null || entered.isEmpty) return;
        password = entered;
        continue;
      }
      snack(context, 'Could not extract: ${r['error']}');
      return;
    }
    if (mounted) snack(context, 'Wrong password.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: widget.rootPath == kRoot
                ? 'Search all files…'
                : 'Search in ${baseName(widget.rootPath)}…',
            hintStyle: const TextStyle(color: kMuted),
            border: InputBorder.none,
          ),
          onChanged: _onChanged,
          onSubmitted: _onChanged,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Rebuild search index',
            onPressed: () {
              SearchIndex.markDirty();
              SearchIndex.ensure();
            },
          ),
          if (_controller.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_rounded),
              onPressed: () {
                _controller.clear();
                _onChanged('');
              },
            ),
        ],
      ),
      body: _searching
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: kAccent),
                  SizedBox(height: 16),
                  Text('Indexing your files (first time only)…',
                      style: TextStyle(color: kMuted)),
                ],
              ),
            )
          : !_searched
              ? const Center(
                  child: Text('Type at least 2 letters to search.',
                      style: TextStyle(color: kMuted)),
                )
              : _results.isEmpty
                  ? const Center(
                      child: Text('No matches found.',
                          style: TextStyle(color: kMuted)),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (_, i) {
                        final e = _results[i];
                        return ListTile(
                          leading: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: kCard,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(iconFor(e.path, e.isDir),
                                color: colorFor(e.path, e.isDir), size: 26),
                          ),
                          title: Text(e.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${parentPath(e.path).replaceFirst(kRoot, 'Internal storage')}'
                            '${e.isDir ? '' : ' · ${fmtSize(e.size)}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: kMuted, fontSize: 12.5),
                          ),
                          onTap: () => _open(e),
                          trailing: IconButton(
                            icon: const Icon(Icons.folder_open_rounded,
                                color: kMuted),
                            tooltip: 'Open containing folder',
                            onPressed: () =>
                                Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => BrowserScreen(
                                title: baseName(parentPath(e.path)),
                                initialPath: parentPath(e.path),
                              ),
                            )),
                          ),
                        );
                      },
                    ),
    );
  }
}

// ---------------------------------------------------------------------------
// Image viewer
// ---------------------------------------------------------------------------
class ImageViewerScreen extends StatefulWidget {
  final String path;
  final List<String> siblings;
  const ImageViewerScreen({super.key, required this.path, this.siblings = const []});

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final List<String> _images;
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _images = widget.siblings.isEmpty ? [widget.path] : widget.siblings;
    _index = _images.indexOf(widget.path);
    if (_index < 0) _index = 0;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _images[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          _images.length > 1
              ? '${baseName(current)}  ·  ${_index + 1}/${_images.length}'
              : baseName(current),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            onPressed: () => Native.shareFiles([current]),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: 'Open with another app',
            onPressed: () => Native.openFile(current),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: _images.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 6,
          child: Center(
            child: Image.file(
              File(_images[i]),
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_rounded,
                  color: kMuted,
                  size: 64),
            ),
          ),
        ),
      ),
    );
  }
}

class TextEditorScreen extends StatefulWidget {
  final String path;
  const TextEditorScreen({super.key, required this.path});

  @override
  State<TextEditorScreen> createState() => _TextEditorScreenState();
}

class _TextEditorScreenState extends State<TextEditorScreen> {
  final _controller = TextEditingController();
  bool _loading = true;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final text = await File(widget.path).readAsString();
      if (!mounted) return;
      setState(() {
        _controller.text = text;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read this file as text.\n$e';
      });
    }
  }

  Future<void> _save() async {
    try {
      await File(widget.path).writeAsString(_controller.text, flush: true);
      if (!mounted) return;
      setState(() => _dirty = false);
      snack(context, 'Saved.');
    } catch (e) {
      if (mounted) snack(context, 'Save failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty) return;
        final save = await showDialog<bool>(
          context: context,
          builder: (dCtx) => AlertDialog(
            backgroundColor: kSurface,
            title: const Text('Unsaved changes'),
            content: const Text('Save your changes before leaving?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: const Text('Discard'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: kAccent,
                    foregroundColor: const Color(0xFF04241E)),
                onPressed: () => Navigator.of(dCtx).pop(true),
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (save == true) await _save();
        if (mounted) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${baseName(widget.path)}${_dirty ? ' •' : ''}',
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.share_rounded),
              onPressed: () => Native.shareFiles([widget.path]),
            ),
            IconButton(
              icon: Icon(Icons.save_rounded,
                  color: _dirty ? kAccent : kMuted),
              tooltip: 'Save',
              onPressed: _dirty ? _save : null,
            ),
          ],
        ),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: kAccent))
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: kMuted)),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      controller: _controller,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 14, height: 1.45),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Empty file. Start typing…',
                        hintStyle: TextStyle(color: kMuted),
                      ),
                      onChanged: (_) {
                        if (!_dirty) setState(() => _dirty = true);
                      },
                    ),
                  ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Trash (v1.1): delete moves here first, restore within 30 days
// ---------------------------------------------------------------------------
class TrashRecord {
  final String trashPath;
  final String originalPath;
  final String name;
  final bool isDir;
  final int size;
  final int deletedAt;
  const TrashRecord({
    required this.trashPath,
    required this.originalPath,
    required this.name,
    required this.isDir,
    required this.size,
    required this.deletedAt,
  });
  String get metaPath => '$trashPath.atlasmeta.json';
  int get daysLeft {
    final age = DateTime.now().millisecondsSinceEpoch - deletedAt;
    return 30 - (age ~/ (24 * 3600 * 1000));
  }
}

Future<TrashRecord> moveToTrash(Entry e) async {
  SearchIndex.markDirty();
  await Directory(kTrashDir).create(recursive: true);
  var size = e.size;
  if (e.isDir) {
    final r = await compute(folderSizeIsolate, e.path);
    size = r[0];
  }
  final stamp = DateTime.now().millisecondsSinceEpoch;
  var dest = '$kTrashDir/${stamp}_${e.name}';
  var i = 1;
  while (await FileSystemEntity.type(dest) !=
      FileSystemEntityType.notFound) {
    dest = '$kTrashDir/${stamp}_${i}_${e.name}';
    i++;
  }
  try {
    if (e.isDir) {
      await Directory(e.path).rename(dest);
    } else {
      await File(e.path).rename(dest);
    }
  } catch (_) {
    // Cross-device or other failure: copy then delete.
    if (e.isDir) {
      await _copyRecursiveTop(e.path, dest);
      await Directory(e.path).delete(recursive: true);
    } else {
      await File(e.path).copy(dest);
      await File(e.path).delete();
    }
  }
  final record = TrashRecord(
    trashPath: dest,
    originalPath: e.path,
    name: e.name,
    isDir: e.isDir,
    size: size,
    deletedAt: stamp,
  );
  await File(record.metaPath).writeAsString(jsonEncode({
    'originalPath': record.originalPath,
    'name': record.name,
    'isDir': record.isDir,
    'size': record.size,
    'deletedAt': record.deletedAt,
  }));
  return record;
}

Future<void> _copyRecursiveTop(String src, String dest) async {
  final type = await FileSystemEntity.type(src, followLinks: false);
  if (type == FileSystemEntityType.directory) {
    await Directory(dest).create(recursive: true);
    await for (final e in Directory(src).list(followLinks: false)) {
      await _copyRecursiveTop(e.path, '$dest/${baseName(e.path)}');
    }
  } else if (type == FileSystemEntityType.file) {
    await File(src).copy(dest);
  }
}

List<TrashRecord> readTrashRecords() {
  final dir = Directory(kTrashDir);
  if (!dir.existsSync()) return [];
  final records = <TrashRecord>[];
  try {
    for (final e in dir.listSync(followLinks: false)) {
      if (!e.path.endsWith('.atlasmeta.json')) continue;
      try {
        final j = jsonDecode(File(e.path).readAsStringSync())
            as Map<String, dynamic>;
        final trashPath =
            e.path.substring(0, e.path.length - '.atlasmeta.json'.length);
        if (FileSystemEntity.typeSync(trashPath) ==
            FileSystemEntityType.notFound) {
          continue;
        }
        records.add(TrashRecord(
          trashPath: trashPath,
          originalPath: j['originalPath'] as String,
          name: j['name'] as String,
          isDir: j['isDir'] == true,
          size: (j['size'] as num?)?.toInt() ?? 0,
          deletedAt: (j['deletedAt'] as num?)?.toInt() ?? 0,
        ));
      } catch (_) {}
    }
  } catch (_) {}
  records.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
  return records;
}

Future<String> restoreFromTrash(TrashRecord r) async {
  final parent = parentPath(r.originalPath);
  await Directory(parent).create(recursive: true);
  var dest = r.originalPath;
  if (await FileSystemEntity.type(dest) != FileSystemEntityType.notFound) {
    final base = stripExt(r.name);
    final ext = extOf(r.name);
    var i = 1;
    while (true) {
      final candidate =
          ext.isEmpty || r.isDir ? '${r.name} ($i)' : '$base ($i).$ext';
      dest = '$parent/$candidate';
      if (await FileSystemEntity.type(dest) ==
          FileSystemEntityType.notFound) {
        break;
      }
      i++;
    }
  }
  try {
    if (r.isDir) {
      await Directory(r.trashPath).rename(dest);
    } else {
      await File(r.trashPath).rename(dest);
    }
  } catch (_) {
    await _copyRecursiveTop(r.trashPath, dest);
    if (r.isDir) {
      await Directory(r.trashPath).delete(recursive: true);
    } else {
      await File(r.trashPath).delete();
    }
  }
  try {
    await File(r.metaPath).delete();
  } catch (_) {}
  return dest;
}

Future<void> deleteFromTrashForever(TrashRecord r) async {
  try {
    if (r.isDir) {
      await Directory(r.trashPath).delete(recursive: true);
    } else {
      await File(r.trashPath).delete();
    }
  } catch (_) {}
  try {
    await File(r.metaPath).delete();
  } catch (_) {}
}

/// Permanently removes trash older than 30 days. Returns count removed.
Future<int> autoCleanTrash() async {
  final cutoff =
      DateTime.now().millisecondsSinceEpoch - 30 * 24 * 3600 * 1000;
  var removed = 0;
  for (final r in readTrashRecords()) {
    if (r.deletedAt < cutoff) {
      await deleteFromTrashForever(r);
      removed++;
    }
  }
  return removed;
}

// ---------------------------------------------------------------------------
// Cleaner isolates (v1.1): duplicates, empty folders, biggest folders
// ---------------------------------------------------------------------------
int _fnv1a(List<int> data, int seed) {
  var h = seed;
  for (final b in data) {
    h ^= b;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// Returns groups of duplicate files. Each group is a list of
/// {path, size, modified}, newest first. Groups sorted by wasted space.
List<List<Map<String, dynamic>>> duplicateScanIsolate(String root) {
  final bySize = <int, List<File>>{};
  _walkFiles(root, (f) {
    try {
      final size = f.lengthSync();
      if (size == 0) return;
      bySize.putIfAbsent(size, () => []).add(f);
    } catch (_) {}
  });

  final groups = <List<Map<String, dynamic>>>[];
  for (final entry in bySize.entries) {
    if (entry.value.length < 2) continue;
    final byHash = <String, List<File>>{};
    for (final f in entry.value) {
      try {
        // Hash head + tail + size: fast, and exact enough in practice
        // combined with identical size.
        final raf = f.openSync();
        final len = entry.key;
        final headLen = math.min(len, 65536);
        final head = raf.readSync(headLen);
        List<int> tail = const [];
        if (len > 65536) {
          raf.setPositionSync(len - 65536);
          tail = raf.readSync(65536);
        }
        raf.closeSync();
        final h1 = _fnv1a(head, 0x811c9dc5);
        final h2 = _fnv1a(tail, 0x811c9dc5 ^ len);
        byHash.putIfAbsent('$h1-$h2', () => []).add(f);
      } catch (_) {}
    }
    for (final same in byHash.values) {
      if (same.length < 2) continue;
      final items = same.map((f) {
        var mod = 0;
        try {
          mod = f.lastModifiedSync().millisecondsSinceEpoch;
        } catch (_) {}
        return {'path': f.path, 'size': entry.key, 'modified': mod};
      }).toList()
        ..sort((a, b) =>
            (b['modified'] as int).compareTo(a['modified'] as int));
      groups.add(items);
    }
  }
  groups.sort((a, b) {
    final wastedA = (a.first['size'] as int) * (a.length - 1);
    final wastedB = (b.first['size'] as int) * (b.length - 1);
    return wastedB.compareTo(wastedA);
  });
  return groups.length > 200 ? groups.sublist(0, 200) : groups;
}

/// Folders that contain no files anywhere inside them.
List<String> emptyFoldersIsolate(String root) {
  final allDirs = <String>[];
  final dirsWithFiles = <String>{};
  final stack = <String>[root];
  while (stack.isNotEmpty) {
    final dirPath = stack.removeLast();
    List<FileSystemEntity> children;
    try {
      children = Directory(dirPath).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final e in children) {
      if (e is Directory) {
        if (_skipDir(e.path)) continue;
        allDirs.add(e.path);
        stack.add(e.path);
      } else if (e is File) {
        var p = parentPath(e.path);
        while (p.length >= root.length && !dirsWithFiles.contains(p)) {
          dirsWithFiles.add(p);
          if (p == root) break;
          p = parentPath(p);
        }
      }
    }
  }
  final empty =
      allDirs.where((d) => !dirsWithFiles.contains(d)).toList()
        ..sort((a, b) => a.length.compareTo(b.length));
  return empty.length > 500 ? empty.sublist(0, 500) : empty;
}

/// Top-level folders by total size: [{path, size, files}]
List<Map<String, dynamic>> topFoldersIsolate(String root) {
  final results = <Map<String, dynamic>>[];
  List<FileSystemEntity> children;
  try {
    children = Directory(root).listSync(followLinks: false);
  } catch (_) {
    return results;
  }
  for (final e in children) {
    if (e is! Directory) continue;
    if (baseName(e.path).startsWith('.')) continue;
    var size = 0, files = 0;
    _walkFiles(e.path, (f) {
      files++;
      try {
        size += f.lengthSync();
      } catch (_) {}
    });
    results.add({'path': e.path, 'size': size, 'files': files});
  }
  results.sort((a, b) => (b['size'] as int).compareTo(a['size'] as int));
  return results;
}

// ---------------------------------------------------------------------------
// Batch rename (v1.1)
// ---------------------------------------------------------------------------
/// Builds the new name for item [index] (0-based) of [total].
/// Pattern may contain {n} for the number; the original extension is kept
/// unless the pattern already contains a dot.
String batchName(String pattern, int index, int total, String origName,
    {int start = 1}) {
  final num = start + index;
  final width = (start + total - 1).toString().length;
  final numStr = num.toString().padLeft(width, '0');
  var name = pattern.replaceAll('{n}', numStr);
  if (!name.contains('.')) {
    final ext = extOf(origName);
    if (ext.isNotEmpty) name = '$name.$ext';
  }
  return name;
}

// ---------------------------------------------------------------------------
// Trash screen (v1.1)
// ---------------------------------------------------------------------------
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});
  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<TrashRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() => _records = readTrashRecords());
  }

  int get _totalSize => _records.fold(0, (s, r) => s + r.size);

  Future<void> _restore(TrashRecord r) async {
    try {
      final dest = await restoreFromTrash(r);
      if (!mounted) return;
      snack(context, 'Restored "${r.name}" to ${parentPath(dest)}');
      _load();
    } catch (e) {
      if (mounted) snack(context, 'Restore failed: $e');
    }
  }

  Future<void> _deleteForever(TrashRecord r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Delete forever?'),
        content: Text('"${r.name}" will be permanently deleted. '
            'This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kDanger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await deleteFromTrashForever(r);
    if (mounted) _load();
  }

  Future<void> _emptyTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Empty trash?'),
        content: Text(
            'All ${_records.length} items (${fmtSize(_totalSize)}) will be '
            'permanently deleted. This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kDanger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('Empty trash'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final r in List.of(_records)) {
      await deleteFromTrashForever(r);
    }
    if (mounted) {
      snack(context, 'Trash emptied.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trash'),
        actions: [
          if (_records.isNotEmpty)
            TextButton(
              onPressed: _emptyTrash,
              child: const Text('Empty trash',
                  style: TextStyle(color: kDanger)),
            ),
        ],
      ),
      body: _records.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        size: 64, color: kMuted),
                    SizedBox(height: 16),
                    Text(
                      'Trash is empty.\nDeleted files stay here for 30 days, '
                      'then they are removed automatically.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kMuted, height: 1.45),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_records.length} items · ${fmtSize(_totalSize)} · '
                      'auto-deleted after 30 days',
                      style: const TextStyle(color: kMuted, fontSize: 13),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _records.length,
                    itemBuilder: (_, i) {
                      final r = _records[i];
                      return ListTile(
                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(iconFor(r.name, r.isDir),
                              color: colorFor(r.name, r.isDir), size: 26),
                        ),
                        title: Text(r.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${fmtSize(r.size)} · from ${parentPath(r.originalPath).replaceFirst(kRoot, 'Internal storage')}'
                          '\n${r.daysLeft} days left',
                          style: const TextStyle(
                              color: kMuted, fontSize: 12.5),
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.restore_rounded,
                                  color: kAccent),
                              tooltip: 'Restore',
                              onPressed: () => _restore(r),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_forever_rounded,
                                  color: kDanger),
                              tooltip: 'Delete forever',
                              onPressed: () => _deleteForever(r),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Storage cleaner (v1.1)
// ---------------------------------------------------------------------------
class CleanerScreen extends StatefulWidget {
  const CleanerScreen({super.key});
  @override
  State<CleanerScreen> createState() => _CleanerScreenState();
}

class _CleanerScreenState extends State<CleanerScreen>
    with WidgetsBindingObserver {
  bool _scanning = true;
  List<List<Map<String, dynamic>>> _dupGroups = [];
  List<String> _emptyFolders = [];
  List<Map<String, dynamic>> _topFolders = [];
  List<Map<String, dynamic>> _junk = [];
  List<Map<String, dynamic>> _largest = [];
  final Set<String> _dupSelected = {};
  String _progressText = 'Scanning your storage…';
  double? _progressValue;
  bool _partial = false;
  bool _pausedByBattery = false;
  int? _cachedAt;
  Isolate? _scanIsolate;
  ReceivePort? _scanPort;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCacheOrScan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanIsolate?.kill(priority: Isolate.immediate);
    _scanPort?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Battery guard: kill the scan isolate when backgrounded.
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        _scanning) {
      _scanIsolate?.kill(priority: Isolate.immediate);
      _scanPort?.close();
      if (mounted) {
        setState(() {
          _scanning = false;
          _pausedByBattery = true;
          _progressText = 'Scan paused to save battery — tap refresh.';
        });
      }
    }
  }

  Future<File?> _cacheFile() async {
    final dir = await Native.appDir();
    return dir == null ? null : File('$dir/cleaner_cache.json');
  }

  Future<void> _loadCacheOrScan() async {
    try {
      final f = await _cacheFile();
      if (f != null && await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final at = (j['at'] as num?)?.toInt() ?? 0;
        final age = DateTime.now().millisecondsSinceEpoch - at;
        if (age < 6 * 3600 * 1000) {
          _applyResult(Map<String, dynamic>.from(j['result'] as Map));
          setState(() => _cachedAt = at);
          return;
        }
      }
    } catch (_) {}
    _scan();
  }

  void _applyResult(Map<String, dynamic> r) {
    setState(() {
      _dupGroups = (r['dupGroups'] as List)
          .map((g) => (g as List)
              .map((m) => Map<String, dynamic>.from(m as Map))
              .toList())
          .toList();
      _emptyFolders = List<String>.from(r['emptyFolders'] as List);
      _topFolders = (r['topFolders'] as List)
          .map((m) => Map<String, dynamic>.from(m as Map))
          .toList();
      _junk = ((r['junk'] as List?) ?? [])
          .map((m) => Map<String, dynamic>.from(m as Map))
          .toList();
      _largest = ((r['largestFiles'] as List?) ?? [])
          .map((m) => Map<String, dynamic>.from(m as Map))
          .toList();
      _partial = r['partial'] == true;
      _dupSelected.clear();
      for (final g in _dupGroups) {
        for (var i = 1; i < g.length; i++) {
          _dupSelected.add(g[i]['path'] as String);
        }
      }
      _scanning = false;
    });
  }

  Future<void> _scan() async {
    _scanIsolate?.kill(priority: Isolate.immediate);
    _scanPort?.close();
    setState(() {
      _scanning = true;
      _pausedByBattery = false;
      _cachedAt = null;
      _progressText = 'Scanning your storage…';
      _progressValue = null;
    });
    final port = ReceivePort();
    _scanPort = port;
    try {
      final installed = await Native.installedPackages();
      _scanIsolate = await Isolate.spawn(
        cleanerScanEntry,
        [port.sendPort, kRoot, installed],
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _scanning = false);
      snack(context, 'Scan failed to start: $e');
      return;
    }
    await for (final msg in port) {
      if (!mounted) return;
      final m = Map<String, dynamic>.from(msg as Map);
      if (m['type'] == 'progress') {
        setState(() {
          _progressText = m['text'] as String;
          _progressValue = (m['value'] as num?)?.toDouble();
        });
      } else if (m['type'] == 'result') {
        final result = Map<String, dynamic>.from(m['result'] as Map);
        _applyResult(result);
        // Cache for instant reopen within 6 hours.
        try {
          final f = await _cacheFile();
          await f?.writeAsString(jsonEncode({
            'at': DateTime.now().millisecondsSinceEpoch,
            'result': result,
          }));
        } catch (_) {}
        break;
      } else if (m['type'] == 'error') {
        setState(() => _scanning = false);
        snack(context, 'Scan failed: ${m['error']}');
        break;
      }
    }
    port.close();
    _scanPort = null;
    _scanIsolate = null;
  }

  int get _dupWasted => _dupGroups.fold(
      0, (s, g) => s + (g.first['size'] as int) * (g.length - 1));

  int get _dupSelectedSize {
    var total = 0;
    for (final g in _dupGroups) {
      for (final item in g) {
        if (_dupSelected.contains(item['path'])) {
          total += item['size'] as int;
        }
      }
    }
    return total;
  }

  int get _junkSize =>
      _junk.fold(0, (s, j) => s + ((j['size'] as num?)?.toInt() ?? 0));

  Future<void> _cleanJunk(Map<String, dynamic> j) async {
    final paths = List<String>.from(j['paths'] as List);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text('Clean ${j['label']}?'),
        content: Text(
            '${j['why']}\n\n${j['count']} items · ${fmtSize(j['size'] as int)} '
            'go to Trash first, so you can restore for 30 days.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: const Color(0xFF04241E)),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('Move to trash'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    var done = 0;
    for (final path in paths) {
      try {
        final type = await FileSystemEntity.type(path, followLinks: false);
        if (type == FileSystemEntityType.notFound) continue;
        final isDir = type == FileSystemEntityType.directory;
        await moveToTrash(Entry(path, isDir, isDir ? -1 : 0, 0));
        done++;
      } catch (_) {}
    }
    if (!mounted) return;
    snack(context, 'Moved $done items to trash.');
    _scan();
  }

  Future<void> _deleteSelectedDups() async {
    final paths = List<String>.from(_dupSelected);
    if (paths.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text('Move ${paths.length} duplicates to trash?'),
        content: Text(
            'This frees ${fmtSize(_dupSelectedSize)}. The newest copy of '
            'each file stays. You can restore from Trash for 30 days.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: const Color(0xFF04241E)),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('Move to trash'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    var done = 0;
    for (final g in _dupGroups) {
      for (final item in g) {
        final path = item['path'] as String;
        if (!_dupSelected.contains(path)) continue;
        try {
          await moveToTrash(Entry(path, false, item['size'] as int,
              item['modified'] as int));
          done++;
        } catch (_) {}
      }
    }
    if (!mounted) return;
    snack(context, 'Moved $done duplicates to trash.');
    _scan();
  }

  Future<void> _deleteEmptyFolders() async {
    if (_emptyFolders.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text('Move ${_emptyFolders.length} empty folders to trash?'),
        content: const Text(
            'These folders contain no files. You can restore them from '
            'Trash for 30 days.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: const Color(0xFF04241E)),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: const Text('Move to trash'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    var done = 0;
    for (final path in _emptyFolders) {
      try {
        if (!await Directory(path).exists()) continue;
        await moveToTrash(Entry(path, true, -1, 0));
        done++;
      } catch (_) {}
    }
    if (!mounted) return;
    snack(context, 'Moved $done empty folders to trash.');
    _scan();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storage cleaner'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Scan again',
            onPressed: _scanning ? null : _scan,
          ),
        ],
      ),
      body: _scanning
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                      color: kAccent, value: _progressValue),
                  const SizedBox(height: 18),
                  Text(_progressText,
                      style: const TextStyle(color: kMuted)),
                  const SizedBox(height: 6),
                  const Text('One fast pass over your storage.',
                      style: TextStyle(color: kMuted, fontSize: 12.5)),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                _summaryCard(),
                const SizedBox(height: 22),
                _sectionTitle('Similar photos',
                    'Near-duplicates your exact-duplicate scan misses'),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const SimilarPhotosScreen(),
                  )),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.photo_library_rounded,
                            color: kAccent, size: 28),
                        SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Find similar photos — same shot taken '
                            'several times, keep the best one',
                            style: TextStyle(height: 1.4),
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: kMuted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                _sectionTitle('Safe to clear',
                    'Each one explains why · goes to Trash first'),
                const SizedBox(height: 8),
                if (_junk.isEmpty)
                  _cleanNote('Nothing safe-to-clear found.')
                else
                  for (final j in _junk) _junkCard(j),
                const SizedBox(height: 26),
                _sectionTitle('Duplicate files',
                    '${_dupGroups.length} groups · ${fmtSize(_dupWasted)} wasted · verified identical'),
                const SizedBox(height: 8),
                if (_dupGroups.isEmpty)
                  _cleanNote('No duplicates found. Nice and clean.')
                else ...[
                  for (final g in _dupGroups.take(50)) _dupGroupCard(g),
                  if (_dupGroups.length > 50)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                          '…and ${_dupGroups.length - 50} more groups',
                          style: const TextStyle(color: kMuted)),
                    ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: const Color(0xFF04241E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(_dupSelected.isEmpty
                        ? 'Select duplicates to delete'
                        : 'Move ${_dupSelected.length} to trash · frees ${fmtSize(_dupSelectedSize)}'),
                    onPressed:
                        _dupSelected.isEmpty ? null : _deleteSelectedDups,
                  ),
                ],
                const SizedBox(height: 26),
                _sectionTitle(
                    'Empty folders', '${_emptyFolders.length} found'),
                const SizedBox(height: 8),
                if (_emptyFolders.isEmpty)
                  _cleanNote('No empty folders.')
                else ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final p in _emptyFolders.take(12))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text(
                              p.replaceFirst(kRoot, 'Internal storage'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: kMuted, fontSize: 13),
                            ),
                          ),
                        if (_emptyFolders.length > 12)
                          Text('…and ${_emptyFolders.length - 12} more',
                              style: const TextStyle(color: kMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(
                        'Move ${_emptyFolders.length} empty folders to trash'),
                    onPressed: _deleteEmptyFolders,
                  ),
                ],
                const SizedBox(height: 26),
                _sectionTitle('Largest files', 'Top ${_largest.length}'),
                const SizedBox(height: 8),
                if (_largest.isEmpty)
                  _cleanNote('No files over 10 MB.')
                else
                  for (final f in _largest) _largestRow(f),
                const SizedBox(height: 26),
                _sectionTitle('Biggest folders', 'Tap one to browse it'),
                const SizedBox(height: 8),
                for (final f in _topFolders) _topFolderRow(f),
              ],
            ),
    );
  }

  Widget _summaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Icon(Icons.cleaning_services_rounded,
              color: kAccent, size: 36),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (_dupWasted + _junkSize) > 0
                      ? 'You can free ${fmtSize(_dupWasted + _junkSize)}'
                      : 'Storage looks clean',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_dupGroups.length} duplicate groups · '
                  '${fmtSize(_junkSize)} safe to clear · '
                  '${_emptyFolders.length} empty folders'
                  '${_pausedByBattery ? '\nScan paused to save battery — tap refresh to resume' : ''}'
                  '${_partial ? ' · partial scan (time limit)' : ''}'
                  '${_cachedAt != null ? '\nLast scan ${fmtDate(_cachedAt!)} — tap refresh to rescan' : ''}',
                  style: const TextStyle(color: kMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String sub) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(title,
            style:
                const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(sub,
              style: const TextStyle(color: kMuted, fontSize: 12.5)),
        ),
      ],
    );
  }

  Widget _cleanNote(String msg) {
    return Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: kAccent, size: 20),
        const SizedBox(width: 8),
        Text(msg, style: const TextStyle(color: kMuted)),
      ],
    );
  }

  Widget _dupGroupCard(List<Map<String, dynamic>> g) {
    final size = g.first['size'] as int;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${baseName(g.first['path'] as String)} · ${g.length} copies · '
            '${fmtSize(size)} each',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < g.length; i++)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: kAccent,
              checkColor: const Color(0xFF04241E),
              value: _dupSelected.contains(g[i]['path']),
              title: Text(
                (g[i]['path'] as String)
                    .replaceFirst(kRoot, 'Internal storage'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                i == 0
                    ? 'Newest copy · ${fmtDate(g[i]['modified'] as int)}'
                    : fmtDate(g[i]['modified'] as int),
                style: const TextStyle(color: kMuted, fontSize: 12),
              ),
              onChanged: (v) {
                if (v == true) {
                  final selectedInGroup = g
                      .where((item) => _dupSelected.contains(item['path']))
                      .length;
                  if (selectedInGroup >= g.length - 1) {
                    snack(context,
                        'One copy always stays — unselect another copy first.');
                    return;
                  }
                }
                setState(() {
                  if (v == true) {
                    _dupSelected.add(g[i]['path'] as String);
                  } else {
                    _dupSelected.remove(g[i]['path'] as String);
                  }
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _junkCard(Map<String, dynamic> j) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.cleaning_services_rounded, color: kAccent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${j['label']} · ${fmtSize(j['size'] as int)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('${j['count']} items · ${j['why']}',
                    style:
                        const TextStyle(color: kMuted, fontSize: 12.5)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _cleanJunk(j),
            child: const Text('Clean'),
          ),
        ],
      ),
    );
  }

  Widget _largestRow(Map<String, dynamic> f) {
    final path = f['path'] as String;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(iconFor(path, false),
            color: colorFor(path, false), size: 24),
      ),
      title: Text(baseName(path),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${fmtSize(f['size'] as int)} · ${fmtDate(f['modified'] as int)} · '
        '${parentPath(path).replaceFirst(kRoot, 'Internal storage')}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: kMuted, fontSize: 12.5),
      ),
      trailing: IconButton(
        icon: const Icon(Icons.folder_open_rounded, color: kMuted),
        tooltip: 'Open containing folder',
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => BrowserScreen(
            title: baseName(parentPath(path)),
            initialPath: parentPath(path),
          ),
        )),
      ),
    );
  }

  Widget _topFolderRow(Map<String, dynamic> f) {
    final size = f['size'] as int;
    final maxSize =
        _topFolders.isEmpty ? 1 : (_topFolders.first['size'] as int);
    final frac = maxSize > 0 ? size / maxSize : 0.0;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => BrowserScreen(
          title: baseName(f['path'] as String),
          initialPath: f['path'] as String,
        ),
      )),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.folder_rounded, color: kAmber, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(baseName(f['path'] as String),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                Text('${fmtSize(size)} · ${f['files']} files',
                    style: const TextStyle(color: kMuted, fontSize: 12.5)),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: frac.clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: kCard,
                valueColor: const AlwaysStoppedAnimation(kAccent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fast cleaner scan (v1.1.1): ONE walk for duplicates + empty + biggest,
// progress reporting, small files skipped, hashing time-boxed.
// ---------------------------------------------------------------------------
void cleanerScanEntry(List<dynamic> args) {
  final port = args[0] as SendPort;
  final root = args[1] as String;
  final installed = args.length > 2
      ? List<String>.from(args[2] as List).toSet()
      : <String>{};
  try {
    final result =
        cleanerScan(root, installedPackages: installed, onProgress: (text, value) {
      port.send({'type': 'progress', 'text': text, 'value': value});
    });
    port.send({'type': 'result', 'result': result});
  } catch (e) {
    port.send({'type': 'error', 'error': '$e'});
  }
}

/// Safe-to-clear categories, modeled on Findex / SocketSweep / SD Maid:
/// each says why it is usually safe. Everything still goes to Trash first.
const junkInfo = <String, (String, String)>{
  'thumbnails': (
    'Thumbnail cache',
    'Preview pictures Android rebuilds automatically.'
  ),
  'cache': ('App cache folders', 'Temporary files apps recreate as needed.'),
  'whatsapp_sent': (
    'WhatsApp sent media',
    'Copies of what you sent — the originals are still in your gallery.'
  ),
  'telegram_cache': (
    'Telegram cache',
    'Downloaded media Telegram can fetch again.'
  ),
  'leftover_apps': (
    'Leftover app folders',
    'Folders of apps that are no longer installed.'
  ),
  'old_apks': (
    'Old APK installers',
    'Installer files older than 30 days, or sitting in Downloads.'
  ),
  'temp': ('Temporary files', 'Half-finished downloads and temp files.'),
  'empty_files': ('Empty files', 'Files with nothing inside (0 bytes).'),
};

bool _filesIdentical(String a, String b, int size) {
  final fa = File(a).openSync();
  final fb = File(b).openSync();
  try {
    const chunk = 256 * 1024;
    var remaining = size;
    while (remaining > 0) {
      final n = math.min(chunk, remaining);
      final ba = fa.readSync(n);
      final bb = fb.readSync(n);
      if (ba.length != bb.length) return false;
      for (var i = 0; i < ba.length; i++) {
        if (ba[i] != bb[i]) return false;
      }
      remaining -= n;
    }
    return true;
  } finally {
    fa.closeSync();
    fb.closeSync();
  }
}

Map<String, dynamic> cleanerScan(
  String root, {
  Set<String> installedPackages = const {},
  void Function(String text, double? value)? onProgress,
}) {
  final sw = Stopwatch()..start();
  const minDupSize = 50 * 1024;
  final now = DateTime.now().millisecondsSinceEpoch;
  final oldCutoff = now - 30 * 24 * 3600 * 1000;
  final bySize = <int, List<Map<String, dynamic>>>{};
  final allDirs = <String>[];
  final dirsWithFiles = <String>{};
  final topAgg = <String, List<int>>{};
  final largest = <Map<String, dynamic>>[];
  // junk id -> {count, size, paths}
  final junk = <String, Map<String, dynamic>>{};
  var filesScanned = 0;

  void addJunkFile(String id, String path, int size) {
    final j = junk.putIfAbsent(
        id, () => {'count': 0, 'size': 0, 'paths': <String>[]});
    j['count'] = (j['count'] as int) + 1;
    j['size'] = (j['size'] as int) + size;
    final paths = j['paths'] as List<String>;
    if (paths.length < 2000) paths.add(path);
  }

  void addJunkFolder(String id, String folderPath) {
    final j = junk.putIfAbsent(
        id, () => {'count': 0, 'size': 0, 'paths': <String>[]});
    j['count'] = (j['count'] as int) + 1;
    (j['paths'] as List<String>).add(folderPath);
  }

  void addJunkFolderBytes(String id, int size) {
    final j = junk[id];
    if (j != null) j['size'] = (j['size'] as int) + size;
  }

  // Stack of (dirPath, topFolderPath, junkMode). junkMode is a junk id when
  // everything under this folder counts as that kind of junk.
  final stack = <(String, String?, String?)>[(root, null, null)];
  while (stack.isNotEmpty) {
    final (dirPath, top, mode) = stack.removeLast();
    List<FileSystemEntity> children;
    try {
      children = Directory(dirPath).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final e in children) {
      if (e is Directory) {
        final name = baseName(e.path);
        var childMode = mode;
        if (mode == null) {
          if (name == '.thumbnails') {
            childMode = 'thumbnails';
            addJunkFolder('thumbnails', e.path);
          } else if (dirPath == '$root/Android/media' &&
              installedPackages.isNotEmpty &&
              name.contains('.') &&
              !installedPackages.contains(name)) {
            childMode = 'leftover_apps';
            addJunkFolder('leftover_apps', e.path);
          } else if ((name == 'cache' || name == 'Cache') &&
              e.path.contains('/Android/media/')) {
            childMode = 'cache';
            addJunkFolder('cache', e.path);
          } else if (name.toLowerCase().contains('telegram') &&
              name.toLowerCase().contains('cache')) {
            childMode = 'telegram_cache';
            addJunkFolder('telegram_cache', e.path);
          } else if (_skipDir(e.path)) {
            continue;
          }
        }
        final childTop = top ?? e.path;
        if (top == null) topAgg.putIfAbsent(e.path, () => [0, 0]);
        if (childMode == null) allDirs.add(e.path);
        stack.add((e.path, childTop, childMode));
      } else if (e is File) {
        filesScanned++;
        if (filesScanned % 3000 == 0) {
          onProgress?.call('Scanning… $filesScanned files', null);
        }
        int size, mod;
        try {
          final stat = e.statSync();
          size = stat.size;
          mod = stat.modified.millisecondsSinceEpoch;
        } catch (_) {
          continue;
        }
        if (top != null) {
          final agg = topAgg[top]!;
          agg[0] += size;
          agg[1]++;
        }
        var p = parentPath(e.path);
        while (p.length >= root.length && !dirsWithFiles.contains(p)) {
          dirsWithFiles.add(p);
          if (p == root) break;
          p = parentPath(p);
        }
        if (mode != null) {
          addJunkFolderBytes(mode, size);
          continue; // junk files are not duplicate/largest candidates
        }
        // Safe-to-clear classification
        final ext = extOf(e.path);
        if (size == 0) {
          addJunkFile('empty_files', e.path, 0);
        } else if (ext == 'tmp' ||
            ext == 'temp' ||
            ext == 'part' ||
            ext == 'crdownload' ||
            (ext == 'log' && mod < oldCutoff)) {
          addJunkFile('temp', e.path, size);
        } else if (ext == 'apk' &&
            (mod < oldCutoff || e.path.contains('/Download'))) {
          addJunkFile('old_apks', e.path, size);
        } else if (e.path.contains('/WhatsApp/Media/') &&
            e.path.contains('/Sent/')) {
          addJunkFile('whatsapp_sent', e.path, size);
        }
        if (size >= minDupSize) {
          bySize.putIfAbsent(size, () => []).add({
            'path': e.path,
            'size': size,
            'modified': mod,
          });
        }
        if (size >= 10 * 1024 * 1024) {
          largest.add({'path': e.path, 'size': size, 'modified': mod});
          if (largest.length > 200) {
            largest.sort(
                (a, b) => (b['size'] as int).compareTo(a['size'] as int));
            largest.removeRange(50, largest.length);
          }
        }
      }
    }
  }

  // Staged duplicate detection (fclones / Quarry style):
  // size -> partial hash (head+tail) -> byte-for-byte verification.
  final candidates = bySize.entries.where((e) => e.value.length > 1).toList()
    ..sort((a, b) => (b.key * (b.value.length - 1))
        .compareTo(a.key * (a.value.length - 1)));
  final dupGroups = <List<Map<String, dynamic>>>[];
  var partial = false;
  final hashStart = sw.elapsedMilliseconds;
  for (var gi = 0; gi < candidates.length; gi++) {
    if (gi % 5 == 0) {
      onProgress?.call(
        'Verifying duplicates… ${gi + 1} of ${candidates.length}',
        candidates.isEmpty ? null : gi / candidates.length,
      );
      if (sw.elapsedMilliseconds - hashStart > 45000) {
        partial = true;
        break;
      }
    }
    final entry = candidates[gi];
    final byHash = <String, List<Map<String, dynamic>>>{};
    for (final item in entry.value) {
      try {
        final raf = File(item['path'] as String).openSync();
        final len = entry.key;
        final head = raf.readSync(math.min(len, 16384));
        List<int> tail = const [];
        if (len > 16384) {
          raf.setPositionSync(len - 16384);
          tail = raf.readSync(16384);
        }
        raf.closeSync();
        final h1 = _fnv1a(head, 0x811c9dc5);
        final h2 = _fnv1a(tail, 0x811c9dc5 ^ len);
        byHash.putIfAbsent('$h1-$h2', () => []).add(item);
      } catch (_) {}
    }
    for (final same in byHash.values) {
      if (same.length < 2) continue;
      // Final stage: byte-compare against each subgroup leader so a
      // partial-hash match can never cause a wrong deletion.
      final subgroups = <List<Map<String, dynamic>>>[];
      for (final item in same) {
        var placed = false;
        for (final sub in subgroups) {
          try {
            if (_filesIdentical(sub.first['path'] as String,
                item['path'] as String, entry.key)) {
              sub.add(item);
              placed = true;
              break;
            }
          } catch (_) {}
        }
        if (!placed) subgroups.add([item]);
      }
      for (final sub in subgroups) {
        if (sub.length < 2) continue;
        sub.sort((a, b) =>
            (b['modified'] as int).compareTo(a['modified'] as int));
        dupGroups.add(sub);
      }
    }
    if (dupGroups.length >= 200) {
      partial = gi < candidates.length - 1;
      break;
    }
  }
  dupGroups.sort((a, b) {
    final wastedA = (a.first['size'] as int) * (a.length - 1);
    final wastedB = (b.first['size'] as int) * (b.length - 1);
    return wastedB.compareTo(wastedA);
  });

  final emptyFolders =
      allDirs.where((d) => !dirsWithFiles.contains(d)).toList()
        ..sort((a, b) => a.length.compareTo(b.length));
  final topFolders = topAgg.entries
      .map((e) => {'path': e.key, 'size': e.value[0], 'files': e.value[1]})
      .toList()
    ..sort((a, b) => (b['size'] as int).compareTo(a['size'] as int));
  largest.sort((a, b) => (b['size'] as int).compareTo(a['size'] as int));

  final junkList = junk.entries
      .where((e) => (e.value['count'] as int) > 0)
      .map((e) => {
            'id': e.key,
            'label': junkInfo[e.key]?.$1 ?? e.key,
            'why': junkInfo[e.key]?.$2 ?? '',
            'count': e.value['count'],
            'size': e.value['size'],
            'paths': e.value['paths'],
          })
      .toList()
    ..sort((a, b) => (b['size'] as int).compareTo(a['size'] as int));

  return {
    'dupGroups': dupGroups,
    'emptyFolders':
        emptyFolders.length > 500 ? emptyFolders.sublist(0, 500) : emptyFolders,
    'topFolders': topFolders,
    'junk': junkList,
    'largestFiles': largest.length > 20 ? largest.sublist(0, 20) : largest,
    'filesScanned': filesScanned,
    'partial': partial,
    'elapsedMs': sw.elapsedMilliseconds,
  };
}

// ---------------------------------------------------------------------------
// Wi-Fi transfer (v1.3): PIN-protected HTTP server on the local network.
// Browse, download and upload from any browser on the same Wi-Fi.
// ---------------------------------------------------------------------------
class WifiTransferServer {
  final String rootDir;
  final String pin;
  final void Function(String event)? onEvent;
  HttpServer? _server;
  DateTime lastActivity = DateTime.now();

  WifiTransferServer({required this.rootDir, required this.pin, this.onEvent});

  int get port => _server?.port ?? 0;
  bool get running => _server != null;

  Future<int> start({int preferredPort = 8765}) async {
    Object? lastError;
    for (var p = preferredPort; p < preferredPort + 10; p++) {
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, p);
        break;
      } catch (e) {
        lastError = e;
      }
    }
    if (_server == null) {
      // Last resort: any free port.
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      } catch (_) {
        throw 'Could not start the server: $lastError';
      }
    }
    _server!.listen(_handle, onError: (_) {});
    return port;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  String? _safePath(String? path) {
    if (path == null || path.isEmpty) return rootDir;
    final normalized = Uri.file(path).normalizePath().toFilePath();
    final rootNorm = Uri.file(rootDir).normalizePath().toFilePath();
    if (normalized == rootNorm || normalized.startsWith('$rootNorm/')) {
      return normalized;
    }
    return null;
  }

  bool _authorized(HttpRequest req) =>
      req.uri.queryParameters['pin'] == pin ||
      req.headers.value('x-atlas-pin') == pin;

  Future<void> _handle(HttpRequest req) async {
    lastActivity = DateTime.now();
    try {
      final path = req.uri.path;
      if (path == '/' || path == '/index.html') {
        req.response.headers.contentType = ContentType.html;
        req.response.write(_wifiHtml);
        await req.response.close();
        return;
      }
      if (!_authorized(req)) {
        await _json(req, 401, {'error': 'Wrong or missing PIN'});
        return;
      }
      switch (path) {
        case '/api/list':
          await _list(req);
          break;
        case '/download':
          await _download(req);
          break;
        case '/upload':
          await _upload(req);
          break;
        case '/mkdir':
          await _mkdir(req);
          break;
        case '/delete':
          await _delete(req);
          break;
        case '/thumb':
          await _thumb(req);
          break;
        case '/preview':
          await _preview(req);
          break;
        case '/api/search':
          await _search(req);
          break;
        default:
          await _json(req, 404, {'error': 'Not found'});
      }
    } catch (e) {
      try {
        await _json(req, 500, {'error': '$e'});
      } catch (_) {}
    }
  }

  Future<void> _json(HttpRequest req, int status, Object body) async {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(body));
    await req.response.close();
  }

  Future<void> _list(HttpRequest req) async {
    final dirPath = _safePath(req.uri.queryParameters['path']);
    if (dirPath == null) {
      await _json(req, 403, {'error': 'Outside storage'});
      return;
    }
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await _json(req, 404, {'error': 'Folder not found'});
      return;
    }
    final entries = <Map<String, dynamic>>[];
    await for (final e in dir.list(followLinks: false)) {
      try {
        final stat = await e.stat();
        final isDir = stat.type == FileSystemEntityType.directory;
        entries.add({
          'name': baseName(e.path),
          'path': e.path,
          'isDir': isDir,
          'size': isDir ? -1 : stat.size,
          'modified': stat.modified.millisecondsSinceEpoch,
        });
      } catch (_) {}
    }
    entries.sort((a, b) {
      if (a['isDir'] != b['isDir']) return (a['isDir'] as bool) ? -1 : 1;
      return (a['name'] as String)
          .toLowerCase()
          .compareTo((b['name'] as String).toLowerCase());
    });
    await _json(req, 200, {'path': dirPath, 'root': rootDir, 'entries': entries});
  }

  Future<void> _download(HttpRequest req) async {
    final filePath = _safePath(req.uri.queryParameters['path']);
    if (filePath == null) {
      await _json(req, 403, {'error': 'Outside storage'});
      return;
    }
    final file = File(filePath);
    if (!await file.exists()) {
      await _json(req, 404, {'error': 'File not found'});
      return;
    }
    final name = baseName(filePath);
    req.response.headers
      ..set(HttpHeaders.contentTypeHeader, 'application/octet-stream')
      ..set('Content-Disposition',
          'attachment; filename*=UTF-8\'\'${Uri.encodeComponent(name)}')
      ..set(HttpHeaders.contentLengthHeader, await file.length());
    onEvent?.call('Downloaded $name');
    await file.openRead().pipe(req.response);
  }

  Future<void> _upload(HttpRequest req) async {
    if (req.method != 'POST') {
      await _json(req, 405, {'error': 'POST only'});
      return;
    }
    final dirPath = _safePath(req.uri.queryParameters['dir']);
    final rawName = req.uri.queryParameters['name'] ?? 'upload.bin';
    final name = baseName(rawName);
    if (dirPath == null || name.isEmpty || name == '.' || name == '..') {
      await _json(req, 400, {'error': 'Bad destination'});
      return;
    }
    await Directory(dirPath).create(recursive: true);
    var dest = '$dirPath/$name';
    if (await FileSystemEntity.type(dest) !=
        FileSystemEntityType.notFound) {
      final base = stripExt(name);
      final ext = extOf(name);
      var i = 1;
      while (true) {
        final candidate = ext.isEmpty ? '$base ($i)' : '$base ($i).$ext';
        dest = '$dirPath/$candidate';
        if (await FileSystemEntity.type(dest) ==
            FileSystemEntityType.notFound) {
          break;
        }
        i++;
      }
    }
    final sink = File(dest).openWrite();
    var bytes = 0;
    await for (final chunk in req) {
      bytes += chunk.length;
      sink.add(chunk);
    }
    await sink.flush();
    await sink.close();
    onEvent?.call('Received ${baseName(dest)} (${fmtSize(bytes)})');
    await _json(req, 200, {'ok': true, 'path': dest, 'size': bytes});
  }

  Future<void> _mkdir(HttpRequest req) async {
    final dirPath = _safePath(req.uri.queryParameters['path']);
    if (dirPath == null) {
      await _json(req, 403, {'error': 'Outside storage'});
      return;
    }
    await Directory(dirPath).create(recursive: true);
    onEvent?.call('Created folder ${baseName(dirPath)}');
    await _json(req, 200, {'ok': true, 'path': dirPath});
  }

  final Map<String, Uint8List> _thumbCache = {};

  Future<void> _thumb(HttpRequest req) async {
    final filePath = _safePath(req.uri.queryParameters['path']);
    if (filePath == null) {
      await _json(req, 403, {'error': 'Outside storage'});
      return;
    }
    var bytes = _thumbCache[filePath];
    if (bytes == null) {
      bytes = isImage(filePath)
          ? await Native.imageThumbnail(filePath)
          : isVideo(filePath)
              ? await Native.videoThumbnail(filePath)
              : null;
      if (bytes != null) {
        if (_thumbCache.length > 400) _thumbCache.clear();
        _thumbCache[filePath] = bytes;
      }
    }
    if (bytes == null) {
      await _json(req, 404, {'error': 'No thumbnail'});
      return;
    }
    req.response.headers
      ..set(HttpHeaders.contentTypeHeader, 'image/jpeg')
      ..set(HttpHeaders.cacheControlHeader, 'private, max-age=3600')
      ..set(HttpHeaders.contentLengthHeader, bytes.length);
    req.response.add(bytes);
    await req.response.close();
  }

  static const _mimeTypes = {
    'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
    'gif': 'image/gif', 'webp': 'image/webp', 'bmp': 'image/bmp',
    'mp4': 'video/mp4', 'webm': 'video/webm', 'mov': 'video/quicktime',
    'mkv': 'video/x-matroska', 'mp3': 'audio/mpeg', 'wav': 'audio/wav',
    'ogg': 'audio/ogg', 'm4a': 'audio/mp4', 'flac': 'audio/flac',
    'pdf': 'application/pdf', 'txt': 'text/plain; charset=utf-8',
    'md': 'text/plain; charset=utf-8', 'json': 'application/json',
    'html': 'text/html; charset=utf-8', 'csv': 'text/csv; charset=utf-8',
  };

  Future<void> _preview(HttpRequest req) async {
    final filePath = _safePath(req.uri.queryParameters['path']);
    if (filePath == null) {
      await _json(req, 403, {'error': 'Outside storage'});
      return;
    }
    final file = File(filePath);
    if (!await file.exists()) {
      await _json(req, 404, {'error': 'File not found'});
      return;
    }
    final length = await file.length();
    final mime = _mimeTypes[extOf(filePath)] ?? 'application/octet-stream';
    var start = 0;
    var end = length - 1;
    final range = req.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      final match = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(range);
      if (match != null) {
        if (match.group(1)!.isNotEmpty) {
          start = int.parse(match.group(1)!);
        }
        if (match.group(2)!.isNotEmpty) {
          end = int.parse(match.group(2)!);
        }
        if (start > end || start >= length) {
          req.response.statusCode = 416;
          req.response.headers
              .set(HttpHeaders.contentRangeHeader, 'bytes */$length');
          await req.response.close();
          return;
        }
        end = math.min(end, length - 1);
        req.response.statusCode = 206;
        req.response.headers.set(
            HttpHeaders.contentRangeHeader, 'bytes $start-$end/$length');
      }
    }
    req.response.headers
      ..set(HttpHeaders.contentTypeHeader, mime)
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentLengthHeader, end - start + 1);
    await file.openRead(start, end + 1).pipe(req.response);
  }

  Future<void> _search(HttpRequest req) async {
    final q = (req.uri.queryParameters['q'] ?? '').trim().toLowerCase();
    if (q.length < 2) {
      await _json(req, 200, {'entries': []});
      return;
    }
    final results = <Map<String, dynamic>>[];
    if (SearchIndex.hasIndex) {
      for (final e in SearchIndex.entries) {
        if (results.length >= 200) break;
        if (!e.path.startsWith(rootDir)) continue;
        if (baseName(e.path).toLowerCase().contains(q)) {
          results.add({
            'name': baseName(e.path),
            'path': e.path,
            'isDir': e.isDir,
            'size': e.isDir ? -1 : e.size,
            'modified': e.modified,
          });
        }
      }
    } else {
      // No index yet: bounded walk.
      var visited = 0;
      await for (final e
          in Directory(rootDir).list(recursive: true, followLinks: false)) {
        if (++visited > 20000 || results.length >= 200) break;
        if (!baseName(e.path).toLowerCase().contains(q)) continue;
        try {
          final stat = await e.stat();
          final isDir = stat.type == FileSystemEntityType.directory;
          results.add({
            'name': baseName(e.path),
            'path': e.path,
            'isDir': isDir,
            'size': isDir ? -1 : stat.size,
            'modified': stat.modified.millisecondsSinceEpoch,
          });
        } catch (_) {}
      }
    }
    await _json(req, 200, {'entries': results});
  }

  Future<void> _delete(HttpRequest req) async {
    final target = _safePath(req.uri.queryParameters['path']);
    if (target == null || target == rootDir) {
      await _json(req, 403, {'error': 'Cannot delete that'});
      return;
    }
    final type = await FileSystemEntity.type(target, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await _json(req, 404, {'error': 'Not found'});
      return;
    }
    final isDir = type == FileSystemEntityType.directory;
    // Deleting from the browser still goes to Trash, never permanent.
    await moveToTrash(Entry(target, isDir, isDir ? -1 : 0, 0));
    onEvent?.call('Moved ${baseName(target)} to trash');
    await _json(req, 200, {'ok': true});
  }
}

Future<String?> localIpAddress() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    String? fallback;
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        final ip = addr.address;
        final isPrivate = ip.startsWith('192.168.') ||
            ip.startsWith('10.') ||
            RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip);
        if (!isPrivate) continue;
        final name = iface.name.toLowerCase();
        if (name.contains('wlan') || name.contains('wifi')) return ip;
        fallback ??= ip;
      }
    }
    return fallback;
  } catch (_) {
    return null;
  }
}

const _wifiHtml = r'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Atlas Files — Wi-Fi transfer</title>
<style>
*{box-sizing:border-box}
body{font-family:system-ui,sans-serif;background:#0B1220;color:#fff;margin:0}
a{color:#2DD4BF;text-decoration:none;cursor:pointer}
button{background:#2DD4BF;color:#04241E;border:0;border-radius:10px;
padding:9px 15px;font-weight:700;cursor:pointer}
button.ghost{background:#182238;color:#fff}
button:disabled{opacity:.4;cursor:default}
input,select{background:#131C2E;color:#fff;border:1px solid #334155;
border-radius:10px;padding:9px 12px}
.muted{color:#94A3B8}
#layout{display:flex;min-height:100vh}
#side{width:210px;flex:none;background:#0E1729;border-right:1px solid #1E293B;
padding:18px 12px}
#side h1{font-size:19px;margin:0 6px 4px}
#side .sub{margin:0 6px 18px;font-size:13px}
.place{display:flex;gap:10px;align-items:center;padding:10px;border-radius:10px;
cursor:pointer;color:#CBD5E1}
.place:hover{background:#16223C}
.place.active{background:#123B36;color:#2DD4BF;font-weight:700}
#main{flex:1;padding:18px 22px;min-width:0}
#toolbar{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-bottom:12px}
#crumbs{font-size:17px;font-weight:600;display:flex;gap:6px;flex-wrap:wrap;
align-items:center;flex:1;min-width:200px}
#crumbs .sep{color:#475569;font-weight:400}
#search{width:240px}
#drop{border:2px dashed #334155;border-radius:16px;padding:20px;text-align:center;
margin:14px 0;color:#94A3B8}
#drop.over{border-color:#2DD4BF;color:#2DD4BF}
#bar{height:10px;background:#131C2E;border-radius:6px;overflow:hidden;display:none}
#fill{height:100%;width:0;background:#2DD4BF}
table{width:100%;border-collapse:collapse}
td,th{padding:8px;border-bottom:1px solid #1E293B;text-align:left;vertical-align:middle}
th{cursor:pointer;user-select:none;color:#CBD5E1}
tr:hover{background:#111B30}
.thumb{width:52px;height:52px;object-fit:cover;border-radius:9px;background:#16223C;
display:block}
.icon{width:52px;height:52px;border-radius:9px;background:#16223C;display:flex;
align-items:center;justify-content:center;font-size:25px}
#grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:14px}
.card{background:#101A2E;border:1px solid #1E293B;border-radius:14px;padding:10px;
cursor:pointer}
.card:hover{border-color:#2DD4BF}
.card .thumb,.card .icon{width:100%;height:104px;font-size:42px}
.card .nm{margin-top:8px;font-size:13px;word-break:break-all;
display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
.card .meta{font-size:12px;color:#94A3B8;margin-top:3px}
#pinbox{max-width:340px;margin:80px auto;text-align:center;padding:20px}
#lightbox{position:fixed;inset:0;background:rgba(3,7,17,.94);display:none;
flex-direction:column;z-index:50}
#lbhead{display:flex;gap:10px;align-items:center;padding:14px 18px}
#lbname{flex:1;font-weight:700;word-break:break-all}
#lbbody{flex:1;display:flex;align-items:center;justify-content:center;
min-height:0;padding:0 70px 18px;position:relative}
#lbbody img,#lbbody video{max-width:100%;max-height:100%;border-radius:10px}
#lbbody iframe{width:100%;height:100%;border:0;background:#fff;border-radius:10px}
#lbbody pre{max-width:900px;width:100%;height:100%;overflow:auto;background:#101A2E;
padding:18px;border-radius:10px;white-space:pre-wrap}
.nav{position:absolute;top:50%;transform:translateY(-50%);font-size:26px;
width:52px;height:52px;border-radius:50%;padding:0}
#prev{left:10px}#next{right:10px}
@media(max-width:760px){#side{display:none}#lbbody{padding:0 8px 12px}
.nav{width:42px;height:42px}}
</style></head><body>
<div id="pinbox" style="display:none">
<h1>📁 Atlas Files</h1><p class="muted">Enter the PIN shown on the phone</p>
<input id="pininput" inputmode="numeric" placeholder="PIN"
style="font-size:22px;text-align:center">
<p><button onclick="setPin()">Connect</button></p></div>

<div id="app" style="display:none"><div id="layout">
<aside id="side">
<h1>📁 Atlas Files</h1><p class="sub muted">Wi-Fi transfer</p>
<div id="places"></div>
</aside>
<main id="main">
<div id="toolbar">
<button class="ghost" id="back" title="Back">←</button>
<button class="ghost" id="fwd" title="Forward">→</button>
<button class="ghost" id="up" title="Parent folder">⬆</button>
<div id="crumbs"></div>
<input id="search" placeholder="🔍 Search all files…">
<select id="sort">
<option value="name">Name</option><option value="modified">Date</option>
<option value="size">Size</option><option value="type">Type</option>
</select>
<button class="ghost" id="dir" title="Sort direction">↑</button>
<button class="ghost" id="view" title="Grid / list">▦</button>
<button class="ghost" id="refresh" title="Refresh">↻</button>
</div>
<div id="drop">Drag &amp; drop files here to send them to the phone
<span class="muted">or</span>
<input type="file" id="picker" multiple>
<button class="ghost" onclick="newFolder()">New folder</button></div>
<div id="bar"><div id="fill"></div></div>
<p id="status" class="muted"></p>
<div id="content"></div>
</main></div></div>

<div id="lightbox">
<div id="lbhead"><span id="lbname"></span>
<button class="ghost" id="lbdownload">Download</button>
<button class="ghost" onclick="closePreview()">✕ Close</button></div>
<div id="lbbody">
<button class="ghost nav" id="prev" onclick="stepPreview(-1)">‹</button>
<div id="lbcontent" style="display:contents"></div>
<button class="ghost nav" id="next" onclick="stepPreview(1)">›</button>
</div></div>

<script>
let pin=new URLSearchParams(location.search).get('pin')||'';
let cur=null,root=null,entries=[],searchMode=false;
let history=[],histIdx=-1;
let sortKey=localStorage.getItem('atlasSort')||'name';
let sortAsc=localStorage.getItem('atlasAsc')!=='0';
let grid=localStorage.getItem('atlasGrid')==='1';
const $=id=>document.getElementById(id);
const IMG=['jpg','jpeg','png','gif','webp','bmp','heic','heif'];
const VID=['mp4','mkv','avi','mov','webm','3gp','m4v'];
const AUD=['mp3','wav','ogg','m4a','flac','aac'];
const PLACES=[['🏠','Internal storage',''],['⬇️','Download','/Download'],
['📷','Camera','/DCIM/Camera'],['🖼️','Pictures','/Pictures'],
['📄','Documents','/Documents'],['🎵','Music','/Music'],
['🎬','Movies','/Movies'],['📱','WhatsApp','/Android/media/com.whatsapp/WhatsApp/Media']];
function ext(n){const i=n.lastIndexOf('.');return i<0?'':n.slice(i+1).toLowerCase();}
function kind(e){if(e.isDir)return'dir';const x=ext(e.name);
if(IMG.includes(x))return'image';if(VID.includes(x))return'video';
if(AUD.includes(x))return'audio';if(x==='pdf')return'pdf';
if(['txt','md','json','csv','log','xml','html'].includes(x))return'text';
if(['zip','rar','7z','tar','gz'].includes(x))return'archive';
if(x==='apk')return'apk';return'file';}
function icon(e){return{dir:'📁',image:'🖼️',video:'🎬',audio:'🎵',pdf:'📕',
text:'📄',archive:'🗜️',apk:'📱',file:'📄'}[kind(e)];}
function fmt(n){if(n<0)return'—';const u=['B','KB','MB','GB','TB'];let i=0;
while(n>=1024&&i<4){n/=1024;i++;}return n.toFixed(i?1:0)+' '+u[i];}
function setPin(){pin=$('pininput').value.trim();
history.replaceState(null,'','/?pin='+encodeURIComponent(pin));boot();}
async function api(path,opts){const r=await fetch(path+(path.includes('?')?'&':'?')
+'pin='+encodeURIComponent(pin),opts);
if(r.status===401){$('app').style.display='none';
$('pinbox').style.display='block';throw new Error('pin');}return r;}
function thumbUrl(e){return'/thumb?path='+encodeURIComponent(e.path)
+'&pin='+encodeURIComponent(pin);}
function previewUrl(e){return'/preview?path='+encodeURIComponent(e.path)
+'&pin='+encodeURIComponent(pin);}
async function load(path,push=true){
const r=await api('/api/list'+(path?'?path='+encodeURIComponent(path):''));
const d=await r.json();cur=d.path;root=d.root;entries=d.entries;searchMode=false;
$('search').value='';
if(push){history=history.slice(0,histIdx+1);history.push(cur);histIdx++;}
render();}
function sorted(list){const dirs=list.filter(e=>e.isDir),files=list.filter(e=>!e.isDir);
const cmp=(a,b)=>{let v=0;
if(sortKey==='name')v=a.name.toLowerCase().localeCompare(b.name.toLowerCase());
else if(sortKey==='size')v=a.size-b.size;
else if(sortKey==='modified')v=a.modified-b.modified;
else v=ext(a.name).localeCompare(ext(b.name))||
a.name.toLowerCase().localeCompare(b.name.toLowerCase());
return sortAsc?v:-v;};
return[...dirs.sort(cmp),...files.sort(cmp)];}
function render(){
$('app').style.display='block';$('pinbox').style.display='none';
$('back').disabled=histIdx<=0;$('fwd').disabled=histIdx>=history.length-1;
$('up').disabled=searchMode||cur===root;
$('sort').value=sortKey;$('dir').textContent=sortAsc?'↑':'↓';
$('view').textContent=grid?'☰':'▦';
// sidebar
const pl=$('places');pl.innerHTML='';
for(const[ic,label,rel]of PLACES){const d=document.createElement('div');
d.className='place'+((!searchMode&&cur===root+rel)?' active':'');
d.textContent=ic+'  '+label;d.onclick=()=>load(root+rel);pl.appendChild(d);}
// breadcrumbs
const cr=$('crumbs');cr.innerHTML='';
if(searchMode){cr.textContent='🔍 Search results';}
else{const rel=cur===root?[]:cur.slice(root.length+1).split('/');
const home=document.createElement('a');home.textContent='Internal storage';
home.onclick=()=>load(root);cr.appendChild(home);
let acc=root;
for(const part of rel){acc+='/'+part;const p=acc;
const sep=document.createElement('span');sep.className='sep';sep.textContent='/';
cr.appendChild(sep);const a=document.createElement('a');a.textContent=part;
a.onclick=()=>load(p);cr.appendChild(a);}}
const list=sorted(entries);
const total=list.filter(e=>!e.isDir).reduce((s,e)=>s+Math.max(e.size,0),0);
$('status').textContent=list.length+' items · '+fmt(total)
+(searchMode?' · tap a folder result to open it':'');
const c=$('content');c.innerHTML='';
if(grid){const g=document.createElement('div');g.id='grid';
for(const e of list)g.appendChild(card(e));c.appendChild(g);}
else{const tb=document.createElement('table');
tb.innerHTML='<thead><tr><th></th><th data-k="name">Name</th>'+
'<th data-k="size">Size</th><th data-k="modified">Modified</th><th></th></tr></thead>';
const body=document.createElement('tbody');
for(const e of list)body.appendChild(row(e));
tb.appendChild(body);c.appendChild(tb);
tb.querySelectorAll('th[data-k]').forEach(th=>th.onclick=()=>{
if(sortKey===th.dataset.k)sortAsc=!sortAsc;else{sortKey=th.dataset.k;sortAsc=true;}
savePrefs();render();});}}
function thumbEl(e){const k=kind(e);
if(k==='image'||k==='video'){const img=document.createElement('img');
img.className='thumb';img.loading='lazy';img.src=thumbUrl(e);img.alt='';
img.onerror=()=>{const d=document.createElement('div');d.className='icon';
d.textContent=icon(e);img.replaceWith(d);};return img;}
const d=document.createElement('div');d.className='icon';
d.textContent=icon(e);return d;}
function openEntry(e){if(e.isDir)load(e.path);
else if(['image','video','audio','pdf','text'].includes(kind(e)))openPreview(e);
else download(e);}
function actions(e){const td=document.createElement('td');
td.style.whiteSpace='nowrap';
if(!e.isDir){const b=document.createElement('button');b.className='ghost';
b.textContent='Download';b.onclick=ev=>{ev.stopPropagation();download(e);};
td.appendChild(b);}
const del=document.createElement('button');del.className='ghost';
del.textContent='Trash';del.style.marginLeft='6px';
del.onclick=async ev=>{ev.stopPropagation();
if(!confirm('Move '+e.name+' to trash on the phone?'))return;
await api('/delete?path='+encodeURIComponent(e.path),{method:'POST'});
entries=entries.filter(x=>x!==e);render();};
td.appendChild(del);return td;}
function row(e){const tr=document.createElement('tr');
const t0=document.createElement('td');t0.style.width='64px';
t0.appendChild(thumbEl(e));tr.appendChild(t0);
const nm=document.createElement('td');const a=document.createElement('a');
a.textContent=e.name;a.onclick=()=>openEntry(e);nm.appendChild(a);
if(searchMode){const p=document.createElement('div');p.className='muted';
p.style.fontSize='12px';
p.textContent=e.path.replace(root,'Internal storage');nm.appendChild(p);}
tr.appendChild(nm);
const sz=document.createElement('td');
sz.textContent=e.isDir?'Folder':fmt(e.size);tr.appendChild(sz);
const md=document.createElement('td');
md.textContent=new Date(e.modified).toLocaleString();tr.appendChild(md);
tr.appendChild(actions(e));return tr;}
function card(e){const d=document.createElement('div');d.className='card';
d.appendChild(thumbEl(e));
const nm=document.createElement('div');nm.className='nm';nm.textContent=e.name;
d.appendChild(nm);
const meta=document.createElement('div');meta.className='meta';
meta.textContent=e.isDir?'Folder':fmt(e.size);d.appendChild(meta);
d.onclick=()=>openEntry(e);return d;}
// preview lightbox
let previewList=[],previewIdx=0;
function openPreview(e){
previewList=sorted(entries).filter(x=>!x.isDir&&
['image','video','audio','pdf','text'].includes(kind(x)));
previewIdx=Math.max(0,previewList.indexOf(e));showPreview();}
async function showPreview(){const e=previewList[previewIdx];if(!e)return;
$('lightbox').style.display='flex';
$('lbname').textContent=e.name+'  ('+(previewIdx+1)+'/'+previewList.length+')';
$('lbdownload').onclick=()=>download(e);
const c=$('lbcontent');c.innerHTML='';const k=kind(e);
if(k==='image'){const img=document.createElement('img');img.src=previewUrl(e);
c.appendChild(img);}
else if(k==='video'){const v=document.createElement('video');
v.src=previewUrl(e);v.controls=true;v.autoplay=true;c.appendChild(v);}
else if(k==='audio'){const a=document.createElement('audio');
a.src=previewUrl(e);a.controls=true;a.autoplay=true;c.appendChild(a);}
else if(k==='pdf'){const f=document.createElement('iframe');
f.src=previewUrl(e);c.appendChild(f);}
else{const pre=document.createElement('pre');pre.textContent='Loading…';
c.appendChild(pre);
try{const r=await api('/preview?path='+encodeURIComponent(e.path));
pre.textContent=(await r.text()).slice(0,200000);}catch(_){pre.textContent='Could not load.';}}}
function stepPreview(d){previewIdx=(previewIdx+d+previewList.length)%previewList.length;
showPreview();}
function closePreview(){$('lightbox').style.display='none';
$('lbcontent').innerHTML='';}
document.addEventListener('keydown',e=>{
if($('lightbox').style.display!=='flex')return;
if(e.key==='Escape')closePreview();
if(e.key==='ArrowRight')stepPreview(1);
if(e.key==='ArrowLeft')stepPreview(-1);});
function download(e){location.href='/download?path='+encodeURIComponent(e.path)
+'&pin='+encodeURIComponent(pin);}
async function newFolder(){const n=prompt('Folder name');if(!n)return;
await api('/mkdir?path='+encodeURIComponent(cur+'/'+n),{method:'POST'});load(cur,false);}
// toolbar wiring
function savePrefs(){localStorage.setItem('atlasSort',sortKey);
localStorage.setItem('atlasAsc',sortAsc?'1':'0');
localStorage.setItem('atlasGrid',grid?'1':'0');}
$('back').onclick=()=>{if(histIdx>0){histIdx--;load(history[histIdx],false);}};
$('fwd').onclick=()=>{if(histIdx<history.length-1){histIdx++;
load(history[histIdx],false);}};
$('up').onclick=()=>{if(cur&&cur!==root)
load(cur.substring(0,cur.lastIndexOf('/'))||root);};
$('refresh').onclick=()=>searchMode?doSearch():load(cur,false);
$('sort').onchange=e=>{sortKey=e.target.value;savePrefs();render();};
$('dir').onclick=()=>{sortAsc=!sortAsc;savePrefs();render();};
$('view').onclick=()=>{grid=!grid;savePrefs();render();};
let searchTimer=null;
$('search').addEventListener('input',e=>{clearTimeout(searchTimer);
searchTimer=setTimeout(doSearch,300);});
async function doSearch(){const q=$('search').value.trim();
if(q.length<2){if(searchMode)load(cur,false);return;}
const r=await api('/api/search?q='+encodeURIComponent(q));
const d=await r.json();entries=d.entries;searchMode=true;render();}
// upload
function uploadFiles(files){let i=0;const bar=$('bar'),fill=$('fill'),st=$('status');
bar.style.display='block';
function next(){if(i>=files.length){bar.style.display='none';
st.textContent='Done ✓';load(cur,false);return;}
const f=files[i];st.textContent='Sending '+f.name+' ('+(i+1)+'/'+files.length+')';
const x=new XMLHttpRequest();
x.open('POST','/upload?dir='+encodeURIComponent(cur)+'&name='
+encodeURIComponent(f.name)+'&pin='+encodeURIComponent(pin));
x.upload.onprogress=e=>{if(e.lengthComputable)
fill.style.width=(e.loaded/e.total*100)+'%';};
x.onload=()=>{i++;next();};x.onerror=()=>{st.textContent='Failed: '+f.name;i++;next();};
x.send(f);}next();}
$('picker').addEventListener('change',e=>uploadFiles([...e.target.files]));
const drop=$('drop');
drop.addEventListener('dragover',e=>{e.preventDefault();drop.classList.add('over');});
drop.addEventListener('dragleave',()=>drop.classList.remove('over'));
drop.addEventListener('drop',e=>{e.preventDefault();drop.classList.remove('over');
uploadFiles([...e.dataTransfer.files]);});
function boot(){if(!pin){$('pinbox').style.display='block';return;}load(null);}
boot();
</script></body></html>
''';

// ---------------------------------------------------------------------------
// Wi-Fi transfer screen (v1.3)
// ---------------------------------------------------------------------------
class WifiTransferScreen extends StatefulWidget {
  const WifiTransferScreen({super.key});
  @override
  State<WifiTransferScreen> createState() => _WifiTransferScreenState();
}

class _WifiTransferScreenState extends State<WifiTransferScreen> {
  WifiTransferServer? _server;
  String? _ip;
  String _pin = '';
  bool _starting = false;
  String? _error;
  final List<String> _events = [];
  Timer? _idleTimer;
  static const _idleLimit = Duration(minutes: 10);

  @override
  void dispose() {
    _idleTimer?.cancel();
    _server?.stop();
    super.dispose();
  }

  void _armIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      final server = _server;
      if (server == null || !server.running) return;
      if (DateTime.now().difference(server.lastActivity) > _idleLimit) {
        await _stop();
        if (!mounted) return;
        setState(() {
          _error = 'Wi-Fi transfer stopped after 10 minutes idle '
              '(battery guard). Start it again when you need it.';
        });
      }
    });
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    final ip = await localIpAddress();
    if (ip == null) {
      setState(() {
        _starting = false;
        _error = 'No Wi-Fi connection found. Connect the phone to your '
            'home Wi-Fi first, then try again.';
      });
      return;
    }
    _pin = (1000 + math.Random.secure().nextInt(9000)).toString();
    final server = WifiTransferServer(
      rootDir: kRoot,
      pin: _pin,
      onEvent: (event) {
        if (!mounted) return;
        setState(() {
          _events.insert(0, '${fmtDate(DateTime.now().millisecondsSinceEpoch)} — $event');
          if (_events.length > 30) _events.removeLast();
        });
      },
    );
    try {
      await server.start();
      if (!mounted) {
        await server.stop();
        return;
      }
      setState(() {
        _server = server;
        _ip = ip;
        _starting = false;
      });
      _armIdleTimer();
    } catch (e) {
      setState(() {
        _starting = false;
        _error = '$e';
      });
    }
  }

  Future<void> _stop() async {
    _idleTimer?.cancel();
    await _server?.stop();
    if (!mounted) return;
    setState(() {
      _server = null;
      _events.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final running = _server?.running == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Wi-Fi transfer')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          const Icon(Icons.wifi_rounded, size: 72, color: kAccent),
          const SizedBox(height: 18),
          if (!running) ...[
            const Text(
              'Send files between this phone and your computer over your '
              'home Wi-Fi. No cable, no account.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kMuted, height: 1.45),
            ),
            const SizedBox(height: 14),
            const Text(
              'How it works:\n'
              '1. Tap Start — you get an address and a PIN.\n'
              '2. On your laptop, open that address in the browser.\n'
              '3. Enter the PIN, then browse, download, or drag files in.\n\n'
              'Only people on your Wi-Fi with the PIN can connect. '
              'Keep this screen open while transferring.',
              style: TextStyle(height: 1.5),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!,
                  style: const TextStyle(color: kDanger, height: 1.4)),
            ],
            const SizedBox(height: 28),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: const Color(0xFF04241E),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: _starting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Color(0xFF04241E)),
                    )
                  : const Icon(Icons.play_arrow_rounded),
              label: Text(_starting ? 'Starting…' : 'Start Wi-Fi transfer',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              onPressed: _starting ? null : _start,
            ),
          ] else ...[
            const Text(
              'On your laptop browser, open:',
              textAlign: TextAlign.center,
              style: TextStyle(color: kMuted),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  SelectableText(
                    'http://$_ip:${_server!.port}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  const Text('PIN', style: TextStyle(color: kMuted)),
                  Text(
                    _pin,
                    style: const TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 10,
                      color: kAccent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Keep this screen open while transferring. '
              'Deleting from the browser goes to Trash, never permanent.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kMuted, height: 1.4),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: kDanger,
                side: const BorderSide(color: kDanger),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Stop transfer'),
              onPressed: _stop,
            ),
            if (_events.isNotEmpty) ...[
              const SizedBox(height: 28),
              const Text('Activity',
                  style:
                      TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              for (final e in _events)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.swap_horiz_rounded,
                          size: 18, color: kAccent),
                      const SizedBox(width: 10),
                      Expanded(child: Text(e)),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Media bundle (v1.4): video thumbnails, video player, PDF viewer
// ---------------------------------------------------------------------------
class VideoThumbs {
  static final Map<String, Uint8List?> _memory = {};
  static String? _cacheDir;

  static String _key(String path, int modified) =>
      '${_fnv1a(utf8.encode(path), 0x811c9dc5).toRadixString(16)}_$modified';

  static final Map<String, int> _durations = {};

  static Future<int> duration(String path) async {
    final cached = _durations[path];
    if (cached != null) return cached;
    final ms = await Native.videoDurationMs(path);
    _durations[path] = ms;
    return ms;
  }

  static Future<Uint8List?> get(String path, int modified) async {
    final key = _key(path, modified);
    if (_memory.containsKey(key)) return _memory[key];
    try {
      _cacheDir ??= await Native.appDir();
      File? cacheFile;
      if (_cacheDir != null) {
        final dir = Directory('$_cacheDir/thumbs');
        await dir.create(recursive: true);
        cacheFile = File('${dir.path}/$key.jpg');
        if (await cacheFile.exists()) {
          final bytes = await cacheFile.readAsBytes();
          _memory[key] = bytes;
          return bytes;
        }
      }
      final bytes = await Native.videoThumbnail(path);
      _memory[key] = bytes;
      if (bytes != null && cacheFile != null) {
        await cacheFile.writeAsBytes(bytes, flush: false);
      }
      return bytes;
    } catch (_) {
      _memory[key] = null;
      return null;
    }
  }
}

class VideoPlayerScreen extends StatefulWidget {
  final String path;
  const VideoPlayerScreen({super.key, required this.path});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  bool _error = false;
  bool _showControls = true;
  bool _fullscreen = false;
  bool _fill = false;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.path));
    _controller.addListener(_onUpdate);
    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _controller.play();
      _scheduleHide();
    }).catchError((_) {
      if (mounted) setState(() => _error = true);
    });
  }

  void _onUpdate() {
    if (mounted) setState(() {});
    if (_controller.value.hasError && !_error) {
      setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.removeListener(_onUpdate);
    _controller.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controller.value.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHide();
  }

  void _togglePlay() {
    if (_controller.value.isPlaying) {
      _controller.pause();
      _hideTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      if (_controller.value.position >= _controller.value.duration &&
          _controller.value.duration > Duration.zero) {
        _controller.seekTo(Duration.zero);
      }
      _controller.play();
      _scheduleHide();
    }
  }

  void _seekBy(int seconds) {
    final target = _controller.value.position + Duration(seconds: seconds);
    final dur = _controller.value.duration;
    _controller.seekTo(
      target < Duration.zero
          ? Duration.zero
          : (target > dur ? dur : target),
    );
    setState(() => _showControls = true);
    _scheduleHide();
  }

  Future<void> _toggleFullscreen() async {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  String _fmt(Duration d) => fmtDuration(d.inMilliseconds);

  @override
  Widget build(BuildContext context) {
    final value = _controller.value;
    final aspect = _ready && value.aspectRatio > 0 ? value.aspectRatio : 16 / 9;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _fullscreen
          ? null
          : AppBar(
              backgroundColor: Colors.black,
              title: Text(baseName(widget.path),
                  overflow: TextOverflow.ellipsis),
              actions: [
                IconButton(
                  icon: const Icon(Icons.share_rounded),
                  onPressed: () => Native.shareFiles([widget.path]),
                ),
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded),
                  tooltip: 'Open with another app',
                  onPressed: () => Native.openFile(widget.path),
                ),
              ],
            ),
      body: _error
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        color: kMuted, size: 56),
                    const SizedBox(height: 16),
                    const Text(
                      'This video format cannot be played inside Atlas Files.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kMuted, height: 1.45),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Native.openFile(widget.path),
                      child: const Text('Open with another app'),
                    ),
                  ],
                ),
              ),
            )
          : GestureDetector(
              onTap: _toggleControls,
              onDoubleTapDown: (details) {
                final width = MediaQuery.of(context).size.width;
                _seekBy(details.globalPosition.dx < width / 2 ? -10 : 10);
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: _ready
                        ? (_fill
                            ? SizedBox.expand(
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: value.size.width,
                                    height: value.size.height,
                                    child: VideoPlayer(_controller),
                                  ),
                                ),
                              )
                            : AspectRatio(
                                aspectRatio: aspect,
                                child: VideoPlayer(_controller),
                              ))
                        : const CircularProgressIndicator(color: kAccent),
                  ),
                  if (_ready && value.isBuffering)
                    const Center(
                        child: CircularProgressIndicator(color: kAccent)),
                  if (_showControls && _ready) ...[
                    // center play/pause + skip
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            iconSize: 40,
                            color: Colors.white,
                            icon: const Icon(Icons.replay_10_rounded),
                            onPressed: () => _seekBy(-10),
                          ),
                          const SizedBox(width: 24),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              iconSize: 56,
                              color: Colors.white,
                              icon: Icon(value.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded),
                              onPressed: _togglePlay,
                            ),
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 40,
                            color: Colors.white,
                            icon: const Icon(Icons.forward_10_rounded),
                            onPressed: () => _seekBy(10),
                          ),
                        ],
                      ),
                    ),
                    // bottom bar
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.8),
                            ],
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7),
                                overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 14),
                              ),
                              child: Slider(
                                value: value.duration.inMilliseconds == 0
                                    ? 0
                                    : value.position.inMilliseconds
                                        .clamp(0, value.duration.inMilliseconds)
                                        .toDouble(),
                                max: value.duration.inMilliseconds
                                    .toDouble()
                                    .clamp(1, double.infinity),
                                activeColor: kAccent,
                                inactiveColor:
                                    Colors.white.withValues(alpha: 0.3),
                                onChanged: (v) => _controller.seekTo(
                                    Duration(milliseconds: v.round())),
                              ),
                            ),
                            Row(
                              children: [
                                Text(
                                  '${_fmt(value.position)} / ${_fmt(value.duration)}',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 13),
                                ),
                                const Spacer(),
                                PopupMenuButton<double>(
                                  tooltip: 'Speed',
                                  initialValue: value.playbackSpeed,
                                  onSelected: (s) =>
                                      _controller.setPlaybackSpeed(s),
                                  itemBuilder: (_) => [
                                    for (final s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                                      PopupMenuItem(
                                        value: s,
                                        child: Text('${s}x'),
                                      ),
                                  ],
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    child: Text('${value.playbackSpeed}x',
                                        style: const TextStyle(
                                            color: Colors.white)),
                                  ),
                                ),
                                IconButton(
                                  tooltip: _fill ? 'Fit screen' : 'Fill screen',
                                  color: Colors.white,
                                  icon: Icon(_fill
                                      ? Icons.fit_screen_rounded
                                      : Icons.crop_free_rounded),
                                  onPressed: () =>
                                      setState(() => _fill = !_fill),
                                ),
                                IconButton(
                                  tooltip: 'Fullscreen',
                                  color: Colors.white,
                                  icon: Icon(_fullscreen
                                      ? Icons.fullscreen_exit_rounded
                                      : Icons.fullscreen_rounded),
                                  onPressed: _toggleFullscreen,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class PdfViewerScreen extends StatefulWidget {
  final String path;
  const PdfViewerScreen({super.key, required this.path});

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  final _pageController = PageController();
  final Map<int, Uint8List?> _pageCache = {};
  int _pageCount = 0;
  int _current = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Native.pdfPageCount(widget.path).then((count) {
      if (!mounted) return;
      setState(() {
        _pageCount = count;
        _loading = false;
      });
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  int _renderWidth = 1600;

  Future<Uint8List?> _page(int index) async {
    if (_pageCache.containsKey(index)) return _pageCache[index];
    final bytes = await Native.pdfPage(widget.path, index, _renderWidth);
    _pageCache[index] = bytes;
    return bytes;
  }

  void _preloadAround(int index) {
    for (final i in [index - 1, index + 1]) {
      if (i >= 0 && i < _pageCount && !_pageCache.containsKey(i)) {
        _page(i);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    _renderWidth =
        (mq.size.width * mq.devicePixelRatio * 1.5).round().clamp(1200, 2400);
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A1A),
        title: Text(baseName(widget.path), overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            onPressed: () => Native.shareFiles([widget.path]),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: 'Open with another app',
            onPressed: () => Native.openFile(widget.path),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAccent))
          : _pageCount == 0
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'This PDF could not be opened here. '
                      'Try "Open with another app" above.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kMuted, height: 1.45),
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: _pageCount,
                        onPageChanged: (i) {
                          setState(() => _current = i);
                          _preloadAround(i);
                        },
                        itemBuilder: (_, i) => FutureBuilder<Uint8List?>(
                          future: _page(i),
                          builder: (_, snap) {
                            if (snap.connectionState !=
                                ConnectionState.done) {
                              return const Center(
                                  child: CircularProgressIndicator(
                                      color: kAccent));
                            }
                            if (snap.data == null) {
                              return const Center(
                                child: Text('Page could not be rendered.',
                                    style: TextStyle(color: kMuted)),
                              );
                            }
                            return _ZoomableImage(bytes: snap.data!);
                          },
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.chevron_left_rounded),
                              onPressed: _current > 0
                                  ? () => _pageController.previousPage(
                                        duration:
                                            const Duration(milliseconds: 250),
                                        curve: Curves.easeOut,
                                      )
                                  : null,
                            ),
                            Text('Page ${_current + 1} of $_pageCount',
                                style: const TextStyle(color: kMuted)),
                            IconButton(
                              icon: const Icon(Icons.chevron_right_rounded),
                              onPressed: _current < _pageCount - 1
                                  ? () => _pageController.nextPage(
                                        duration:
                                            const Duration(milliseconds: 250),
                                        curve: Curves.easeOut,
                                      )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}


class _ZoomableImage extends StatefulWidget {
  final Uint8List bytes;
  const _ZoomableImage({required this.bytes});

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final _controller = TransformationController();
  TapDownDetails? _doubleTapDetails;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    final scale = _controller.value.getMaxScaleOnAxis();
    if (scale > 1.05) {
      _controller.value = Matrix4.identity();
    } else {
      final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
      const zoom = 2.5;
      _controller.value = Matrix4.identity()
        ..translateByDouble(
            -pos.dx * (zoom - 1), -pos.dy * (zoom - 1), 0, 1)
        ..scaleByDouble(zoom, zoom, zoom, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _doubleTapDetails = d,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 6,
        child: Center(
          child: Image.memory(widget.bytes, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Document viewer (v1.6): Word, Excel, PowerPoint, ODF, CSV, RTF, EPUB
// ---------------------------------------------------------------------------
class DocumentViewerScreen extends StatefulWidget {
  final String path;
  const DocumentViewerScreen({super.key, required this.path});

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  static final Map<String, DocContent> _cache = {};
  late final Future<DocContent> _future;
  double _fontScale = 1.0;
  int _sheetIndex = 0;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<DocContent> _load() async {
    try {
      final stat = await File(widget.path).stat();
      final key =
          '${widget.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
      final cached = _cache[key];
      if (cached != null) return cached;
      final doc = await compute(parseDocumentSync, widget.path);
      if (_cache.length > 8) _cache.clear();
      _cache[key] = doc;
      return doc;
    } catch (_) {
      return compute(parseDocumentSync, widget.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(baseName(widget.path), overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.text_decrease_rounded),
            tooltip: 'Smaller text',
            onPressed: () => setState(
                () => _fontScale = (_fontScale - 0.15).clamp(0.7, 2.0)),
          ),
          IconButton(
            icon: const Icon(Icons.text_increase_rounded),
            tooltip: 'Bigger text',
            onPressed: () => setState(
                () => _fontScale = (_fontScale + 0.15).clamp(0.7, 2.0)),
          ),
          IconButton(
            icon: const Icon(Icons.share_rounded),
            onPressed: () => Native.shareFiles([widget.path]),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: 'Open with another app',
            onPressed: () => Native.openFile(widget.path),
          ),
        ],
      ),
      body: FutureBuilder<DocContent>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
                child: CircularProgressIndicator(color: kAccent));
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.description_outlined,
                        color: kMuted, size: 56),
                    const SizedBox(height: 16),
                    Text('${snap.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: kMuted, height: 1.45)),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Native.openFile(widget.path),
                      child: const Text('Open with another app'),
                    ),
                  ],
                ),
              ),
            );
          }
          final doc = snap.data!;
          switch (doc.kind) {
            case 'sheets':
              return _buildSheets(doc);
            case 'slides':
              return _buildSlides(doc);
            default:
              return _buildText(doc.blocks);
          }
        },
      ),
    );
  }

  Widget _buildText(List<DocBlock> blocks) {
    return Container(
      color: const Color(0xFFFAFAF7),
      child: SelectionArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          itemCount: blocks.length,
          itemBuilder: (_, i) => _blockWidget(blocks[i]),
        ),
      ),
    );
  }

  Widget _blockWidget(DocBlock block) {
    if (block.kind == 'table') return _tableWidget(block.rows);
    final isHeading = block.kind == 'heading' || block.kind == 'slideTitle';
    final baseSize = isHeading
        ? (block.level <= 1 ? 24.0 : block.level == 2 ? 20.0 : 17.0)
        : 16.0;
    return Padding(
      padding: EdgeInsets.only(
          top: isHeading ? 18 : 4, bottom: isHeading ? 8 : 10),
      child: Text.rich(
        TextSpan(
          children: [
            for (final span in block.spans)
              TextSpan(
                text: span.text,
                style: TextStyle(
                  fontWeight:
                      (span.bold || isHeading) ? FontWeight.w700 : FontWeight.w400,
                  fontStyle:
                      span.italic ? FontStyle.italic : FontStyle.normal,
                ),
              ),
          ],
        ),
        style: TextStyle(
          color: const Color(0xFF1A1A1A),
          fontSize: baseSize * _fontScale,
          height: 1.5,
        ),
      ),
    );
  }

  Widget _tableWidget(List<List<String>> rows) {
    final cols = rows.fold(0, (m, r) => r.length > m ? r.length : m);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          border: TableBorder.all(color: const Color(0xFFD8D8D2)),
          defaultColumnWidth: const IntrinsicColumnWidth(),
          children: [
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: r == 0
                    ? const BoxDecoration(color: Color(0xFFEDEDE6))
                    : null,
                children: [
                  for (var c = 0; c < cols; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      child: Text(
                        c < rows[r].length ? rows[r][c] : '',
                        style: TextStyle(
                          color: const Color(0xFF1A1A1A),
                          fontSize: 14 * _fontScale,
                          fontWeight:
                              r == 0 ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheets(DocContent doc) {
    final sheet = doc.sheets[_sheetIndex.clamp(0, doc.sheets.length - 1)];
    final cols = sheet.rows.fold(0, (m, r) => r.length > m ? r.length : m);
    String colName(int i) {
      var name = '';
      var n = i;
      do {
        name = String.fromCharCode(65 + n % 26) + name;
        n = n ~/ 26 - 1;
      } while (n >= 0);
      return name;
    }

    // Column widths from a sample, so rows can be virtualized.
    final widths = <double>[52];
    for (var c = 0; c < cols; c++) {
      var maxChars = colName(c).length;
      for (var r = 0; r < sheet.rows.length && r < 100; r++) {
        if (c < sheet.rows[r].length) {
          final len = sheet.rows[r][c].length;
          if (len > maxChars) maxChars = len;
        }
      }
      widths.add((maxChars * 8.5 * _fontScale + 24).clamp(72, 240));
    }
    final totalWidth = widths.fold(0.0, (a, b) => a + b);

    Widget rowWidget(int r) {
      final isHeader = r < 0;
      return Container(
        decoration: BoxDecoration(
          color: isHeader
              ? const Color(0xFFE4E4DC)
              : (r.isOdd ? const Color(0xFFF2F2EC) : const Color(0xFFFAFAF7)),
          border: const Border(
              bottom: BorderSide(color: Color(0xFFD8D8D2), width: 0.5)),
        ),
        child: Row(
          children: [
            SizedBox(width: widths[0], child: _cell(isHeader ? '' : '${r + 1}', header: true)),
            for (var c = 0; c < cols; c++)
              SizedBox(
                width: widths[c + 1],
                child: _cell(
                  isHeader
                      ? colName(c)
                      : (c < sheet.rows[r].length ? sheet.rows[r][c] : ''),
                  header: isHeader,
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (doc.sheets.length > 1)
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: doc.sheets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text(doc.sheets[i].name),
                selected: i == _sheetIndex,
                onSelected: (_) => setState(() => _sheetIndex = i),
              ),
            ),
          ),
        Expanded(
          child: Container(
            color: const Color(0xFFFAFAF7),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                child: Column(
                  children: [
                    rowWidget(-1),
                    Expanded(
                      child: ListView.builder(
                        itemCount: sheet.rows.length,
                        itemBuilder: (_, r) => rowWidget(r),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _cell(String text, {bool header = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Text(
        text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: header ? const Color(0xFF55554E) : const Color(0xFF1A1A1A),
          fontSize: 14 * _fontScale,
          fontWeight: header ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
  }

  Widget _buildSlides(DocContent doc) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      itemCount: doc.slides.length,
      itemBuilder: (_, i) {
        final slide = doc.slides[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          decoration: BoxDecoration(
            color: const Color(0xFFFAFAF7),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Slide ${i + 1} of ${doc.slides.length}',
                  style: const TextStyle(
                      color: Color(0xFF8A8A82), fontSize: 12)),
              const SizedBox(height: 8),
              if (slide.isEmpty)
                const Text('(no text on this slide)',
                    style: TextStyle(color: Color(0xFF8A8A82))),
              for (final block in slide) _blockWidget(block),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Dual pane (v1.7): two folders side by side, copy/move across
// ---------------------------------------------------------------------------
class DualPaneScreen extends StatefulWidget {
  const DualPaneScreen({super.key});

  @override
  State<DualPaneScreen> createState() => _DualPaneScreenState();
}

class _DualPaneScreenState extends State<DualPaneScreen> {
  String _leftPath = kRoot;
  String _rightPath = '$kRoot/Download';
  int _generation = 0;

  void _swap() {
    setState(() {
      final tmp = _leftPath;
      _leftPath = _rightPath;
      _rightPath = tmp;
      _generation++;
    });
  }

  Widget _pane(String path, bool isLeft) {
    return BrowserScreen(
      key: ValueKey('pane-$isLeft-$_generation-$path'),
      title: baseName(path),
      initialPath: path,
      embedded: true,
      onPathChanged: (p) {
        if (isLeft) {
          _leftPath = p;
        } else {
          _rightPath = p;
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dual pane'),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz_rounded),
            tooltip: 'Swap panes',
            onPressed: _swap,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: kCard,
            child: const Text(
              'Long-press files in one pane, tap Copy or Cut, '
              'then Paste here in the other pane.',
              style: TextStyle(color: kMuted, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: wide
                ? Row(
                    children: [
                      Expanded(child: _pane(_leftPath, true)),
                      const VerticalDivider(width: 1),
                      Expanded(child: _pane(_rightPath, false)),
                    ],
                  )
                : Column(
                    children: [
                      Expanded(child: _pane(_leftPath, true)),
                      const Divider(height: 1),
                      Expanded(child: _pane(_rightPath, false)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// App manager (v1.9)
// ---------------------------------------------------------------------------
class InstalledApp {
  final String label;
  final String package;
  final String version;
  final String sourceDir;
  final int apkSize;
  final int totalSize;
  final int dataSize;
  final int cacheSize;
  final bool system;
  final bool enabled;
  final int lastUpdate;
  const InstalledApp({
    required this.label,
    required this.package,
    required this.version,
    required this.sourceDir,
    required this.apkSize,
    required this.totalSize,
    required this.dataSize,
    required this.cacheSize,
    required this.system,
    required this.enabled,
    required this.lastUpdate,
  });

  factory InstalledApp.fromMap(Map<String, dynamic> m) => InstalledApp(
        label: m['label'] as String? ?? '',
        package: m['package'] as String? ?? '',
        version: m['version'] as String? ?? '',
        sourceDir: m['sourceDir'] as String? ?? '',
        apkSize: (m['apkSize'] as num?)?.toInt() ?? 0,
        totalSize: (m['totalSize'] as num?)?.toInt() ?? 0,
        dataSize: (m['dataSize'] as num?)?.toInt() ?? 0,
        cacheSize: (m['cacheSize'] as num?)?.toInt() ?? 0,
        system: m['system'] as bool? ?? false,
        enabled: m['enabled'] as bool? ?? true,
        lastUpdate: (m['lastUpdate'] as num?)?.toInt() ?? 0,
      );
}

class AppManagerScreen extends StatefulWidget {
  const AppManagerScreen({super.key});

  @override
  State<AppManagerScreen> createState() => _AppManagerScreenState();
}

class _AppManagerScreenState extends State<AppManagerScreen>
    with WidgetsBindingObserver {
  List<InstalledApp> _apps = [];
  bool _loading = true;
  bool _hasUsage = false;
  String _query = '';
  String _filter = 'user'; // user | system | all
  String _sort = 'size'; // size | name | updated
  static final Map<String, Uint8List?> _iconCache = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh after returning from uninstall / usage-access settings.
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final raw = await Native.listApps();
      final usage = await Native.hasUsageAccess();
      if (!mounted) return;
      setState(() {
        _apps = [for (final m in raw) InstalledApp.fromMap(m)];
        _hasUsage = usage;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      snack(context, 'Could not list apps: $e');
    }
  }

  List<InstalledApp> get _visible {
    var list = _apps.where((a) {
      if (_filter == 'user' && a.system) return false;
      if (_filter == 'system' && !a.system) return false;
      if (_query.isNotEmpty &&
          !a.label.toLowerCase().contains(_query) &&
          !a.package.toLowerCase().contains(_query)) {
        return false;
      }
      return true;
    }).toList();
    switch (_sort) {
      case 'name':
        list.sort(
            (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
        break;
      case 'updated':
        list.sort((a, b) => b.lastUpdate.compareTo(a.lastUpdate));
        break;
      default:
        list.sort((a, b) => b.totalSize.compareTo(a.totalSize));
    }
    return list;
  }

  Future<Uint8List?> _icon(String package) async {
    if (_iconCache.containsKey(package)) return _iconCache[package];
    final bytes = await Native.appIcon(package);
    _iconCache[package] = bytes;
    return bytes;
  }

  Future<void> _backupApk(InstalledApp app) async {
    try {
      final dir = Directory('$kRoot/Download/AtlasBackups');
      await dir.create(recursive: true);
      final safeLabel =
          app.label.replaceAll(RegExp(r'[^\w\- ]'), '').trim();
      var dest =
          '${dir.path}/${safeLabel.isEmpty ? app.package : safeLabel}-${app.version}.apk';
      var n = 1;
      while (await File(dest).exists()) {
        dest =
            '${dir.path}/$safeLabel-${app.version} (${n++}).apk';
      }
      await File(app.sourceDir).copy(dest);
      if (mounted) {
        snack(context, 'APK backed up to Download/AtlasBackups/${baseName(dest)}');
      }
    } catch (e) {
      if (mounted) snack(context, 'Backup failed: $e');
    }
  }

  void _appSheet(InstalledApp app) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: _appIconWidget(app, 44),
              title: Text(app.label,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${app.package}\nVersion ${app.version} · ${fmtSize(app.totalSize)}'
                '${_hasUsage ? ' (app ${fmtSize(app.apkSize)}, data ${fmtSize(app.dataSize)}, cache ${fmtSize(app.cacheSize)})' : ' (APK only)'}',
                style: const TextStyle(color: kMuted, fontSize: 12.5),
              ),
              isThreeLine: true,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded, color: kAccent),
              title: const Text('Open app'),
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                final ok = await Native.appAction('openApp', app.package);
                if (!ok && mounted) {
                  snack(context, 'This app has no screen to open.');
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.backup_rounded, color: kAccent),
              title: const Text('Back up APK'),
              subtitle: const Text('Save to Download/AtlasBackups',
                  style: TextStyle(color: kMuted, fontSize: 12)),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _backupApk(app);
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_rounded, color: kAccent),
              title: const Text('App settings'),
              subtitle: const Text('Storage, permissions, clear cache',
                  style: TextStyle(color: kMuted, fontSize: 12)),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                Native.appAction('appSettings', app.package);
              },
            ),
            if (!app.system)
              ListTile(
                leading: const Icon(Icons.delete_rounded, color: kDanger),
                title: const Text('Uninstall'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  Native.appAction('uninstallApp', app.package);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _appIconWidget(InstalledApp app, double size) {
    return FutureBuilder<Uint8List?>(
      future: _icon(app.package),
      builder: (_, snap) {
        if (snap.data == null) {
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.android_rounded, color: kMuted, size: size * 0.6),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(snap.data!, width: size, height: size),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final totalBytes = visible.fold(0, (sum, a) => sum + a.totalSize);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apps'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded),
            tooltip: 'Sort',
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'size', child: Text('Largest first')),
              PopupMenuItem(value: 'name', child: Text('Name A–Z')),
              PopupMenuItem(value: 'updated', child: Text('Recently updated')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _loading = true);
              _load();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search apps…',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: kCard,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) =>
                  setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final f in [
                  ('user', 'My apps'),
                  ('system', 'System'),
                  ('all', 'All'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.$2),
                      selected: _filter == f.$1,
                      onSelected: (_) => setState(() => _filter = f.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (!_loading && !_hasUsage)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, color: kAccent),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Sizes show APK only. Allow usage access to see '
                      'full app + data + cache sizes.',
                      style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  TextButton(
                    onPressed: Native.requestUsageAccess,
                    child: const Text('Allow'),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _loading
                    ? 'Loading apps…'
                    : '${visible.length} apps · ${fmtSize(totalBytes)} total',
                style: const TextStyle(color: kMuted, fontSize: 13),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: kAccent))
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (_, i) {
                      final app = visible[i];
                      return ListTile(
                        leading: _appIconWidget(app, 46),
                        title: Text(app.label,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${app.package} · v${app.version}'
                          '${app.system ? ' · system' : ''}'
                          '${app.enabled ? '' : ' · disabled'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(color: kMuted, fontSize: 12),
                        ),
                        trailing: Text(fmtSize(app.totalSize),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700)),
                        onTap: () => _appSheet(app),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Similar photos (v2.0): dHash fingerprint clustering
// ---------------------------------------------------------------------------
class SimilarPhotosScreen extends StatefulWidget {
  const SimilarPhotosScreen({super.key});

  @override
  State<SimilarPhotosScreen> createState() => _SimilarPhotosScreenState();
}

class _SimilarPhotosScreenState extends State<SimilarPhotosScreen>
    with WidgetsBindingObserver {
  bool _scanning = true;
  bool _cancelled = false;
  bool _pausedByBackground = false;
  String _progress = 'Collecting photos…';
  double? _progressValue;
  List<List<PhotoHash>> _groups = [];
  final Set<String> _selected = {};
  final Set<String> _deselectedByUser = {};
  int _scanned = 0;
  DateTime _lastGroupUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  /// Re-cluster what we have so far and show it — results stream in
  /// while the scan continues (his request 2026-12-12).
  Future<void> _publishGroups(List<PhotoHash> photos,
      {bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastGroupUpdate) <
            const Duration(milliseconds: 1500)) {
      return;
    }
    _lastGroupUpdate = now;
    final groups = await compute(clusterSimilar, List.of(photos));
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _scanned = photos.length;
      _selected.clear();
      for (final g in groups) {
        for (final p in g.skip(1)) {
          if (!_deselectedByUser.contains(p.path)) _selected.add(p.path);
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scan();
  }

  @override
  void dispose() {
    _cancelled = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Battery guard: stop hashing when the app leaves the foreground.
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        _scanning) {
      _cancelled = true;
      if (mounted) {
        setState(() {
          _scanning = false;
          _pausedByBackground = true;
        });
      }
    }
  }

  Future<File?> _hashCacheFile() async {
    final dir = await Native.appDir();
    return dir == null ? null : File('$dir/photo_hashes.json');
  }

  Future<void> _scan() async {
    _cancelled = false;
    if (mounted) {
      setState(() {
        _scanning = true;
        _pausedByBackground = false;
      });
    }
    await SearchIndex.ensure();
    var waits = 0;
    while (!SearchIndex.hasIndex && waits < 60) {
      await Future.delayed(const Duration(milliseconds: 500));
      waits++;
    }
    final images = SearchIndex.entries
        .where((e) =>
            !e.isDir &&
            isImage(e.path) &&
            e.size > 20 * 1024 &&
            !e.path.startsWith(kTrashDir))
        .toList();

    // Persistent hash cache: repeat scans only hash new/changed photos.
    final cache = <String, Map<String, dynamic>>{};
    try {
      final f = await _hashCacheFile();
      if (f != null && await f.exists()) {
        final decoded = jsonDecode(await f.readAsString());
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v is Map) cache[k as String] = Map<String, dynamic>.from(v);
          });
        }
      }
    } catch (_) {}

    final photos = <PhotoHash>[];
    final toHash = <Entry>[];
    for (final e in images) {
      final hit = cache[e.path];
      if (hit != null &&
          hit['size'] == e.size &&
          hit['modified'] == e.modified &&
          hit['hash'] is int) {
        photos.add(PhotoHash(
          path: e.path,
          size: e.size,
          modified: e.modified,
          hash: hit['hash'] as int,
          width: (hit['width'] as num?)?.toInt() ?? 0,
          height: (hit['height'] as num?)?.toInt() ?? 0,
        ));
      } else {
        toHash.add(e);
      }
    }
    final cachedCount = photos.length;
    if (mounted) {
      setState(() {
        _progress = toHash.isEmpty
            ? 'All $cachedCount photos from cache — grouping…'
            : '$cachedCount from cache · hashing ${toHash.length} new photos…';
        _progressValue = toHash.isEmpty ? null : 0;
      });
    }

    if (photos.isNotEmpty) {
      await _publishGroups(photos, force: true);
    }

    const chunk = 300;
    for (var i = 0; i < toHash.length; i += chunk) {
      if (_cancelled) break;
      final slice = toHash.skip(i).take(chunk).toList();
      try {
        final hashes =
            await Native.hashImages([for (final e in slice) e.path]);
        for (var j = 0; j < slice.length && j < hashes.length; j++) {
          final hash = hashes[j]['hash'];
          if (hash is int) {
            final width = (hashes[j]['width'] as num?)?.toInt() ?? 0;
            final height = (hashes[j]['height'] as num?)?.toInt() ?? 0;
            photos.add(PhotoHash(
              path: slice[j].path,
              size: slice[j].size,
              modified: slice[j].modified,
              hash: hash,
              width: width,
              height: height,
            ));
            cache[slice[j].path] = {
              'size': slice[j].size,
              'modified': slice[j].modified,
              'hash': hash,
              'width': width,
              'height': height,
            };
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _progress =
            'Hashing new photos… ${math.min(i + chunk, toHash.length)} of ${toHash.length}'
            '${cachedCount > 0 ? ' ($cachedCount from cache)' : ''}';
        _progressValue =
            toHash.isEmpty ? null : (i + chunk) / toHash.length;
      });
      await _publishGroups(photos);
    }

    // Save cache, dropping entries for photos that no longer exist.
    try {
      final livePaths = {for (final e in images) e.path};
      cache.removeWhere((path, _) => !livePaths.contains(path));
      final f = await _hashCacheFile();
      if (f != null) await f.writeAsString(jsonEncode(cache));
    } catch (_) {}

    await _publishGroups(photos, force: true);
    if (!mounted) return;
    if (!_cancelled) setState(() => _scanning = false);
  }

  int get _selectedSize {
    var sum = 0;
    for (final g in _groups) {
      for (final p in g) {
        if (_selected.contains(p.path)) sum += p.size;
      }
    }
    return sum;
  }

  void _toggle(PhotoHash photo, List<PhotoHash> group) {
    setState(() {
      if (_selected.contains(photo.path)) {
        _selected.remove(photo.path);
        _deselectedByUser.add(photo.path);
      } else {
        // Keep-one guard: never select every photo in a group.
        final selectedInGroup =
            group.where((p) => _selected.contains(p.path)).length;
        if (selectedInGroup >= group.length - 1) {
          snack(context, 'Keep at least one photo from each group.');
          return;
        }
        _selected.add(photo.path);
        _deselectedByUser.remove(photo.path);
      }
    });
  }

  Future<void> _deleteSelected() async {
    final targets = <PhotoHash>[];
    for (final g in _groups) {
      for (final p in g) {
        if (_selected.contains(p.path)) targets.add(p);
      }
    }
    if (targets.isEmpty) return;
    var done = 0;
    for (final p in targets) {
      try {
        await moveToTrash(Entry(p.path, false, p.size, p.modified));
        done++;
      } catch (_) {}
    }
    if (!mounted) return;
    snack(context,
        'Moved $done photo${done == 1 ? '' : 's'} to trash · frees ${fmtSize(_selectedSize)}');
    SearchIndex.markDirty();
    setState(() {
      _groups = [
        for (final g in _groups)
          g.where((p) => !_selected.contains(p.path)).toList()
      ].where((g) => g.length >= 2).toList();
      _selected.clear();
      for (final g in _groups) {
        for (final p in g.skip(1)) {
          _selected.add(p.path);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Similar photos')),
      body: _scanning && _groups.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                        color: kAccent, value: _progressValue),
                    const SizedBox(height: 18),
                    Text(_progress,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: kMuted)),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                if (_pausedByBackground)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Scan paused to save battery. '
                            'Progress is saved — resume anytime.',
                            style: TextStyle(color: kMuted),
                          ),
                        ),
                        FilledButton(
                          onPressed: _scan,
                          child: const Text('Resume'),
                        ),
                      ],
                    ),
                  ),
                if (_scanning)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: kAccent),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '$_progress · ${_groups.length} groups so far',
                                style: const TextStyle(color: kMuted),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: _progressValue,
                          color: kAccent,
                          backgroundColor: kSurface,
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _groups.isEmpty
                          ? 'No similar photos found in $_scanned photos. '
                              'Your library is clean.'
                          : '${_groups.length} groups from $_scanned photos'
                              '${_scanning ? ' so far' : ''}. '
                              'Best copy is marked Keep — the rest are '
                              'pre-selected for trash.',
                      style: const TextStyle(color: kMuted, height: 1.4),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    itemCount: _groups.length,
                    itemBuilder: (_, i) => _groupCard(_groups[i]),
                  ),
                ),
                if (_groups.isNotEmpty)
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: kAccent,
                          foregroundColor: const Color(0xFF04241E),
                          minimumSize: const Size.fromHeight(52),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: Text(_scanning
                            ? 'Scanning… results keep coming'
                            : _selected.isEmpty
                                ? 'Select photos to delete'
                                : 'Move ${_selected.length} to trash · frees ${fmtSize(_selectedSize)}'),
                        onPressed: (_scanning || _selected.isEmpty)
                            ? null
                            : _deleteSelected,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _groupCard(List<PhotoHash> group) {
    final waste = group.skip(1).fold(0, (sum, p) => sum + p.size);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${group.length} similar · up to ${fmtSize(waste)} to free',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < group.length; i++)
                _photoTile(group[i], group, isBest: i == 0),
            ],
          ),
        ],
      ),
    );
  }

  Widget _photoTile(PhotoHash photo, List<PhotoHash> group,
      {required bool isBest}) {
    final selected = _selected.contains(photo.path);
    return GestureDetector(
      onTap: () => _toggle(photo, group),
      onLongPress: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ImageViewerScreen(
          path: photo.path,
          siblings: [for (final p in group) p.path],
        ),
      )),
      child: SizedBox(
        width: 104,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    File(photo.path),
                    width: 104,
                    height: 104,
                    fit: BoxFit.cover,
                    cacheWidth: 208,
                    errorBuilder: (_, __, ___) => Container(
                      width: 104,
                      height: 104,
                      color: kSurface,
                      child: const Icon(Icons.broken_image_rounded,
                          color: kMuted),
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    decoration: BoxDecoration(
                      color: selected
                          ? kDanger
                          : Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      selected
                          ? Icons.delete_rounded
                          : Icons.check_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
                if (isBest)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: kAccent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('Keep',
                          style: TextStyle(
                              color: Color(0xFF04241E),
                              fontSize: 11,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '${photo.width}×${photo.height} · ${fmtSize(photo.size)}',
              style: const TextStyle(color: kMuted, fontSize: 11),
            ),
            Text(
              baseName(photo.path),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
