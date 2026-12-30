import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Overridable at build time so the update flow can be tested against a local server.
///
/// These are GitHub's normal release pages, not its API: the API allows only 60
/// requests per hour per IP address, which mobile carriers share between users.
const String kReleasesUrl = String.fromEnvironment(
  'KIGNIT_RELEASES_URL',
  defaultValue: 'https://github.com/yerosentamrat63/kignit/releases',
);

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.versionName,
    required this.abis,
    required this.updateDir,
  });

  final String versionName;

  /// CPU types this phone supports, best first (e.g. `arm64-v8a`).
  final List<String> abis;
  final String updateDir;
}

class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.apkUrl,
    required this.sizeBytes,
  });

  final String version;
  final Uri apkUrl;
  final int sizeBytes;
}

List<int>? _parseVersion(String raw) {
  final m = RegExp(r'^v?(\d+(?:\.\d+)*)').firstMatch(raw.trim());
  return m?.group(1)!.split('.').map(int.parse).toList();
}

bool isNewerVersion(String candidate, String installed) {
  final a = _parseVersion(candidate);
  final b = _parseVersion(installed);
  if (a == null || b == null) return false;
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// Reads the version tag from where `releases/latest` redirects to
/// (`.../releases/tag/v1.2.0`), or null when nothing has been published.
String? tagFromReleaseRedirect(String? location) {
  final segments = Uri.tryParse(location ?? '')?.pathSegments ?? const [];
  final i = segments.lastIndexOf('tag');
  return i >= 0 && i + 1 < segments.length ? segments[i + 1] : null;
}

/// Release file names this phone can install, best first.
///
/// Per-CPU APKs carry a higher version code than the universal one, so Android
/// would reject universal as a downgrade over a per-CPU install.
List<String> apkNamesFor(String tag, List<String> abis) =>
    [for (final kind in [...abis, 'universal']) 'Kignit-$tag-$kind.apk'];

enum InstallResult { started, needsPermission }

/// Everything that touches the network, disk or Android, so tests can fake it.
abstract class UpdateBackend {
  Future<InstalledAppInfo> appInfo();

  /// The latest release if it is newer than [app] and installable on this phone.
  Future<AppUpdate?> findUpdate(InstalledAppInfo app);
  Future<String> download(
    AppUpdate update,
    String dir,
    void Function(double progress) onProgress,
  );
  Future<InstallResult> install(String apkPath);
  Future<void> clearDownloads(String dir);
}

class PlatformUpdateBackend implements UpdateBackend {
  PlatformUpdateBackend({this.releasesUrl = kReleasesUrl});

  final String releasesUrl;

  static const _channel = MethodChannel('com.kignit.app/updater');
  static const _timeout = Duration(seconds: 20);

  @override
  Future<InstalledAppInfo> appInfo() async {
    final info = (await _channel.invokeMapMethod<String, dynamic>('appInfo'))!;
    return InstalledAppInfo(
      versionName: info['versionName'] as String,
      abis: (info['abis'] as List).cast<String>(),
      updateDir: info['updateDir'] as String,
    );
  }

  Future<HttpClientResponse> _send(
    HttpClient client,
    String method,
    Uri uri, {
    bool followRedirects = true,
  }) async {
    client.connectionTimeout = _timeout;
    client.userAgent = 'Kignit-Android';
    final request = await client.openUrl(method, uri).timeout(_timeout);
    request.followRedirects = followRedirects;
    return request.close().timeout(_timeout);
  }

  @override
  Future<AppUpdate?> findUpdate(InstalledAppInfo app) async {
    final client = HttpClient();
    try {
      final latest = await _send(
        client,
        'HEAD',
        Uri.parse('$releasesUrl/latest'),
        followRedirects: false,
      );
      if (!latest.isRedirect) {
        throw HttpException('HTTP ${latest.statusCode} for latest release');
      }
      final tag = tagFromReleaseRedirect(
        latest.headers.value(HttpHeaders.locationHeader),
      );
      if (tag == null || !isNewerVersion(tag, app.versionName)) return null;

      for (final name in apkNamesFor(tag, app.abis)) {
        final url = Uri.parse('$releasesUrl/download/$tag/$name');
        final head = await _send(client, 'HEAD', url);
        if (head.statusCode == HttpStatus.notFound) continue;
        if (head.statusCode != HttpStatus.ok) {
          throw HttpException('HTTP ${head.statusCode}', uri: url);
        }
        return AppUpdate(
          version: tag.replaceFirst(RegExp('^v'), ''),
          apkUrl: url,
          sizeBytes: math.max(0, head.contentLength),
        );
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<String> download(
    AppUpdate update,
    String dir,
    void Function(double progress) onProgress,
  ) async {
    await Directory(dir).create(recursive: true);
    final file = File('$dir/kignit-${update.version}.apk');
    // Only complete downloads get the final name, so it is safe to reuse.
    if (await file.exists()) return file.path;

    final partial = File('${file.path}.part');
    final client = HttpClient();
    final sink = partial.openWrite();
    try {
      final response = await _send(client, 'GET', update.apkUrl);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}', uri: update.apkUrl);
      }
      final total =
          update.sizeBytes > 0 ? update.sizeBytes : response.contentLength;
      var received = 0;
      await sink.addStream(response.timeout(_timeout).map((chunk) {
        received += chunk.length;
        if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
        return chunk;
      }));
      await sink.close();
      if (update.sizeBytes > 0 && received != update.sizeBytes) {
        throw const HttpException('Incomplete download');
      }
      await partial.rename(file.path);
      return file.path;
    } finally {
      client.close(force: true);
      try {
        await sink.close();
      } catch (_) {}
    }
  }

  @override
  Future<InstallResult> install(String apkPath) async {
    final result = await _channel.invokeMethod<String>(
      'installApk',
      {'path': apkPath},
    );
    return result == 'needs_permission'
        ? InstallResult.needsPermission
        : InstallResult.started;
  }

  @override
  Future<void> clearDownloads(String dir) async {
    final d = Directory(dir);
    if (await d.exists()) await d.delete(recursive: true);
  }
}

enum UpdateStage { none, available, downloading, needsPermission, ready, failed }

/// Checks GitHub Releases for a newer version and walks through installing it.
class UpdateController extends ChangeNotifier {
  UpdateController(this._backend, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static const _checkInterval = Duration(hours: 1);

  final UpdateBackend _backend;
  final DateTime Function() _now;

  UpdateStage _stage = UpdateStage.none;
  AppUpdate? _update;
  InstalledAppInfo? _app;
  double _progress = 0;
  String? _apkPath;
  DateTime? _lastCheck;
  String? _dismissedVersion;

  UpdateStage get stage => _stage;
  AppUpdate? get update => _update;
  double get progress => _progress;
  bool get visible =>
      _stage != UpdateStage.none && _update?.version != _dismissedVersion;

  void _set(UpdateStage stage) {
    _stage = stage;
    notifyListeners();
  }

  /// Quietly does nothing when offline; tries again next time the app opens.
  Future<void> check() async {
    if (_stage != UpdateStage.none) return;
    final now = _now();
    if (_lastCheck != null && now.difference(_lastCheck!) < _checkInterval) {
      return;
    }
    _lastCheck = now;
    try {
      final app = _app = await _backend.appInfo();
      final update = await _backend.findUpdate(app);
      if (update == null) {
        await _backend.clearDownloads(app.updateDir);
        return;
      }
      _update = update;
      _set(UpdateStage.available);
    } catch (e) {
      _lastCheck = null;
      debugPrint('Update check skipped: $e');
    }
  }

  /// Call when the app returns to the foreground.
  Future<void> onResumed() async {
    // Coming back from the "install unknown apps" settings page.
    if (_stage == UpdateStage.needsPermission) {
      _set(UpdateStage.ready);
      return;
    }
    await check();
  }

  /// Downloads (if needed) and opens Android's install prompt.
  Future<void> start() async {
    final update = _update;
    final app = _app;
    if (update == null || app == null || _stage == UpdateStage.downloading) {
      return;
    }
    try {
      if (_apkPath == null) {
        _progress = 0;
        _set(UpdateStage.downloading);
        _apkPath = await _backend.download(update, app.updateDir, (p) {
          if (p < 1 && p - _progress < 0.01) return;
          _progress = p;
          notifyListeners();
        });
      }
      final result = await _backend.install(_apkPath!);
      _set(result == InstallResult.needsPermission
          ? UpdateStage.needsPermission
          : UpdateStage.ready);
    } catch (e) {
      debugPrint('Update failed: $e');
      _apkPath = null;
      try {
        await _backend.clearDownloads(app.updateDir);
      } catch (_) {}
      _set(UpdateStage.failed);
    }
  }

  /// Hides this version until the app is next started.
  void dismiss() {
    _dismissedVersion = _update?.version;
    notifyListeners();
  }
}
