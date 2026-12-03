import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'audio_input_service.dart';

/// Optional yt-dlp FastAPI backend URL provided at build time via:
/// `--dart-define=KIGNIT_YT_API_URL=https://your-service.example.com`
/// When empty or unreachable, [YouTubeService] automatically falls back to
/// standalone `youtube_explode_dart` + native `MediaExtractor` slicing.
const String kDefaultYtBackendUrl = String.fromEnvironment(
  'KIGNIT_YT_API_URL',
  defaultValue: '',
);

enum YouTubeSearchMode { title, zemari }

class YouTubeSearchResult {
  const YouTubeSearchResult({
    required this.id,
    required this.title,
    required this.channel,
    required this.durationSeconds,
    required this.thumbnailUrl,
    this.viewCount = 0,
  });

  final String id;
  final String title;
  final String channel;
  final int durationSeconds;
  final String thumbnailUrl;
  final int viewCount;

  String get formattedDuration => formatSecondsMmSs(durationSeconds);

  String get formattedViews {
    if (viewCount <= 0) return '';
    if (viewCount >= 1000000) {
      return '${(viewCount / 1000000).toStringAsFixed(1)}M views';
    }
    if (viewCount >= 1000) {
      return '${(viewCount / 1000).round()}K views';
    }
    return '$viewCount views';
  }

