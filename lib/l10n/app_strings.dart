import '../core/pitch.dart';

class AppStrings {
  const AppStrings._(this.isAmharic);

  factory AppStrings.of(bool isAmharic) => AppStrings._(isAmharic);

  final bool isAmharic;

  List<String> get pitchNames => isAmharic ? pitchNamesAm : pitchNamesEn;

  // Brand & Navigation
  String get brand => isAmharic ? 'ቅኝት' : 'Kignit';
  String get langLabel => isAmharic ? 'ቋንቋ' : 'Language';
  String get navDetector => isAmharic ? 'ፈላጊ' : 'Detector';
  String get navScales => isAmharic ? 'ቅኝቶች' : 'Scales';
  String get navTuner => isAmharic ? 'መቃኛ' : 'Tuner';
  String get navHistory => isAmharic ? 'ታሪክ' : 'History';

  // Detector Screen
  String get detectorTitleA => isAmharic ? 'ቅኝት' : 'Kignit';
  String get detectorTitleB => isAmharic ? 'ፈላጊ' : 'Finder';
  String get detectorLead => isAmharic
      ? 'መዝሙር ያጫውቱ ወይም ይስቀሉ — ከዜማው የኢትዮጵያን ቅኝት (ትዝታ፣ ባቲ፣ አምባሰል፣ አንቺሆዬ) እንለያለን።'
      : "Play or upload a mezmur — we'll detect the Ethiopian kignit (Tizita, Bati, Ambassel, Anchihoye) from its melody.";
  String get listenBtn => isAmharic ? 'መዝሙር አዳምጥ' : 'Listen to Mezmur';
  String stopAnalyzeBtn(double seconds) => isAmharic
      ? 'አቁም እና ተንትን (${seconds.toStringAsFixed(1)}ሰ)'
      : 'Stop & Analyze (${seconds.toStringAsFixed(1)}s)';
  String get uploadBtn => isAmharic ? 'ድምፅ ስቀል' : 'Upload Audio';
  String get speakerHint => isAmharic
      ? 'መዝሙሩ በሌላ መተግበሪያ እየተጫወተ ሳለም ማግኘት ይችላሉ — በሳምሰንግ ሙዚቃ ወይም በዩቲዩብ ሙዚቃ ይጀምሩ፣ ከዚያ «መዝሙር አዳምጥ»ን ይጫኑ፤ ከድምፅ ማጉያው የሚሰማውን ያዳምጣል።'
      : 'You can also detect a mezmur playing in another app — start it on Samsung Music or YouTube Music, then press "Listen to Mezmur" and it will listen to what\'s playing from the speaker.';
  String get liveInputLabel => isAmharic ? 'ቀጥታ ግብዓት' : 'Live input';
  String get noClearPitch => isAmharic ? '… ግልጽ ድምፅ የለም' : '… no clear pitch';
  String get lowMicWarning => isAmharic
      ? 'የማይክሮፎን ድምፅ በጣም ዝቅተኛ ነው — ምንም እየደረሰ አይደለም። ሙዚቃው ከድምፅ ማጉያ እየተጫወተ ከሆነ ድምፁን ይጨምሩ ወይም ስልኩን ያቅርቡ።'
      : 'Mic level is very low — nothing is reaching it. If music is playing from the speaker, try turning the volume up or moving the phone closer.';
  String get loadingAudio => isAmharic ? 'ድምፁን በመጫን ላይ…' : 'Loading audio…';
  String get analyzingSegment =>
      isAmharic ? 'ክፍሉን በመተንተን ላይ' : 'Analyzing segment';
  String totalDurationLabel(String formatted) =>
      isAmharic ? 'ጠቅላላ $formatted' : '$formatted total';
  String selectedDurationLabel(String formatted) =>
      isAmharic ? 'የተመረጠ: $formatted' : 'Selected: $formatted';
  String maxDurationLabel(int sec) =>
      isAmharic ? 'ከፍተኛ: $sec ሰ' : 'Max: ${sec}s';
  String get resetBtn => isAmharic ? 'ዳግም አስጀምር' : 'Reset';
  String get analyzeSegmentBtn =>
      isAmharic ? 'ይህን ክፍል ተንትን' : 'Analyze This Segment';
  String pitchDistributionLabel(int count) => isAmharic
      ? 'የድምፅ ስርጭት · $count ድምፆች'
      : 'Pitch distribution · $count notes';
  String get aimLongerTip => isAmharic
      ? 'ለታማኝ ውጤት ከ900–1000+ የሚደርሱ ድምፆችን ለማግኘት ረዘም ያለ ክፍል ይቅረጹ ወይም ይምረጡ።'
      : 'For a reliable detection aim for 900–1000+ detected tones — record or select a longer segment.';
  String get detectedKignitHeading =>
      isAmharic ? 'የተገኘው ቅኝት' : 'Detected Kignit';
  String get adjustSegmentBtn =>
      isAmharic ? '← ክፍሉን አስተካክል' : '← Adjust segment';
  String get saveToHistoryLabel =>
      isAmharic ? 'በታሪክ ውስጥ አስቀምጥ' : 'Save to history';
  String get noNotesWarning => isAmharic
      ? 'ምንም ድምፅ አልተገኘም — ቅረጻው በጣም አጭር ወይም ጸጥ ያለ ሊሆን ይችላል። ከማስቀመጥዎ በፊት ረዘም አድርገው ያዳምጡ።'
      : 'No notes were detected — this capture was likely too short or silent. Consider listening longer before saving.';
  String get mezmurNameHint =>
      isAmharic ? 'የመዝሙር ስም (አማራጭ)' : 'Mezmur name (optional)';
  String get saveBtn => isAmharic ? 'አስቀምጥ' : 'Save';
  String get saveTip => isAmharic
      ? 'ምክር: ለተሻለ የቅኝት ውጤት 900–1000+ ድምፆችን ያግኙ።'
      : 'Tip: aim for 900–1000+ detected notes for the most reliable kignit.';
  String get savedToHistory =>
      isAmharic ? 'በታሪክ ተቀምጧል ✓' : 'Saved to history ✓';
  String get matchWord => isAmharic ? 'ተዛማጅ' : 'match';

