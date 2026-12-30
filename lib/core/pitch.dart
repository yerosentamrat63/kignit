import 'dart:math' as math;
import 'dart:typed_data';

const List<String> pitchNamesEn = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

const List<String> pitchNamesAm = [
  'ዶ',
  'ዶ#',
  'ሬ',
  'ሬ#',
  'ሚ',
  'ፋ',
  'ፋ#',
  'ሶ',
  'ሶ#',
  'ላ',
  'ላ#',
  'ሲ',
];

class YinResult {
  const YinResult({required this.freq, required this.clarity});

  final double freq;
  final double clarity;
}

class NoteReading {
  const NoteReading({
    required this.pitchClass,
    required this.noteName,
    required this.cents,
    required this.octave,
    required this.targetFreq,
  });

  final int pitchClass;
  final String noteName;
  final int cents;
  final int octave;
  final int targetFreq;
}

/// YIN algorithm — robust monophonic pitch detection (de Cheveigné & Kawahara).
/// Returns detected frequency and clarity (0 = periodic/clean, 1 = no clear period),
/// or null when the frame is silence or noise.
YinResult? yinDetect(
  Float64List buf,
  int sampleRate, {
  double minFreq = 40,
  double? maxFreq,
  double threshold = 0.1,
}) {
  final size = buf.length;
  var maxLag = math.min(size - 2, (sampleRate / minFreq).floor());
  if (maxLag < 2) return null;
  // Keep at least one full period inside the window for reliable detection.
  maxLag = math.min(maxLag, size ~/ 2);
  if (maxLag < 2) return null;

  final minLag = maxFreq != null
      ? math.max(2, (sampleRate / maxFreq).floor()).clamp(2, maxLag)
      : 2;

  final windowLen = size - maxLag;
  final d = Float64List(maxLag + 1);
  for (var tau = 1; tau <= maxLag; tau++) {
    var sum = 0.0;
    for (var i = 0; i < windowLen; i++) {
      final diff = buf[i] - buf[i + tau];
      sum += diff * diff;
    }
    d[tau] = sum / windowLen;
  }

  // Cumulative mean normalized difference
  final dNorm = Float64List(maxLag + 1);
  dNorm[0] = 1.0;
  var runningSum = 0.0;
  for (var tau = 1; tau <= maxLag; tau++) {
    runningSum += d[tau];
    dNorm[tau] = runningSum == 0.0 ? 1.0 : (d[tau] * tau) / runningSum;
  }

  // Absolute threshold, stepping down to the local minimum
  var tau = -1;
  for (var t = minLag; t <= maxLag; t++) {
    if (dNorm[t] < threshold) {
      while (t + 1 <= maxLag && dNorm[t + 1] < dNorm[t]) {
        t++;
      }
      tau = t;
      break;
    }
  }
  if (tau == -1) return null;
  final clarity = dNorm[tau];

  // Parabolic interpolation for sub-sample precision
  var betterTau = tau.toDouble();
  if (tau > 1 && tau < maxLag) {
    final x0 = dNorm[tau - 1];
    final x1 = dNorm[tau];
    final x2 = dNorm[tau + 1];
    final denom = x0 - 2 * x1 + x2;
    if (denom != 0) {
      final delta = (0.5 * (x0 - x2)) / denom;
      if (delta.abs() < 1) {
        betterTau = tau + delta;
      }
    }
  }

  return YinResult(freq: sampleRate / betterTau, clarity: clarity);
}

/// Permissive YIN wrapper for pitch-class histogram accumulation.
double autoCorrelate(Float64List buf, int sampleRate) {
  final result = yinDetect(buf, sampleRate, minFreq: 40, threshold: 0.4);
  return result != null ? result.freq : -1;
}

int freqToPitchClass(double freq) {
  final noteNum = 12 * (math.log(freq / 440.0) / math.ln2) + 69;
  return ((noteNum.round() % 12) + 12) % 12;
}

