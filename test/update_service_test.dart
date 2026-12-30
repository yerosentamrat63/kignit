import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/l10n/app_strings.dart';
import 'package:kignit/services/update_service.dart';
import 'package:kignit/theme/kignit_theme.dart';
import 'package:kignit/widgets/update_banner.dart';

const _app = InstalledAppInfo(
  versionName: '1.1.0',
  abis: ['arm64-v8a', 'armeabi-v7a'],
  updateDir: '/cache/updates',
);

final _newer = AppUpdate(
  version: '1.2.0',
  apkUrl: Uri.parse('https://example.test/k.apk'),
  sizeBytes: 100,
);

class _FakeBackend implements UpdateBackend {
  AppUpdate? update = _newer;
  bool offline = false;
  InstallResult installResult = InstallResult.started;
  Completer<void>? downloadGate;
  bool failInstall = false;
  int fetches = 0, downloads = 0, installs = 0, clears = 0;

  @override
  Future<InstalledAppInfo> appInfo() async => _app;

  @override
  Future<AppUpdate?> findUpdate(app) async {
    fetches++;
    if (offline) throw Exception('offline');
    return update;
  }

  @override
  Future<String> download(update, dir, onProgress) async {
    downloads++;
    onProgress(0.5);
    await downloadGate?.future;
    return '$dir/k.apk';
  }

  @override
  Future<InstallResult> install(apkPath) async {
    installs++;
    if (failInstall) throw Exception('Install failed');
    return installResult;
  }

  @override
  Future<void> clearDownloads(dir) async => clears++;
}

void main() {
  test('compares versions by number, not text', () {
    expect(isNewerVersion('v1.10.0', '1.9.0'), isTrue);
    expect(isNewerVersion('v1.1.1', '1.1.0'), isTrue);
    expect(isNewerVersion('v1.1', '1.1.0'), isFalse);
    expect(isNewerVersion('v1.0.0', '1.1.0'), isFalse);
    expect(isNewerVersion('nightly', '1.1.0'), isFalse);
  });

  test('stays quiet when up to date, and retries after being offline', () async {
    final backend = _FakeBackend()
      ..offline = true
      ..update = null;
    final c = UpdateController(backend);
    await c.check();
    expect(c.visible, isFalse);

    backend.offline = false;
    await c.onResumed();
    expect(backend.fetches, 2);
    expect(c.visible, isFalse);
    expect(backend.clears, 1);

    await c.onResumed(); // within the hour
    expect(backend.fetches, 2);
  });

  test('after granting permission, installs without downloading again', () async {
    final backend = _FakeBackend()
      ..installResult = InstallResult.needsPermission;
    final c = UpdateController(backend);
    await c.check();
    await c.start();
    expect(c.stage, UpdateStage.needsPermission);
    await c.onResumed();
    expect(c.stage, UpdateStage.ready);
    backend.installResult = InstallResult.started;
    await c.start();
    expect((backend.downloads, backend.installs), (1, 2));
  });

  test('a bad download is discarded and fetched again on retry', () async {
    final backend = _FakeBackend()..failInstall = true;
    final c = UpdateController(backend);
    await c.check();
    await c.start();
    expect(c.stage, UpdateStage.failed);
    expect(backend.clears, 1);
    backend.failInstall = false;
    await c.start();
    expect(backend.downloads, 2);
    expect(c.stage, UpdateStage.ready);
  });

  testWidgets('banner shows the update, progress, and can be dismissed',
      (tester) async {
    for (final amharic in [false, true]) {
      final s = AppStrings.of(amharic);
      final backend = _FakeBackend()..downloadGate = Completer<void>();
      final c = UpdateController(backend);
      await tester.pumpWidget(MaterialApp(
        theme: KignitTheme.buildTheme(KignitColors.light),
        home: Scaffold(body: UpdateBanner(controller: c, strings: s)),
      ));
      expect(find.text(s.updateBtn), findsNothing);

      await c.check();
      await tester.pump();
      expect(find.text(s.updateAvailableTitle('1.2.0')), findsOneWidget);

      await tester.tap(find.text(s.updateBtn));
      await tester.pump();
      expect(find.text(s.updateDownloading(50)), findsOneWidget);

      backend.downloadGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text(s.updateInstallBtn), findsOneWidget);

      await tester.tap(find.text(s.updateLaterBtn));
      await tester.pump();
      expect(find.text(s.updateInstallBtn), findsNothing);
    }
  });
}
