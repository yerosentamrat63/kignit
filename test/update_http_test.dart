import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/services/update_service.dart';

/// Runs the real HTTP code against a local server that behaves like GitHub's
/// release pages.
void main() {
  late HttpServer server;
  late Directory dir;
  late PlatformUpdateBackend backend;
  var tag = 'v1.2.0';
  var files = <String, List<int>>{};
  int? forcedStatus;

  const app = InstalledAppInfo(
    versionName: '1.1.0',
    abis: ['arm64-v8a', 'armeabi-v7a'],
    updateDir: '',
  );

  setUp(() async {
    tag = 'v1.2.0';
    files = {};
    forcedStatus = null;
    dir = await Directory.systemTemp.createTemp('kignit_update');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = 'http://127.0.0.1:${server.port}/releases';
    backend = PlatformUpdateBackend(releasesUrl: base);
    server.listen((req) async {
      final res = req.response;
      final path = req.uri.path;
      final body = files[req.uri.pathSegments.last];
      if (forcedStatus != null) {
        res.statusCode = forcedStatus!;
      } else if (path == '/releases/latest') {
        res.statusCode = HttpStatus.found;
        res.headers.set('location', tag.isEmpty ? base : '$base/tag/$tag');
      } else if (body == null) {
        res.statusCode = HttpStatus.notFound;
      } else if (path.startsWith('/releases/download/')) {
        res.statusCode = HttpStatus.found;
        res.headers.set('location', '/cdn/${req.uri.pathSegments.last}');
      } else {
        res.contentLength = body.length;
        if (req.method == 'GET') res.add(body);
      }
      await res.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('finds this phone\'s APK and downloads it through the redirect', () async {
    final apk = List<int>.generate(200000, (i) => i % 251);
    files = {
      'Kignit-v1.2.0-universal.apk': [1],
      'Kignit-v1.2.0-arm64-v8a.apk': apk,
    };
    final update = (await backend.findUpdate(app))!;
    expect(update.version, '1.2.0');
    expect(update.apkUrl.path, endsWith('Kignit-v1.2.0-arm64-v8a.apk'));
    expect(update.sizeBytes, apk.length);

    final progress = <double>[];
    final path = await backend.download(update, dir.path, progress.add);
    expect(await File(path).readAsBytes(), apk);
    expect(progress.last, 1.0);
  });

  test('falls back to universal, and offers nothing without a usable APK', () async {
    files = {'Kignit-v1.2.0-universal.apk': [1, 2]};
    expect((await backend.findUpdate(app))!.apkUrl.path, contains('universal'));
    files = {};
    expect(await backend.findUpdate(app), isNull);
  });

  test('offers nothing for the same version or when no release exists', () async {
    files = {'Kignit-v1.1.0-arm64-v8a.apk': [1]};
    tag = 'v1.1.0';
    expect(await backend.findUpdate(app), isNull);
    tag = '';
    expect(await backend.findUpdate(app), isNull);
  });

  test('server errors throw so the check is retried later', () async {
    forcedStatus = 429;
    await expectLater(backend.findUpdate(app), throwsA(isA<HttpException>()));
  });

  test('a cut-off download never becomes an installable file', () async {
    files = {'Kignit-v1.2.0-arm64-v8a.apk': [1, 2, 3]};
    final update = (await backend.findUpdate(app))!;
    files = {'Kignit-v1.2.0-arm64-v8a.apk': [1]};
    await expectLater(
        backend.download(update, dir.path, (_) {}), throwsA(isA<HttpException>()));
    expect(File('${dir.path}/kignit-1.2.0.apk').existsSync(), isFalse);
  });
}
