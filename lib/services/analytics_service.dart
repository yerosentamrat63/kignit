import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Centralized analytics facade wrapping Firebase Analytics.
/// Safely no-ops in tests or builds where Firebase is not yet configured.
class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  Future<void> Function(String name, Map<String, Object> params)? _sink;

  bool get isEnabled => _sink != null;

  /// Initializes Firebase Core & attaches FirebaseAnalytics if configured
  /// (e.g. via `android/app/google-services.json`). Never throws if absent.
  Future<void> initFirebase({FirebaseOptions? options}) async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: options);
      }
      final analytics = FirebaseAnalytics.instance;
      _sink = (name, params) => analytics.logEvent(
            name: name,
            parameters: params.isEmpty ? null : params,
          );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Firebase Analytics not configured yet: $e');
      }
    }
  }

  void attachSink(
    Future<void> Function(String name, Map<String, Object> params) sink,
  ) {
    _sink = sink;
  }

  void _log(String name, [Map<String, Object> params = const {}]) {
    final sink = _sink;
    if (sink == null) return;
    sink(name, params).catchError((Object e) {
      if (kDebugMode) {
        debugPrint('Analytics log error ($name): $e');
      }
    });
  }

  void logTabView(String tabName) =>
      _log('screen_tab_view', {'tab_name': tabName});

  void logDetection({
    required String method,
    required String kignit,
    required int toneCount,
  }) =>
      _log('kignit_detected', {
        'method': method,
        'kignit': kignit,
        'tone_count': toneCount,
      });

  void logEarLesson({required String lessonId, required int score}) =>
      _log('ear_lesson_done', {'lesson_id': lessonId, 'score': score});

  void logOpenSong({
    required String songId,
    required String kignit,
    required bool hasStrings,
  }) =>
      _log('open_begena_song', {
        'song_id': songId,
        'kignit': kignit,
        'has_strings': hasStrings ? 1 : 0,
      });

  void logToggleSaved({required String songId, required bool saved}) =>
      _log('toggle_saved_hymn', {
        'song_id': songId,
        'saved': saved ? 1 : 0,
      });

  void logCreateSetlist({required String setlistId}) =>
      _log('create_setlist', {'setlist_id': setlistId});

  void logAddToSetlist({
    required String setlistId,
    required String songId,
    required bool added,
  }) =>
      _log('setlist_song_toggle', {
        'setlist_id': setlistId,
        'song_id': songId,
        'added': added ? 1 : 0,
      });

  void logTuneForSong({required String songId, required String kignit}) =>
      _log('tune_for_song', {
        'song_id': songId,
        'kignit': kignit,
      });

  void logFilterApplied({
    String? kignit,
    bool onlyWithStrings = false,
  }) =>
      _log('library_filter', {
        'kignit': ?kignit,
        'with_strings': onlyWithStrings ? 1 : 0,
      });
}
