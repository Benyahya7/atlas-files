import 'package:atlas_files/similar.dart';
import 'package:flutter_test/flutter_test.dart';

PhotoHash p(String path, int hash, {int size = 1000, int w = 100, int h = 100}) =>
    PhotoHash(path: path, size: size, modified: 0, hash: hash, width: w, height: h);

void main() {
  test('hamming distance', () {
    expect(hammingDistance(0, 0), 0);
    expect(hammingDistance(0, 0xFF), 8);
    expect(hammingDistance(-1, 0), 64);
  });

  test('clusters near-duplicates, best first, singles excluded', () {
    const base = 0x1234567890ABCDEF;
    final groups = clusterSimilar([
      p('/a.jpg', base, size: 500, w: 100, h: 100),
      p('/b.jpg', base ^ 0x3, size: 900, w: 200, h: 200), // 2 bits diff, bigger
      p('/c.jpg', base ^ 0x1C, size: 400), // 3 bits diff
      p('/lonely.jpg', 0x0F0F0F0F0F0F0F0F),
      p('/x.jpg', 0x5555555555555555, size: 100),
      p('/y.jpg', 0x5555555555555555 ^ 0x40, size: 200),
    ]);
    expect(groups.length, 2);
    expect(groups[0].length, 3);
    expect(groups[0].first.path, '/b.jpg'); // most pixels = keep
    expect(groups[1].length, 2);
  });

  test('10k photos cluster fast', () {
    final photos = [
      for (var i = 0; i < 10000; i++)
        p('/p$i.jpg', (i * 2654435761) & 0xFFFFFFFFFFFFFFFF),
    ];
    final sw = Stopwatch()..start();
    clusterSimilar(photos);
    sw.stop();
    // ignore: avoid_print
    print('cluster 10k: ${sw.elapsedMilliseconds}ms');
    expect(sw.elapsedMilliseconds, lessThan(3000));
  });
}
