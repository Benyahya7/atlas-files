// Document parsers for Atlas Files: DOCX, XLSX, PPTX, ODF, CSV, RTF, EPUB.
// Office Open XML and ODF are ZIP + XML, parsed here with a small XML parser.
// No third-party packages.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

class DocSpan {
  final String text;
  final bool bold;
  final bool italic;
  const DocSpan(this.text, {this.bold = false, this.italic = false});
}

class DocBlock {
  final String kind; // heading | para | table | slideTitle
  final int level;
  final List<DocSpan> spans;
  final List<List<String>> rows;
  const DocBlock(this.kind,
      {this.level = 0, this.spans = const [], this.rows = const []});
  String get text => spans.map((s) => s.text).join();
}

class DocSheet {
  final String name;
  final List<List<String>> rows;
  const DocSheet(this.name, this.rows);
}

class DocContent {
  final String kind; // text | sheets | slides
  final List<DocBlock> blocks;
  final List<DocSheet> sheets;
  final List<List<DocBlock>> slides;
  final String? note;
  const DocContent(this.kind,
      {this.blocks = const [],
      this.sheets = const [],
      this.slides = const [],
      this.note});
}

const documentViewerExts = {
  'docx', 'xlsx', 'pptx', 'odt', 'ods', 'odp', 'csv', 'tsv', 'rtf', 'epub'
};

