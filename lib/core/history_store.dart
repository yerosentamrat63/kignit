import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pitch.dart';

const String _storageKey = 'kignit-history';
const int maxHistoryEntries = 50;

enum DetectionMethod { mic, file }

class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.timestamp,
    required this.method,
    required this.matches,
    required this.histogram,
    required this.totalNotes,
    this.fileName,
    this.name,
    this.duration,
  });

  final String id;
  final int timestamp;
  final DetectionMethod method;
  final String? fileName;
  final String? name;
  final double? duration;
  final List<KignitMatch> matches;
  final List<double> histogram;
  final int totalNotes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp,
        'method': method.name,
        if (fileName != null) 'fileName': fileName,
        if (name != null) 'name': name,
        if (duration != null) 'duration': duration,
        'matches': matches.map((m) => m.toJson()).toList(),
        'histogram': histogram,
        'totalNotes': totalNotes,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    final methodStr = json['method']?.toString() ?? 'mic';
    return HistoryEntry(
      id: (json['id'] ?? '').toString(),
      timestamp: (json['timestamp'] as num? ?? 0).toInt(),
      method: methodStr == 'file' ? DetectionMethod.file : DetectionMethod.mic,
      fileName: json['fileName']?.toString(),
      name: json['name']?.toString(),
      duration: (json['duration'] as num?)?.toDouble(),
      matches: (json['matches'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => KignitMatch.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      histogram: (json['histogram'] as List? ?? List.filled(12, 0))
          .map((e) => (e as num? ?? 0).toDouble())
          .toList(),
      totalNotes: (json['totalNotes'] as num? ?? 0).toInt(),
    );
  }
}

class HistoryStore extends ChangeNotifier {
  HistoryStore();

  List<HistoryEntry> _entries = [];
  bool _loaded = false;

  List<HistoryEntry> get entries => List.unmodifiable(_entries);
  bool get isLoaded => _loaded;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = <HistoryEntry>[];
          for (final item in decoded) {
            if (item is Map) {
              try {
                parsed.add(
                  HistoryEntry.fromJson(Map<String, dynamic>.from(item)),
                );
              } catch (_) {}
            }
          }
          _entries = parsed;
        } else {
          _entries = [];
        }
      } else {
        _entries = [];
      }
    } catch (_) {
      _entries = [];
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> saveEntry({
    required DetectionMethod method,
    required List<KignitMatch> matches,
    required List<double> histogram,
    required int totalNotes,
    String? fileName,
    String? name,
    double? duration,
  }) async {
    if (!_loaded) await load();
    final now = DateTime.now().millisecondsSinceEpoch;
    final rand = math.Random().nextInt(1 << 30).toRadixString(36);
    final trimmedName = name?.trim();
    final entry = HistoryEntry(
      id: '$now-$rand',
      timestamp: now,
      method: method,
      fileName: fileName,
      name: (trimmedName != null && trimmedName.isNotEmpty) ? trimmedName : null,
      duration: duration,
      matches: matches,
      histogram: List<double>.from(histogram),
      totalNotes: totalNotes,
    );
    _entries = [entry, ..._entries];
    if (_entries.length > maxHistoryEntries) {
      _entries = _entries.sublist(0, maxHistoryEntries);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> deleteEntry(String id) async {
    _entries = _entries.where((e) => e.id != id).toList();
    await _persist();
    notifyListeners();
  }

  Future<void> clearAll() async {
    _entries = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_entries.map((e) => e.toJson()).toList()),
    );
  }
}
