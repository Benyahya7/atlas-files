// Similar-photo clustering by 64-bit dHash fingerprint (v2.0).
class PhotoHash {
  final String path;
  final int size;
  final int modified;
  final int hash;
  final int width;
  final int height;
  const PhotoHash({
    required this.path,
    required this.size,
    required this.modified,
    required this.hash,
    required this.width,
    required this.height,
  });
  int get pixels => width * height;
}

int hammingDistance(int a, int b) {
  var x = a ^ b;
  var count = 0;
  while (x != 0) {
    count += x & 1;
    x = (x >> 1) & 0x7FFFFFFFFFFFFFFF;
  }
  return count;
}

/// Groups photos whose fingerprints differ by at most [threshold] bits.
/// Banding keeps it fast: with 8 bands, any pair within distance 7 shares
/// at least one identical band, so only band-mates need comparing.
List<List<PhotoHash>> clusterSimilar(List<PhotoHash> photos,
    {int threshold = 7}) {
  final n = photos.length;
  final parent = List.generate(n, (i) => i);
  int find(int i) {
    while (parent[i] != i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  void union(int a, int b) {
    final ra = find(a), rb = find(b);
    if (ra != rb) parent[rb] = ra;
  }

  const bands = 8;
  const bandBits = 64 ~/ bands;
  final buckets = <int, List<int>>{};
  for (var i = 0; i < n; i++) {
    for (var band = 0; band < bands; band++) {
      final key =
          (band << 56) | ((photos[i].hash >> (band * bandBits)) & 0xFF);
      buckets.putIfAbsent(key, () => []).add(i);
    }
  }
  final compared = <int>{};
  for (final bucket in buckets.values) {
    if (bucket.length < 2 || bucket.length > 2000) continue;
    for (var a = 0; a < bucket.length; a++) {
      for (var b = a + 1; b < bucket.length; b++) {
        final i = bucket[a], j = bucket[b];
        final pairKey = i < j ? i * 100000000 + j : j * 100000000 + i;
        if (!compared.add(pairKey)) continue;
        if (hammingDistance(photos[i].hash, photos[j].hash) <= threshold) {
          union(i, j);
        }
      }
    }
  }

  final groups = <int, List<PhotoHash>>{};
  for (var i = 0; i < n; i++) {
    groups.putIfAbsent(find(i), () => []).add(photos[i]);
  }
  final result = groups.values.where((g) => g.length >= 2).toList();
  for (final g in result) {
    // Best first: most pixels, then largest file.
    g.sort((a, b) {
      final byPixels = b.pixels.compareTo(a.pixels);
      return byPixels != 0 ? byPixels : b.size.compareTo(a.size);
    });
  }
  result.sort((a, b) {
    int waste(List<PhotoHash> g) =>
        g.skip(1).fold(0, (sum, p) => sum + p.size);
    return waste(b).compareTo(waste(a));
  });
  return result;
}