NoteReading freqToNote(double freq, {bool amharic = false}) {
  const a4 = 440.0;
  final midi = 12 * (math.log(freq / a4) / math.ln2) + 69;
  final rounded = midi.round();
  final cents = ((midi - rounded) * 100).round();
  final idx = ((rounded % 12) + 12) % 12;
  final octave = (rounded / 12).floor() - 1;
  final target = a4 * math.pow(2, (rounded - 69) / 12);
  final names = amharic ? pitchNamesAm : pitchNamesEn;
  return NoteReading(
    pitchClass: idx,
    noteName: names[idx],
    cents: cents,
    octave: octave,
    targetFreq: target.round(),
  );
}

enum KignitId {
  tizitaMajor,
  tizitaMinor,
  batiMajor,
  batiMinor,
  ambassel,
  anchihoye,
}

class KignitTemplate {
  const KignitTemplate({
    required this.id,
    required this.name,
    required this.amharic,
    required this.description,
    required this.descriptionAm,
    required this.profile,
  });

  final KignitId id;
  final String name;
  final String amharic;
  final String description;
  final String descriptionAm;
  final List<int> profile;

  String localizedName(bool isAmharic) => isAmharic ? amharic : name;
  String localizedDescription(bool isAmharic) =>
      isAmharic ? descriptionAm : description;

  Map<String, dynamic> toJson() => {
        'id': id.name,
        'name': name,
        'amharic': amharic,
        'description': description,
        'descriptionAm': descriptionAm,
        'profile': profile,
      };

  factory KignitTemplate.fromJson(Map<String, dynamic> json) {
    final name = json['name'] as String? ?? '';
    final byName = kignits.where((k) => k.name == name);
    if (byName.isNotEmpty) return byName.first;

    final idStr = json['id'] as String?;
    if (idStr != null) {
      final byId = kignits.where((k) => k.id.name == idStr);
      if (byId.isNotEmpty) return byId.first;
    }

    return kignits.first;
  }
}

const List<KignitTemplate> kignits = [
  KignitTemplate(
    id: KignitId.tizitaMajor,
    name: 'Tizita (Major)',
    amharic: 'ትዝታ',
    description:
        'Nostalgic, sweet pentatonic mode. Common in love songs and mezmurs.',
    descriptionAm:
        'ናፍቆት የሚቀሰቅስ ጣፋጭ የአምስት ድምፅ ቅኝት። በፍቅር ዘፈኖችና በመዝሙሮች የተለመደ።',
    profile: [5, 0, 3, 0, 4, 0, 0, 4, 0, 3, 0, 0],
  ),
  KignitTemplate(
    id: KignitId.tizitaMinor,
    name: 'Tizita (Minor)',
    amharic: 'ትዝታ (ደቂቅ)',
    description: 'Melancholic variant of Tizita.',
    descriptionAm: 'ለስለስ ያለና ሐዘን አዘል የትዝታ ዓይነት።',
    // Abate (2009): C, D, Eb, G, Ab
    profile: [5, 0, 3, 4, 0, 0, 0, 4, 3, 0, 0, 0],
  ),
  KignitTemplate(
    id: KignitId.batiMajor,
    name: 'Bati (Major)',
    amharic: 'ባቲ',
    description: 'Bright, festive mode used across Amhara and Oromo music.',
    descriptionAm: 'ብሩህና ደስ የሚያሰኝ ቅኝት፤ በአማራና በኦሮሞ ሙዚቃ በስፋት ይውላል።',
    // Ethiopian Bati Major: 1 - 3 - 4 - 5 - 7 (C, E, F, G, B) -> steps 2 – ½ – 1 – 2 – ½
    profile: [5, 0, 0, 0, 4, 3, 0, 4, 0, 0, 0, 3],
  ),
  KignitTemplate(
    id: KignitId.batiMinor,
    name: 'Bati (Minor)',
    amharic: 'ባቲ (ደቂቅ)',
    description: 'Somber Bati variant.',
    descriptionAm: 'የባቲ ረጋ ያለና ሐዘን አዘል ዓይነት።',
    profile: [5, 0, 0, 3, 0, 3, 0, 4, 0, 0, 3, 0],
  ),
  KignitTemplate(
    id: KignitId.ambassel,
    name: 'Ambassel',
    amharic: 'አምባሰል',
    description:
        'Reflective, prayerful mode — very common in mezmurs and begena music.',
    descriptionAm: 'የጸሎትና የማሰላሰል ስሜት ያለው ቅኝት — በመዝሙርና በበገና በጣም የተለመደ።',
    profile: [5, 3, 0, 0, 0, 3, 0, 4, 3, 0, 0, 0],
  ),
  KignitTemplate(
    id: KignitId.anchihoye,
    name: 'Anchihoye',
    amharic: 'አንቺሆዬ',
    description:
        'Playful, spirited mode found in Ethiopian folk and church music.',
    descriptionAm: 'በኢትዮጵያ ባህላዊና መንፈሳዊ ዜማዎች ውስጥ የሚዘወተር ደማቅ ቅኝት።',
    // Abate (2009): C, Db, F, Gb, A. Matches the begena library's Anchihoye.
    profile: [5, 3, 0, 0, 0, 3, 3, 0, 0, 3, 0, 0],
  ),
];

