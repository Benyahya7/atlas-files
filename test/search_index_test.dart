import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('search index filter: relevance and root scope, 50k entries fast', () {
    final index = <Entry>[
      for (var i = 0; i < 50000; i++)
        Entry('/storage/emulated/0/Download/file_$i.pdf', false, 100, 0),
      Entry('/storage/emulated/0/Download/report.pdf', false, 100, 0),
      Entry('/storage/emulated/0/Download/my_report_v2.pdf', false, 100, 0),
      Entry('/storage/emulated/0/Pictures/report.png', false, 100, 0),
    ];
    final sw = Stopwatch()..start();
    final results =
        searchIndexFilter(index, 'report', '/storage/emulated/0/Download');
    sw.stop();
    expect(results.first.name, 'report.pdf');
    expect(results.length, 2);
    // ignore: avoid_print
    print('filter 50k entries: ${sw.elapsedMilliseconds}ms');
    expect(sw.elapsedMilliseconds, lessThan(500));
  });
}
