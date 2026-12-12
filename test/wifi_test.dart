import 'dart:convert';
import 'dart:io';

import 'package:atlas_files/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wifi transfer server end to end', () async {
    final tmp = await Directory.systemTemp.createTemp('atlas_wifi_test');
    addTearDown(() => tmp.delete(recursive: true));
    Directory('${tmp.path}/Download').createSync();
    File('${tmp.path}/Download/hello.txt')
        .writeAsStringSync('hello from phone');

    final events = <String>[];
    final server = WifiTransferServer(
      rootDir: tmp.path,
      pin: '1234',
      onEvent: events.add,
    );
    final port = await server.start(preferredPort: 0);
    addTearDown(server.stop);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final base = 'http://127.0.0.1:$port';

    Future<(int, String)> get(String path) async {
      final req = await client.getUrl(Uri.parse('$base$path'));
      final res = await req.close();
      return (res.statusCode, await res.transform(utf8.decoder).join());
    }

    // HTML page loads without PIN (it asks for it)
    final (htmlStatus, html) = await get('/');
    expect(htmlStatus, 200);
    expect(html, contains('Atlas Files'));

    // API requires PIN
    final (noPinStatus, _) = await get('/api/list');
    expect(noPinStatus, 401);
    final (wrongPinStatus, _) = await get('/api/list?pin=9999');
    expect(wrongPinStatus, 401);

    // List root
    final (listStatus, listBody) = await get('/api/list?pin=1234');
    expect(listStatus, 200);
    final list = jsonDecode(listBody) as Map<String, dynamic>;
    final names =
        (list['entries'] as List).map((e) => (e as Map)['name']).toList();
    expect(names, contains('Download'));

    // Download
    final (dlStatus, dlBody) = await get(
        '/download?pin=1234&path=${Uri.encodeComponent('${tmp.path}/Download/hello.txt')}');
    expect(dlStatus, 200);
    expect(dlBody, 'hello from phone');

    // Upload (raw body), then upload same name again -> unique name
    Future<String> upload(String name, String content) async {
      final req = await client.postUrl(Uri.parse(
          '$base/upload?pin=1234&dir=${Uri.encodeComponent('${tmp.path}/Download')}&name=${Uri.encodeComponent(name)}'));
      req.write(content);
      final res = await req.close();
      expect(res.statusCode, 200);
      return await res.transform(utf8.decoder).join();
    }

    final up1 = jsonDecode(await upload('from-laptop.txt', 'laptop data'));
    expect(File(up1['path'] as String).readAsStringSync(), 'laptop data');
    final up2 = jsonDecode(await upload('from-laptop.txt', 'second'));
    expect(up2['path'], contains('from-laptop (1).txt'));

    // Mkdir
    final mkdirReq = await client.postUrl(Uri.parse(
        '$base/mkdir?pin=1234&path=${Uri.encodeComponent('${tmp.path}/NewFolder')}'));
    final mkdirRes = await mkdirReq.close();
    expect(mkdirRes.statusCode, 200);
    await mkdirRes.drain<void>();
    expect(Directory('${tmp.path}/NewFolder').existsSync(), true);

    // Path traversal is blocked
    final (travStatus, _) = await get(
        '/api/list?pin=1234&path=${Uri.encodeComponent('/etc')}');
    expect(travStatus, 403);
    final (trav2Status, _) = await get(
        '/download?pin=1234&path=${Uri.encodeComponent('${tmp.path}/../secret')}');
    expect(trav2Status, 403);

    // Preview inline + range (video seeking)
    final helloPath = Uri.encodeComponent('${tmp.path}/Download/hello.txt');
    final (prevStatus, prevBody) = await get('/preview?pin=1234&path=$helloPath');
    expect(prevStatus, 200);
    expect(prevBody, 'hello from phone');
    final rangeReq = await client
        .getUrl(Uri.parse('$base/preview?pin=1234&path=$helloPath'));
    rangeReq.headers.set(HttpHeaders.rangeHeader, 'bytes=6-9');
    final rangeRes = await rangeReq.close();
    expect(rangeRes.statusCode, 206);
    expect(await rangeRes.transform(utf8.decoder).join(), 'from');

    // Search across folders
    final (searchStatus, searchBody) =
        await get('/api/search?pin=1234&q=hello');
    expect(searchStatus, 200);
    final found = (jsonDecode(searchBody)['entries'] as List)
        .map((e) => (e as Map)['name'])
        .toList();
    expect(found, contains('hello.txt'));

    // Thumbnail for non-image is a clean 404, page has new UI
    final (thumbStatus, _) = await get('/thumb?pin=1234&path=$helloPath');
    expect(thumbStatus, 404);
    expect(html, contains('Search all files'));
    expect(html, contains('lightbox'));

    expect(events.any((e) => e.contains('Received')), true);
    expect(events.any((e) => e.contains('Downloaded')), true);
  });
}