  factory YouTubeSearchResult.fromJson(Map<String, dynamic> json) {
    return YouTubeSearchResult(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      channel: json['channel'] as String? ?? 'YouTube',
      durationSeconds: (json['durationSec'] as num?)?.toInt() ?? 0,
      thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class YouTubeClipSelection {
  const YouTubeClipSelection({
    required this.video,
    required this.startSeconds,
    required this.endSeconds,
    required this.decodedAudio,
    required this.usedBackend,
    required this.fromCache,
  });

  final YouTubeSearchResult video;
  final int startSeconds;
  final int endSeconds;
  final DecodedAudioFile decodedAudio;
  final bool usedBackend;
  final bool fromCache;

  String get rangeLabel =>
      '${formatSecondsMmSs(startSeconds)} – ${formatSecondsMmSs(endSeconds)}';
}

String formatSecondsMmSs(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final mins = safe ~/ 60;
  final secs = safe % 60;
  return '$mins:${secs.toString().padLeft(2, '0')}';
}

/// LRU memory + temp-disk cache shared between Kignit detection and Begena
/// string extraction so clips never need re-downloading or re-decoding.
class AudioClipCache {
  AudioClipCache({
    Directory? cacheDirectory,
    this.maxDecodedEntries = 8,
  }) : _dir = cacheDirectory ??
            Directory('${Directory.systemTemp.path}/kignit_yt_cache');

  final Directory _dir;
  final int maxDecodedEntries;
  final LinkedHashMap<String, DecodedAudioFile> _decodedMemory =
      LinkedHashMap();

  String clipKey(String videoId, int startSeconds, int endSeconds) =>
      '${videoId}_${startSeconds}_$endSeconds';

  DecodedAudioFile? getDecoded(
    String videoId,
    int startSeconds,
    int endSeconds,
  ) {
    final key = clipKey(videoId, startSeconds, endSeconds);
    final hit = _decodedMemory.remove(key);
    if (hit != null) {
      _decodedMemory[key] = hit;
    }
    return hit;
  }

  void putDecoded(
    String videoId,
    int startSeconds,
    int endSeconds,
    DecodedAudioFile audio,
  ) {
    final key = clipKey(videoId, startSeconds, endSeconds);
    _decodedMemory.remove(key);
    _decodedMemory[key] = audio;
    while (_decodedMemory.length > maxDecodedEntries) {
      _decodedMemory.remove(_decodedMemory.keys.first);
    }
  }

  Future<File> fileForClip(String videoId, int startSeconds, int endSeconds) async {
    if (!await _dir.exists()) {
      await _dir.create(recursive: true);
    }
    return File('${_dir.path}/${clipKey(videoId, startSeconds, endSeconds)}.m4a');
  }

  Future<File> fileForFullAudio(String videoId) async {
    if (!await _dir.exists()) {
      await _dir.create(recursive: true);
    }
    return File('${_dir.path}/${videoId}_full.m4a');
  }
}

/// YouTube Mezmur search, stream preview, and sliced audio fetcher with:
/// - Primary FastAPI `yt-dlp` backend support (when [backendBaseUrl] is set & online)
/// - Automatic standalone `youtube_explode_dart` + Android `MediaExtractor` slicing fallback
class YouTubeService {
  YouTubeService({
    String? backendBaseUrl,
    http.Client? httpClient,
    YoutubeExplode? ytClient,
    AudioClipCache? cache,
  })  : _backendBaseUrl = _normalizeBaseUrl(backendBaseUrl ?? kDefaultYtBackendUrl),
        _http = httpClient ?? http.Client(),
        _yt = ytClient ?? YoutubeExplode(),
        cache = cache ?? AudioClipCache();

  String _backendBaseUrl;
  final http.Client _http;
  final YoutubeExplode _yt;
  final AudioClipCache cache;

  String get backendBaseUrl => _backendBaseUrl;

  void setBackendBaseUrl(String? url) {
    _backendBaseUrl = _normalizeBaseUrl(url ?? '');
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Future<List<YouTubeSearchResult>> searchMezmurs(
    String query, {
    YouTubeSearchMode mode = YouTubeSearchMode.title,
    int limit = 12,
  }) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty) return const [];

    if (_backendBaseUrl.isNotEmpty) {
      try {
        final uri = Uri.parse('$_backendBaseUrl/yt/search').replace(
          queryParameters: {
            'q': cleaned,
            'limit': limit.toString(),
          },
        );
        final res = await _http.get(uri).timeout(const Duration(seconds: 7));
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body) as Map<String, dynamic>;
          final list = (body['results'] as List? ?? const [])
              .map(
                (e) => YouTubeSearchResult.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .where((item) => item.id.isNotEmpty)
              .toList();
          if (list.isNotEmpty) return list;
        }
      } catch (_) {
        // Fall through to standalone youtube_explode_dart client.
      }
    }

    final searchQuery = mode == YouTubeSearchMode.zemari &&
            !cleaned.toLowerCase().contains('begena') &&
            !cleaned.contains('በገና')
        ? '$cleaned begena'
        : cleaned;
    final videos = await _yt.search.search(searchQuery);
    final results = <YouTubeSearchResult>[];
    for (final v in videos.take(limit)) {
      results.add(
        YouTubeSearchResult(
          id: v.id.value,
          title: v.title,
          channel: v.author,
          durationSeconds: v.duration?.inSeconds ?? 0,
          thumbnailUrl: v.thumbnails.highResUrl.isNotEmpty
              ? v.thumbnails.highResUrl
              : v.thumbnails.mediumResUrl,
          viewCount: v.engagement.viewCount,
        ),
      );
    }
    return results;
  }

  Future<String> resolvePreviewStreamUrl(String videoId) async {
    final cachedFull = await cache.fileForFullAudio(videoId);
    if (await cachedFull.exists() && await cachedFull.length() > 1024) {
      return cachedFull.path;
    }

    if (_backendBaseUrl.isNotEmpty) {
      try {
        final uri = Uri.parse('$_backendBaseUrl/yt/stream').replace(
          queryParameters: {'id': videoId},
        );
        final res = await _http.get(uri).timeout(const Duration(seconds: 7));
        if (res.statusCode == 200) {
          final json = jsonDecode(res.body) as Map<String, dynamic>;
          final url = json['streamUrl'] as String?;
          if (url != null && url.isNotEmpty) return url;
        }
      } catch (_) {
        // Fall back to direct youtube_explode_dart stream resolution.
      }
    }

    final manifest = await _yt.videos.streamsClient.getManifest(videoId);
    final mp4Audio = manifest.audioOnly
        .where((s) => s.codec.mimeType.toLowerCase().contains('mp4'))
        .toList();
    final chosen = (mp4Audio.isNotEmpty ? mp4Audio : manifest.audioOnly)
        .sortByBitrate()
        .first;
    return chosen.url.toString();
  }

  /// Downloads only the `[startSeconds..endSeconds]` clip (via backend
  /// `yt-dlp --download-sections` when online, else `youtube_explode_dart` +
  /// cached native `MediaExtractor.seekTo` slicing) and decodes to 16 kHz mono PCM.
  Future<YouTubeClipSelection> fetchAndDecodeClip({
    required YouTubeSearchResult video,
    required int startSeconds,
    required int endSeconds,
    required AudioInputService audioInput,
    void Function(String step)? onStatus,
  }) async {
    final safeStart = startSeconds < 0 ? 0 : startSeconds;
    final safeEnd = endSeconds <= safeStart ? safeStart + 15 : endSeconds;

    final memHit = cache.getDecoded(video.id, safeStart, safeEnd);
    if (memHit != null) {
      return YouTubeClipSelection(
        video: video,
        startSeconds: safeStart,
        endSeconds: safeEnd,
        decodedAudio: memHit,
        usedBackend: false,
        fromCache: true,
      );
    }

    final sliceFile = await cache.fileForClip(video.id, safeStart, safeEnd);
    if (await sliceFile.exists() && await sliceFile.length() > 1024) {
      onStatus?.call('decoding');
      final decoded = await audioInput.decodeAudioFile(
        sliceFile.path,
        displayName: video.title,
      );
      cache.putDecoded(video.id, safeStart, safeEnd, decoded);
      return YouTubeClipSelection(
        video: video,
        startSeconds: safeStart,
        endSeconds: safeEnd,
        decodedAudio: decoded,
        usedBackend: false,
        fromCache: true,
      );
    }

    if (_backendBaseUrl.isNotEmpty) {
      try {
        onStatus?.call('downloading');
        final uri = Uri.parse('$_backendBaseUrl/yt/clip').replace(
          queryParameters: {
            'id': video.id,
            'start': safeStart.toString(),
            'end': safeEnd.toString(),
          },
        );
        final res = await _http.get(uri).timeout(const Duration(seconds: 90));
        if (res.statusCode == 200 && res.bodyBytes.length > 1024) {
          await sliceFile.writeAsBytes(res.bodyBytes, flush: true);
          onStatus?.call('decoding');
          final decoded = await audioInput.decodeAudioFile(
            sliceFile.path,
            displayName: video.title,
          );
          cache.putDecoded(video.id, safeStart, safeEnd, decoded);
          return YouTubeClipSelection(
            video: video,
            startSeconds: safeStart,
            endSeconds: safeEnd,
            decodedAudio: decoded,
            usedBackend: true,
            fromCache: false,
          );
        }
      } catch (_) {
        // Fall through cleanly to standalone youtube_explode_dart client.
      }
    }

    // Standalone fallback: download MP4/M4A audio stream once to disk cache
    // and use Android MediaExtractor.seekTo(startMs..endMs) for exact slice decode.
    final fullFile = await cache.fileForFullAudio(video.id);
    if (!await fullFile.exists() || await fullFile.length() <= 1024) {
      onStatus?.call('downloading');
      final manifest = await _yt.videos.streamsClient.getManifest(video.id);
      final mp4Audio = manifest.audioOnly
          .where((s) => s.codec.mimeType.toLowerCase().contains('mp4'))
          .toList();
      final streamInfo = (mp4Audio.isNotEmpty ? mp4Audio : manifest.audioOnly)
          .sortByBitrate()
          .first;
      final stream = _yt.videos.streamsClient.get(streamInfo);
      final sink = fullFile.openWrite();
      try {
        await stream.pipe(sink);
        await sink.flush();
      } finally {
        await sink.close();
      }
    }

    onStatus?.call('decoding');
    final decoded = await audioInput.decodeAudioFile(
      fullFile.path,
      displayName: video.title,
      startMs: safeStart * 1000,
      endMs: safeEnd * 1000,
    );
    cache.putDecoded(video.id, safeStart, safeEnd, decoded);
    return YouTubeClipSelection(
      video: video,
      startSeconds: safeStart,
      endSeconds: safeEnd,
      decodedAudio: decoded,
      usedBackend: false,
      fromCache: false,
    );
  }

  void dispose() {
    _http.close();
    _yt.close();
  }
}
