import 'package:atlas_files/documents.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('docx: heading, bold run, table', () {
    final doc = parseDocumentSync('test/fixtures/sample.docx');
    expect(doc.kind, 'text');
    expect(doc.blocks[0].kind, 'heading');
    expect(doc.blocks[0].text, 'Quarterly Report');
    expect(doc.blocks[1].text, 'Sales grew 25 percent this year.');
    expect(doc.blocks[1].spans[1].bold, isTrue);
    expect(doc.blocks[2].kind, 'table');
    expect(doc.blocks[2].rows[1], ['Boston', '1200']);
  });

  test('xlsx: shared strings, numbers, formula cached value, gaps', () {
    final doc = parseDocumentSync('test/fixtures/sample.xlsx');
    expect(doc.kind, 'sheets');
    expect(doc.sheets[0].name, 'Budget');
    expect(doc.sheets[0].rows[0], ['Item', 'Cost']);
    expect(doc.sheets[0].rows[1], ['Rent', '1500']);
    expect(doc.sheets[0].rows[2], ['Total', '', '1500']);
  });

  test('pptx: slides in order with titles', () {
    final doc = parseDocumentSync('test/fixtures/sample.pptx');
    expect(doc.kind, 'slides');
    expect(doc.slides.length, 2);
    expect(doc.slides[0][0].text, 'Atlas Files');
    expect(doc.slides[0][1].text, 'Fast and offline');
    expect(doc.slides[1][0].text, 'Thank you');
  });

  test('odt: heading and paragraph', () {
    final doc = parseDocumentSync('test/fixtures/sample.odt');
    expect(doc.blocks[0].kind, 'heading');
    expect(doc.blocks[0].text, 'Hello ODT');
    expect(doc.blocks[1].text, 'First paragraph here.');
  });

  test('csv: quoted commas', () {
    final doc = parseDocumentSync('test/fixtures/sample.csv');
    expect(doc.sheets[0].rows[1], ['Smith, John', 'Boston']);
  });
}