class KignitMatch {
  const KignitMatch({
    required this.kignit,
    required this.tonic,
    required this.score,
  });

  final KignitTemplate kignit;
  final int tonic;
  final double score;

  Map<String, dynamic> toJson() => {
        'kignit': kignit.toJson(),
        'tonic': tonic,
        'score': score,
      };

  factory KignitMatch.fromJson(Map<String, dynamic> json) {
    return KignitMatch(
      kignit: KignitTemplate.fromJson(
        Map<String, dynamic>.from(json['kignit'] as Map),
      ),
      tonic: (json['tonic'] as num).toInt(),
      score: (json['score'] as num).toDouble(),
    );
  }
}

double _correlate(List<double> a, List<int> b) {
  var sumA = 0.0;
  var sumB = 0.0;
  for (var i = 0; i < 12; i++) {
    sumA += a[i];
    sumB += b[i];
  }
  final ma = sumA / 12.0;
  final mb = sumB / 12.0;
  var num = 0.0;
  var da = 0.0;
  var db = 0.0;
  for (var i = 0; i < 12; i++) {
    final va = a[i] - ma;
    final vb = b[i] - mb;
    num += va * vb;
    da += va * va;
    db += vb * vb;
  }
  final den = math.sqrt(da * db);
  return den == 0 ? 0 : num / den;
}

List<int> _rotate(List<int> arr, int n) {
  return List<int>.generate(12, (i) => arr[(i - n + 24) % 12]);
}

List<KignitMatch> matchKignit(List<double> histogram) {
  final results = <KignitMatch>[];
  for (final k in kignits) {
    for (var tonic = 0; tonic < 12; tonic++) {
      final rotated = _rotate(k.profile, tonic);
      final score = _correlate(histogram, rotated);
      results.add(KignitMatch(kignit: k, tonic: tonic, score: score));
    }
  }
  results.sort((a, b) => b.score.compareTo(a.score));
  return results;
}

List<int> scaleDegrees(KignitTemplate template) {
  final degrees = <int>[];
  for (var i = 0; i < 12; i++) {
    if (template.profile[i] > 0) degrees.add(i);
  }
  return degrees;
}

List<String> scaleNotes(
  KignitTemplate template,
  int tonic, {
  bool amharic = false,
}) {
  final names = amharic ? pitchNamesAm : pitchNamesEn;
  final degs = scaleDegrees(template);
  final notes = degs.map((d) => names[(tonic + d) % 12]).toList();
  notes.add('${names[tonic]}′');
  return notes;
}

List<int> scaleIntervals(KignitTemplate template) {
  final degs = [...scaleDegrees(template), 12];
  final ints = <int>[];
  for (var i = 1; i < degs.length; i++) {
    ints.add(degs[i] - degs[i - 1]);
  }
  return ints;
}

/// Formats scale intervals in whole/half tone steps (e.g. `1 – 1 – 1½ – 1 – 1½`).
String formatScaleSteps(KignitTemplate template) {
  return scaleIntervals(template).map((s) {
    if (s % 2 == 0) return '${s ~/ 2}';
    if (s == 1) return '½';
    return '${s ~/ 2}½';
  }).join(' – ');
}