String _ext(String path) {
  final name = path.split('/').last;
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// Top-level so it can run in an isolate via compute().
DocContent parseDocumentSync(String path) {
  final ext = _ext(path);
  switch (ext) {
    case 'docx':
      return _parseDocx(_zipEntries(path));
    case 'xlsx':
      return _parseXlsx(_zipEntries(path));
    case 'pptx':
      return _parsePptx(_zipEntries(path));
    case 'odt':
    case 'odp':
      return _parseOdfText(_zipEntries(path));
    case 'ods':
      return _parseOds(_zipEntries(path));
    case 'epub':
      return _parseEpub(_zipEntries(path));
    case 'csv':
      return _parseCsv(File(path).readAsStringSync(), ',');
    case 'tsv':
      return _parseCsv(File(path).readAsStringSync(), '\t');
    case 'rtf':
      return _parseRtf(File(path).readAsStringSync());
    default:
      throw 'Unsupported document type .$ext';
  }
}

// ---------------------------------------------------------------------------
// ZIP reader (store + deflate)
// ---------------------------------------------------------------------------
Map<String, Uint8List> _zipEntries(String path) {
  final bytes = File(path).readAsBytesSync();
  final bd = ByteData.sublistView(bytes);
  var eocd = -1;
  final minPos = math.max(0, bytes.length - 22 - 65536);
  for (var i = bytes.length - 22; i >= minPos; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw 'Not a valid Office document (bad ZIP).';
  final count = bd.getUint16(eocd + 10, Endian.little);
  var pos = bd.getUint32(eocd + 16, Endian.little);
  final entries = <String, Uint8List>{};
  for (var n = 0; n < count; n++) {
    if (bd.getUint32(pos, Endian.little) != 0x02014b50) break;
    final method = bd.getUint16(pos + 10, Endian.little);
    final compSize = bd.getUint32(pos + 20, Endian.little);
    final nameLen = bd.getUint16(pos + 28, Endian.little);
    final extraLen = bd.getUint16(pos + 30, Endian.little);
    final commentLen = bd.getUint16(pos + 32, Endian.little);
    final localOff = bd.getUint32(pos + 42, Endian.little);
    final name = utf8.decode(bytes.sublist(pos + 46, pos + 46 + nameLen),
        allowMalformed: true);
    pos += 46 + nameLen + extraLen + commentLen;
    if (name.endsWith('/')) continue;
    if (bd.getUint32(localOff, Endian.little) != 0x04034b50) continue;
    final lNameLen = bd.getUint16(localOff + 26, Endian.little);
    final lExtraLen = bd.getUint16(localOff + 28, Endian.little);
    final dataStart = localOff + 30 + lNameLen + lExtraLen;
    final comp = bytes.sublist(dataStart, dataStart + compSize);
    if (method == 0) {
      entries[name] = Uint8List.fromList(comp);
    } else if (method == 8) {
      entries[name] =
          Uint8List.fromList(ZLibDecoder(raw: true).convert(comp));
    }
  }
  return entries;
}

String _xmlText(Map<String, Uint8List> entries, String name) {
  final data = entries[name];
  if (data == null) throw 'Missing $name inside the document.';
  return utf8.decode(data, allowMalformed: true);
}

// ---------------------------------------------------------------------------
// Minimal XML parser
// ---------------------------------------------------------------------------
class XmlNode {
  final String tag;
  final Map<String, String> attrs;
  final List<XmlNode> children = [];
  final StringBuffer _text = StringBuffer();
  XmlNode(this.tag, this.attrs);
  String get text => _text.toString();
  String get local => tag.contains(':') ? tag.split(':').last : tag;
  Iterable<XmlNode> findAll(String localName) sync* {
    for (final c in children) {
      if (c.local == localName) yield c;
      yield* c.findAll(localName);
    }
  }

  XmlNode? first(String localName) {
    for (final c in children) {
      if (c.local == localName) return c;
    }
    return null;
  }

  String deepText(String localName) {
    final buf = StringBuffer();
    final stack = <XmlNode>[...children.reversed];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (node.local == localName) buf.write(node.text);
      for (var i = node.children.length - 1; i >= 0; i--) {
        stack.add(node.children[i]);
      }
    }
    return buf.toString();
  }
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
    .replaceAllMapped(RegExp(r'&#(\d+);'),
        (m) => String.fromCharCode(int.parse(m.group(1)!)))
    .replaceAll('&amp;', '&');

final _attrDouble = RegExp(r'([\w:.-]+)\s*=\s*"([^"]*)"');
final _attrSingle = RegExp(r"([\w:.-]+)\s*=\s*'([^']*)'");

XmlNode parseXml(String xml) {
  final root = XmlNode('#root', {});
  final stack = <XmlNode>[root];
  var i = 0;
  while (i < xml.length) {
    final lt = xml.indexOf('<', i);
    if (lt < 0) {
      stack.last._text.write(_unescape(xml.substring(i)));
      break;
    }
    if (lt > i) stack.last._text.write(_unescape(xml.substring(i, lt)));
    if (xml.startsWith('<!--', lt)) {
      final end = xml.indexOf('-->', lt);
      i = end < 0 ? xml.length : end + 3;
      continue;
    }
    if (xml.startsWith('<![CDATA[', lt)) {
      final end = xml.indexOf(']]>', lt);
      if (end > lt) stack.last._text.write(xml.substring(lt + 9, end));
      i = end < 0 ? xml.length : end + 3;
      continue;
    }
    final gt = xml.indexOf('>', lt);
    if (gt < 0) break;
    var inside = xml.substring(lt + 1, gt).trim();
    i = gt + 1;
    if (inside.startsWith('?') || inside.startsWith('!')) continue;
    if (inside.startsWith('/')) {
      if (stack.length > 1) stack.removeLast();
      continue;
    }
    final selfClose = inside.endsWith('/');
    if (selfClose) inside = inside.substring(0, inside.length - 1).trim();
    final space = inside.indexOf(RegExp(r'\s'));
    final tag = space < 0 ? inside : inside.substring(0, space);
    final attrs = <String, String>{};
    if (space >= 0) {
      for (final m in _attrDouble.allMatches(inside.substring(space))) {
        attrs[m.group(1)!] = _unescape(m.group(2)!);
      }
      for (final m in _attrSingle.allMatches(inside.substring(space))) {
        attrs.putIfAbsent(m.group(1)!, () => _unescape(m.group(2)!));
      }
    }
    final node = XmlNode(tag, attrs);
    stack.last.children.add(node);
    if (!selfClose) stack.add(node);
  }
  return root;
}

// ---------------------------------------------------------------------------
// DOCX
// ---------------------------------------------------------------------------
DocBlock _docxPara(XmlNode p) {
  var style = '';
  final pPr = p.first('pPr');
  if (pPr != null) {
    style = pPr.first('pStyle')?.attrs['w:val'] ?? '';
  }
  final spans = <DocSpan>[];
  for (final r in p.children.where((c) => c.local == 'r')) {
    final rPr = r.first('rPr');
    final bold = rPr?.first('b') != null &&
        (rPr!.first('b')!.attrs['w:val'] != 'false');
    final italic = rPr?.first('i') != null &&
        (rPr!.first('i')!.attrs['w:val'] != 'false');
    final buf = StringBuffer();
    for (final c in r.children) {
      if (c.local == 't') buf.write(c.text);
      if (c.local == 'tab') buf.write('\t');
      if (c.local == 'br') buf.write('\n');
    }
    if (buf.isNotEmpty) {
      spans.add(DocSpan(buf.toString(), bold: bold, italic: italic));
    }
  }
  // Hyperlink runs
  for (final h in p.children.where((c) => c.local == 'hyperlink')) {
    final text = h.deepText('t');
    if (text.isNotEmpty) spans.add(DocSpan(text));
  }
  final heading = RegExp(r'Heading\s*([1-6])', caseSensitive: false)
      .firstMatch(style);
  if (heading != null) {
    return DocBlock('heading',
        level: int.parse(heading.group(1)!), spans: spans);
  }
  if (style.toLowerCase() == 'title') {
    return DocBlock('heading', level: 1, spans: spans);
  }
  return DocBlock('para', spans: spans);
}

DocContent _parseDocx(Map<String, Uint8List> entries) {
  final root = parseXml(_xmlText(entries, 'word/document.xml'));
  final body = root.findAll('body').firstOrNull;
  if (body == null) throw 'This Word document has no readable body.';
  final blocks = <DocBlock>[];
  for (final child in body.children) {
    if (child.local == 'p') {
      final block = _docxPara(child);
      if (block.text.trim().isNotEmpty) blocks.add(block);
    } else if (child.local == 'tbl') {
      final rows = <List<String>>[];
      for (final tr in child.children.where((c) => c.local == 'tr')) {
        final row = <String>[];
        for (final tc in tr.children.where((c) => c.local == 'tc')) {
          final cellText = tc
              .children
              .where((c) => c.local == 'p')
              .map((p) => _docxPara(p).text)
              .join('\n')
              .trim();
          row.add(cellText);
        }
        if (row.isNotEmpty) rows.add(row);
      }
      if (rows.isNotEmpty) blocks.add(DocBlock('table', rows: rows));
    }
  }
  if (blocks.isEmpty) throw 'No readable text found in this document.';
  return DocContent('text', blocks: blocks);
}

// ---------------------------------------------------------------------------
// XLSX
// ---------------------------------------------------------------------------
int _colIndex(String ref) {
  var col = 0;
  for (final ch in ref.codeUnits) {
    if (ch >= 65 && ch <= 90) {
      col = col * 26 + (ch - 64);
    } else if (ch >= 97 && ch <= 122) {
      col = col * 26 + (ch - 96);
    } else {
      break;
    }
  }
  return col - 1;
}

DocContent _parseXlsx(Map<String, Uint8List> entries) {
  final shared = <String>[];
  if (entries.containsKey('xl/sharedStrings.xml')) {
    final root = parseXml(_xmlText(entries, 'xl/sharedStrings.xml'));
    for (final si in root.findAll('si')) {
      // Direct <t> children are the common case; fall back to deep search
      // for rich-text runs.
      final direct =
          si.children.where((c) => c.local == 't').map((c) => c.text).join();
      shared.add(direct.isNotEmpty ? direct : si.deepText('t'));
    }
  }
  // Workbook sheets + relationships
  final wb = parseXml(_xmlText(entries, 'xl/workbook.xml'));
  final rels = <String, String>{};
  if (entries.containsKey('xl/_rels/workbook.xml.rels')) {
    final relRoot = parseXml(_xmlText(entries, 'xl/_rels/workbook.xml.rels'));
    for (final rel in relRoot.findAll('Relationship')) {
      final id = rel.attrs['Id'] ?? '';
      var target = rel.attrs['Target'] ?? '';
      if (!target.startsWith('xl/')) target = 'xl/$target';
      rels[id] = target.replaceAll('xl//', 'xl/');
    }
  }
  final sheetNodes = wb.findAll('sheet').toList();
  final sheets = <DocSheet>[];
  for (var s = 0; s < sheetNodes.length; s++) {
    final node = sheetNodes[s];
    final name = node.attrs['name'] ?? 'Sheet ${s + 1}';
    final rid = node.attrs['r:id'] ?? node.attrs['id'] ?? '';
    var target = rels[rid] ?? 'xl/worksheets/sheet${s + 1}.xml';
    if (!entries.containsKey(target)) {
      target = 'xl/worksheets/sheet${s + 1}.xml';
    }
    if (!entries.containsKey(target)) continue;
    final root = parseXml(_xmlText(entries, target));
    final rows = <List<String>>[];
    var truncated = false;
    for (final rowNode in root.findAll('row')) {
      if (rows.length >= 500) {
        truncated = true;
        break;
      }
      final cells = <int, String>{};
      var maxCol = -1;
      for (final c in rowNode.children.where((x) => x.local == 'c')) {
        final ref = c.attrs['r'] ?? '';
        final col = ref.isEmpty ? cells.length : _colIndex(ref);
        if (col < 0 || col >= 50) continue;
        final type = c.attrs['t'] ?? '';
        String value;
        if (type == 's') {
          final idx = int.tryParse(c.first('v')?.text ?? '') ?? -1;
          value = (idx >= 0 && idx < shared.length) ? shared[idx] : '';
        } else if (type == 'inlineStr') {
          value = c.deepText('t');
        } else if (type == 'b') {
          value = (c.first('v')?.text == '1') ? 'TRUE' : 'FALSE';
        } else {
          value = c.first('v')?.text ?? '';
          final num = double.tryParse(value);
          if (num != null && num == num.roundToDouble() &&
              !value.contains('E') && !value.contains('e')) {
            value = num.toInt().toString();
          }
        }
        cells[col] = value;
        if (col > maxCol) maxCol = col;
      }
      rows.add([for (var i = 0; i <= maxCol; i++) cells[i] ?? '']);
    }
    sheets.add(DocSheet(truncated ? '$name (first 500 rows)' : name, rows));
  }
  if (sheets.isEmpty) throw 'No readable sheets in this workbook.';
  return DocContent('sheets', sheets: sheets);
}

// ---------------------------------------------------------------------------
// PPTX
// ---------------------------------------------------------------------------
DocContent _parsePptx(Map<String, Uint8List> entries) {
  final slideNames = entries.keys
      .where((k) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(k))
      .toList()
    ..sort((a, b) {
      int num(String s) =>
          int.parse(RegExp(r'(\d+)').firstMatch(s.split('/').last)!.group(1)!);
      return num(a).compareTo(num(b));
    });
  if (slideNames.isEmpty) throw 'No readable slides in this presentation.';
  final slides = <List<DocBlock>>[];
  for (final name in slideNames) {
    final root = parseXml(_xmlText(entries, name));
    final blocks = <DocBlock>[];
    for (final p in root.findAll('p')) {
      final text = p.deepText('t').trim();
      if (text.isEmpty) continue;
      blocks.add(DocBlock(blocks.isEmpty ? 'slideTitle' : 'para',
          spans: [DocSpan(text)]));
    }
    slides.add(blocks);
  }
  return DocContent('slides', slides: slides);
}

// ---------------------------------------------------------------------------
// ODF (ODT / ODP / ODS)
// ---------------------------------------------------------------------------
DocContent _parseOdfText(Map<String, Uint8List> entries) {
  final root = parseXml(_xmlText(entries, 'content.xml'));
  final blocks = <DocBlock>[];
  void walk(XmlNode node) {
    for (final c in node.children) {
      if (c.local == 'h') {
        final text = c.deepText('span').isNotEmpty
            ? _odfParaText(c)
            : c.text.trim();
        if (text.isNotEmpty) {
          blocks.add(DocBlock('heading',
              level: int.tryParse(c.attrs['text:outline-level'] ?? '1') ?? 1,
              spans: [DocSpan(text)]));
        }
      } else if (c.local == 'p') {
        final text = _odfParaText(c);
        if (text.trim().isNotEmpty) {
          blocks.add(DocBlock('para', spans: [DocSpan(text)]));
        }
      } else if (c.local == 'table') {
        final rows = <List<String>>[];
        for (final tr in c.findAll('table-row')) {
          final row = <String>[];
          for (final tc in tr.children
              .where((x) => x.local == 'table-cell')) {
            row.add(tc
                .findAll('p')
                .map(_odfParaText)
                .join('\n')
                .trim());
          }
          if (row.any((cell) => cell.isNotEmpty)) rows.add(row);
        }
        if (rows.isNotEmpty) blocks.add(DocBlock('table', rows: rows));
      } else {
        walk(c);
      }
    }
  }

  walk(root);
  if (blocks.isEmpty) throw 'No readable text found in this document.';
  return DocContent('text', blocks: blocks);
}

String _odfParaText(XmlNode p) {
  final buf = StringBuffer(p.text);
  for (final c in p.children) {
    if (c.local == 'span' || c.local == 'a') {
      buf.write(c.text);
      buf.write(_odfParaText(c));
    } else if (c.local == 'tab') {
      buf.write('\t');
    } else if (c.local == 'line-break') {
      buf.write('\n');
    } else if (c.local == 's') {
      buf.write(' ');
    }
  }
  return buf.toString();
}

DocContent _parseOds(Map<String, Uint8List> entries) {
  final root = parseXml(_xmlText(entries, 'content.xml'));
  final sheets = <DocSheet>[];
  for (final table in root.findAll('table')) {
    final name = table.attrs['table:name'] ?? 'Sheet ${sheets.length + 1}';
    final rows = <List<String>>[];
    for (final tr in table.children.where((c) => c.local == 'table-row')) {
      if (rows.length >= 500) break;
      final row = <String>[];
      for (final tc in tr.children.where((c) => c.local == 'table-cell')) {
        final repeat =
            int.tryParse(tc.attrs['table:number-columns-repeated'] ?? '1') ??
                1;
        final value = tc.attrs['office:value'] ??
            tc.findAll('p').map(_odfParaText).join(' ').trim();
        for (var i = 0; i < math.min(repeat, 50); i++) {
          row.add(value);
        }
        if (row.length >= 50) break;
      }
      while (row.isNotEmpty && row.last.isEmpty) {
        row.removeLast();
      }
      rows.add(row);
    }
    sheets.add(DocSheet(name, rows));
  }
  if (sheets.isEmpty) throw 'No readable sheets in this workbook.';
  return DocContent('sheets', sheets: sheets);
}

// ---------------------------------------------------------------------------
// EPUB / CSV / RTF
// ---------------------------------------------------------------------------
DocContent _parseEpub(Map<String, Uint8List> entries) {
  final chapters = entries.keys
      .where((k) =>
          k.toLowerCase().endsWith('.xhtml') ||
          k.toLowerCase().endsWith('.html') ||
          k.toLowerCase().endsWith('.htm'))
      .toList()
    ..sort();
  if (chapters.isEmpty) throw 'No readable chapters in this book.';
  final blocks = <DocBlock>[];
  for (final name in chapters) {
    final html = utf8.decode(entries[name]!, allowMalformed: true);
    final root = parseXml(html);
    void walk(XmlNode node) {
      for (final c in node.children) {
        final tag = c.local.toLowerCase();
        if (tag == 'h1' || tag == 'h2' || tag == 'h3') {
          final text = _htmlText(c).trim();
          if (text.isNotEmpty) {
            blocks.add(DocBlock('heading',
                level: int.parse(tag.substring(1)), spans: [DocSpan(text)]));
          }
        } else if (tag == 'p') {
          final text = _htmlText(c).trim();
          if (text.isNotEmpty) {
            blocks.add(DocBlock('para', spans: [DocSpan(text)]));
          }
        } else if (tag != 'head' && tag != 'script' && tag != 'style') {
          walk(c);
        }
      }
    }

    walk(root);
  }
  if (blocks.isEmpty) throw 'No readable text found in this book.';
  return DocContent('text', blocks: blocks);
}

String _htmlText(XmlNode node) {
  final buf = StringBuffer(node.text);
  for (final c in node.children) {
    buf.write(_htmlText(c));
    if (c.local == 'br') buf.write('\n');
  }
  return buf.toString();
}

DocContent _parseCsv(String content, String delimiter) {
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var inQuotes = false;
  final chars = content.codeUnits;
  for (var i = 0; i < chars.length; i++) {
    final ch = String.fromCharCode(chars[i]);
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < chars.length && chars[i + 1] == 34) {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == delimiter) {
      row.add(field.toString());
      field = StringBuffer();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < chars.length && chars[i + 1] == 10) i++;
      row.add(field.toString());
      field = StringBuffer();
      rows.add(row);
      row = [];
      if (rows.length >= 1000) break;
    } else {
      field.write(ch);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  if (rows.isEmpty) throw 'This file is empty.';
  return DocContent('sheets', sheets: [DocSheet('Table', rows)]);
}

DocContent _parseRtf(String content) {
  var text = content;
  // Drop font/color/info tables
  text = text.replaceAll(
      RegExp(r'\{\\(fonttbl|colortbl|stylesheet|info|pict)[^}]*\}'), '');
  text = text.replaceAll(r'\par', '\n\n');
  text = text.replaceAll(r'\line', '\n');
  text = text.replaceAll(r'\tab', '\t');
  text = text.replaceAllMapped(
      RegExp(r"\\'([0-9a-fA-F]{2})"),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
  text = text.replaceAll(RegExp(r'\\[a-zA-Z]+-?\d* ?'), '');
  text = text.replaceAll(RegExp(r'[{}]'), '');
  final blocks = <DocBlock>[];
  for (final para in text.split(RegExp(r'\n\s*\n'))) {
    final clean = para.trim();
    if (clean.isNotEmpty) {
      blocks.add(DocBlock('para', spans: [DocSpan(clean)]));
    }
  }
  if (blocks.isEmpty) throw 'No readable text found in this document.';
  return DocContent('text', blocks: blocks);
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