  // Reference Screen
  String get refEyebrow => isAmharic ? 'ቅኝት' : 'Kignit';
  String get refTitleA => isAmharic ? 'የቅኝት' : 'Kignit';
  String get refTitleB => isAmharic ? 'ማጣቀሻ' : 'Reference';
  String get refLead => isAmharic
      ? 'በክራር እና በበገና ሙዚቃ የሚያገለግሉት ስድስቱ የኢትዮጵያ ቅኝቶች።'
      : 'The six Ethiopian modal scales (kignit) used in kirar and begena music.';
  String get tonicLabel => isAmharic ? 'ዋና ድምፅ' : 'Tonic';
  String get scaleWord => isAmharic ? 'ቅኝት' : 'Scale';
  String get semitonesWord => isAmharic ? 'ግማሽ ቃናዎች' : 'semitones';
  String get refTip => isAmharic
      ? 'ከ10–30 ሰከንድ ግልጽ የክራር ወይም የበገና ዜማ ጋር አነስተኛ የጀርባ ድምፅ ሲኖር የተሻለ ውጤት ይገኛል።'
      : 'Best results with a clear kirar or begena melody, minimal background noise, and 10–30 seconds of playback.';

  // Tuner Screen
  String get tunerEyebrow => isAmharic ? 'መቃኛ' : 'Tuner';
  String get tunerTitleA => isAmharic ? 'ክሮማቲክ' : 'Chromatic';
  String get tunerTitleB => isAmharic ? 'መቃኛ' : 'Tuner';
  String get startTunerBtn => isAmharic ? 'መቃኛ ጀምር' : 'Start Tuner';
  String get stopTunerBtn => isAmharic ? 'መቃኛ አቁም' : 'Stop Tuner';
  String centsStatusLabel(int cents) {
    if (cents.abs() <= 3) {
      return isAmharic ? 'ሴንት · ትክክል' : 'Cents · In tune';
    }
    if (cents > 0) {
      return isAmharic ? 'ሴንት · ከፍ ያለ' : 'Cents · Sharp';
    }
    return isAmharic ? 'ሴንት · ዝቅ ያለ' : 'Cents · Flat';
  }

  String get freqLabel => isAmharic ? 'ድግግሞሽ' : 'Frequency';
  String get hzUnit => isAmharic ? 'ኸርዝ' : 'Hz';

  // History Screen
  String get historyEyebrow => isAmharic ? 'ታሪክ' : 'History';
  String get historyTitleA => isAmharic ? 'የመለየት' : 'Detection';
  String get historyTitleB => isAmharic ? 'ታሪክ' : 'History';
  String get historyLead => isAmharic
      ? 'ያለፉ የቅኝት ትንተናዎች፣ አዲሱ መጀመሪያ።'
      : 'Past kignit analyses, ordered newest first.';
  String entryCountLabel(int count) {
    if (isAmharic) return '$count መዝገቦች';
    return '$count ${count == 1 ? 'entry' : 'entries'}';
  }

  String get clearAllBtn => isAmharic ? 'ሁሉንም አጽዳ' : 'Clear all';
  String get noHistoryTitle =>
      isAmharic ? 'እስካሁን ምንም ትንተና የለም።' : 'No analyses yet.';
  String get noHistorySub => isAmharic
      ? 'መጀመሪያ ቅኝት ይለዩ — ውጤቶች እዚህ በራስ-ሰር ይታያሉ።'
      : 'Detect a kignit first — results appear here automatically.';
  String get goToDetectorBtn => isAmharic ? 'ወደ ፈላጊ ሂድ' : 'Go to Detector';
  String get methodLabel => isAmharic ? 'ዘዴ' : 'Method';
  String get micMethod => isAmharic ? 'ማይክሮፎን' : 'Microphone';
  String get fileMethod => isAmharic ? 'የተጫነ ፋይል' : 'File upload';
  String get durationLabel => isAmharic ? 'ርዝመት' : 'Duration';
  String get nameLabel => isAmharic ? 'ስም' : 'Name';
  String get fileLabel => isAmharic ? 'ፋይል' : 'File';
  String get notesDetectedLabel =>
      isAmharic ? 'የተገኙ ድምፆች' : 'Notes detected';
  String get deleteBtn => isAmharic ? 'ሰርዝ' : 'Delete';

  // Language & Appearance Screen
  String get appearanceLabel => isAmharic ? 'ገጽታ' : 'Appearance';
  String get lightModeLabel => isAmharic ? 'ብርሃን' : 'Light';
  String get darkModeLabel => isAmharic ? 'ጨለማ' : 'Dark';
  String get backLabel => isAmharic ? 'ተመለስ' : 'Back';
}
