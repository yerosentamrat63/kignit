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
  String get detectorTitleB => isAmharic ? 'ፈላጊ' : 'Detector';
  String get detectorLead => isAmharic
      ? 'መዝሙር ያጫውቱ ወይም ፋይል ይምረጡ — የመዝሙሩን ቅኝት (ትዝታ፣ ባቲ፣ አምባሰል፣ አንቺሆዬ) ከዜማው እንለያለን።'
      : "Play or upload a mezmur — we'll detect the Ethiopian kignit (Tizita, Bati, Ambassel, Anchihoye) from its melody.";
  String get listenBtn => isAmharic ? 'መዝሙር አዳምጥ' : 'Listen to Mezmur';
  String stopAnalyzeBtn(double seconds) => isAmharic
      ? 'አቁምና ውጤት እይ (${seconds.toStringAsFixed(1)}ሰ)'
      : 'Stop & Analyze (${seconds.toStringAsFixed(1)}s)';
  String get uploadBtn => isAmharic ? 'ፋይል ምረጥ' : 'Upload Audio';
  String get speakerHint => isAmharic
      ? 'መዝሙሩ በሌላ መተግበሪያ እየተጫወተም መለየት ይችላሉ — በሳምሰንግ ሙዚቃ ወይም በዩቲዩብ ሙዚቃ ይክፈቱና «መዝሙር አዳምጥ»ን ይጫኑ፤ ከስፒከሩ የሚወጣውን ድምፅ ያዳምጣል።'
      : 'You can also detect a mezmur playing in another app — start it on Samsung Music or YouTube Music, then press "Listen to Mezmur" and it will listen to what\'s playing from the speaker.';
  String get liveInputLabel => isAmharic ? 'ቀጥታ ድምፅ' : 'Live input';
  String get noClearPitch => isAmharic ? '… ግልጽ ድምፅ የለም' : '… no clear pitch';
  String get lowMicWarning => isAmharic
      ? 'ድምፁ በጣም ደካማ ነው — ማይክሮፎኑ በደንብ እየሰማ አይደለም። ከስፒከር የሚጫወት ከሆነ ድምፁን ከፍ ያድርጉ ወይም ስልኩን ያቅርቡ።'
      : 'Mic level is very low — nothing is reaching it. If music is playing from the speaker, try turning the volume up or moving the phone closer.';
  String get loadingAudio => isAmharic ? 'ፋይሉን በመክፈት ላይ…' : 'Loading audio…';
  String get analyzingSegment =>
      isAmharic ? 'ቅኝቱን በመፈለግ ላይ' : 'Analyzing segment';
  String totalDurationLabel(String formatted) =>
      isAmharic ? 'ጠቅላላ $formatted' : '$formatted total';
  String selectedDurationLabel(String formatted) =>
      isAmharic ? 'የተመረጠ: $formatted' : 'Selected: $formatted';
  String maxDurationLabel(int sec) =>
      isAmharic ? 'ከፍተኛ: $sec ሰ' : 'Max: ${sec}s';
  String get resetBtn => isAmharic ? 'ዳግም አስጀምር' : 'Reset';
  String get analyzeSegmentBtn =>
      isAmharic ? 'ይህን ክፍል ለይ' : 'Analyze This Segment';
  String pitchDistributionLabel(int count) => isAmharic
      ? 'የተሰሙ ድምፆች · $count ኖታዎች'
      : 'Pitch distribution · $count notes';
  String get aimLongerTip => isAmharic
      ? 'ትክክለኛ ውጤት ለማግኘት ቢያንስ 900–1000+ ድምፆች እንዲሰሙ ረዘም ያለ ክፍል ያዳምጡ ወይም ይምረጡ።'
      : 'For a reliable detection aim for 900–1000+ detected tones — record or select a longer segment.';
  String get detectedKignitHeading =>
      isAmharic ? 'የተገኘው ቅኝት' : 'Detected Kignit';
  String get adjustSegmentBtn =>
      isAmharic ? '← ክፍሉን አስተካክል' : '← Adjust segment';
  String get saveToHistoryLabel =>
      isAmharic ? 'ወደ ታሪክ አስቀምጥ' : 'Save to history';
  String get noNotesWarning => isAmharic
      ? 'ምንም ድምፅ አልተሰማም — ቅረጻው በጣም አጭር ወይም ጸጥ ያለ ሊሆን ይችላል። ረዘም አድርገው እንደገና ይሞክሩ።'
      : 'No notes were detected — this capture was likely too short or silent. Consider listening longer before saving.';
  String get mezmurNameHint =>
      isAmharic ? 'የመዝሙሩ ስም (አማራጭ)' : 'Mezmur name (optional)';
  String get saveBtn => isAmharic ? 'አስቀምጥ' : 'Save';
  String get saveTip => isAmharic
      ? 'ምክር፦ ለትክክለኛ ውጤት 900–1000+ ድምፆች እስኪሰበሰቡ ያዳምጡ።'
      : 'Tip: aim for 900–1000+ detected notes for the most reliable kignit.';
  String get savedToHistory =>
      isAmharic ? 'በታሪክ ውስጥ ተቀምጧል ✓' : 'Saved to history ✓';
  String get matchWord => isAmharic ? 'መመሳሰል' : 'match';

  // Reference Screen
  String get refEyebrow => isAmharic ? 'ቅኝት' : 'Kignit';
  String get refTitleA => isAmharic ? 'የቅኝቶች' : 'Kignit';
  String get refTitleB => isAmharic ? 'ማጣቀሻ' : 'Reference';
  String get refLead => isAmharic
      ? 'በክራር እና በበገና ሙዚቃ የሚያገለግሉት ስድስቱ የኢትዮጵያ ቅኝቶች።'
      : 'The six Ethiopian modal scales (kignit) used in kirar and begena music.';
  String get tonicLabel => isAmharic ? 'መነሻ ድምፅ' : 'Tonic';
  String get scaleWord => isAmharic ? 'ቅኝት' : 'Scale';
  String get semitonesWord => isAmharic ? 'ግማሽ ቃናዎች' : 'semitones';
  String get refTip => isAmharic
      ? 'ከጀርባ ድምፅ ነጻ የሆነ ከ10–30 ሰከንድ ግልጽ የክራር ወይም የበገና ዜማ ሲኖር የተሻለ ውጤት ይሰጣል።'
      : 'Best results with a clear kirar or begena melody, minimal background noise, and 10–30 seconds of playback.';

  // Tuner Screen
  String get tunerEyebrow => isAmharic ? 'መቃኛ' : 'Tuner';
  String get tunerTitleA => isAmharic ? 'ክሮማቲክ' : 'Chromatic';
  String get tunerTitleB => isAmharic ? 'መቃኛ' : 'Tuner';
  String get startTunerBtn => isAmharic ? 'መቃኛውን ጀምር' : 'Start Tuner';
  String get stopTunerBtn => isAmharic ? 'መቃኛውን አቁም' : 'Stop Tuner';
  String centsStatusLabel(int cents) {
    if (cents.abs() <= 3) {
      return isAmharic ? 'ሴንት · ትክክል ነው' : 'Cents · In tune';
    }
    if (cents > 0) {
      return isAmharic ? 'ሴንት · ከፍ ብሏል' : 'Cents · Sharp';
    }
    return isAmharic ? 'ሴንት · ዝቅ ብሏል' : 'Cents · Flat';
  }

  String get freqLabel => isAmharic ? 'ድግግሞሽ' : 'Frequency';
  String get hzUnit => isAmharic ? 'ኸርዝ' : 'Hz';

  // History Screen
  String get historyEyebrow => isAmharic ? 'ታሪክ' : 'History';
  String get historyTitleA => isAmharic ? 'የቅኝት' : 'Detection';
  String get historyTitleB => isAmharic ? 'ታሪክ' : 'History';
  String get historyLead => isAmharic
      ? 'ከዚህ ቀደም የለዩዋቸው መዝሙሮች፣ ከአዲሱ ወደ አሮጌው።'
      : 'Past kignit analyses, ordered newest first.';
  String entryCountLabel(int count) {
    if (isAmharic) return '$count መዝገቦች';
    return '$count ${count == 1 ? 'entry' : 'entries'}';
  }

  String get clearAllBtn => isAmharic ? 'ሁሉንም አጥፋ' : 'Clear all';
  String get noHistoryTitle =>
      isAmharic ? 'እስካሁን የተቀመጠ ውጤት የለም።' : 'No analyses yet.';
  String get noHistorySub => isAmharic
      ? 'መጀመሪያ አንድ መዝሙር ያዳምጡ — ያስቀመጡት ውጤት እዚህ ይታያል።'
      : 'Detect a kignit first — results appear here automatically.';
  String get goToDetectorBtn => isAmharic ? 'ወደ ቅኝት ፈላጊ' : 'Go to Detector';
  String get methodLabel => isAmharic ? 'ዘዴ' : 'Method';
  String get micMethod => isAmharic ? 'ማይክሮፎን' : 'Microphone';
  String get fileMethod => isAmharic ? 'ከፋይል' : 'File upload';
  String get durationLabel => isAmharic ? 'ርዝመት' : 'Duration';
  String get nameLabel => isAmharic ? 'ስም' : 'Name';
  String get fileLabel => isAmharic ? 'ፋይል' : 'File';
  String get notesDetectedLabel =>
      isAmharic ? 'የተሰሙ ድምፆች' : 'Notes detected';
  String get deleteBtn => isAmharic ? 'ሰርዝ' : 'Delete';

  // Language & Appearance Screen
  String get appearanceLabel => isAmharic ? 'ገጽታ' : 'Appearance';
  String get lightModeLabel => isAmharic ? 'ብሩህ' : 'Light';
  String get darkModeLabel => isAmharic ? 'ጨለማ' : 'Dark';
  String get backLabel => isAmharic ? 'ተመለስ' : 'Back';

  // Onboarding
  String get onboardingSkip => isAmharic ? 'ዝለል' : 'Skip';
  String get onboardingNext => isAmharic ? 'ቀጥል' : 'Next';
  String get onboardingStart => isAmharic ? 'ጀምር' : 'Get started';
  List<({String title, String body})> get onboardingSlides => isAmharic
      ? const [
          (
            title: 'ቅኝቱን ያዳምጡ',
            body:
                'መዝሙር ያጫውቱ ወይም ከፋይል ይምረጡ፤ ትዝታ፣ ባቲ፣ አምባሰል ወይም አንቺሆዬ መሆኑን ወዲያው እንለያለን።',
          ),
          (
            title: 'በጆሮ ይቃኙ',
            body:
                'ክሮማቲክ መቃኛው እያንዳንዱ ድምፅ ምን ያህል ከፍ ወይም ዝቅ እንዳለ በሴንት ያሳያል።',
          ),
          (
            title: 'ቅኝቶችን ይወቁ',
            body:
                'መነሻ ድምፅ ይምረጡ፤ የእያንዳንዱን ቅኝት ኖታዎች በአንድ ንክኪ ይመልከቱ።',
          ),
          (
            title: 'ገጽታዎን ይምረጡ',
            body:
                'ብሩህ የብራና ገጽታ ወይም ጨለማ ገጽታ ይምረጡ። በኋላም መቀየር ይችላሉ።',
          ),
        ]
      : const [
          (
            title: 'Hear the kignit',
            body:
                "Play or upload a mezmur and we'll name its scale: Tizita, Bati, Ambassel or Anchihoye.",
          ),
          (
            title: 'Tune by ear',
            body:
                'The chromatic tuner shows how sharp or flat each note is, measured in cents.',
          ),
          (
            title: 'Learn the scales',
            body:
                'Pick a tonic and see the notes of every kignit in one tap.',
          ),
          (
            title: 'Choose your look',
            body:
                'Pick warm parchment light mode or deep obsidian dark mode. You can switch any time.',
          ),
        ];

  // Coach Marks shared
  String get coachSkip => isAmharic ? 'ዝለል' : 'Skip';
  String get coachNext => isAmharic ? 'ቀጥል' : 'Next';
  String get coachGotIt => isAmharic ? 'ገባኝ' : 'Got it';
  String get coachDockTitle => isAmharic ? 'ሁሉም በእጅዎ' : 'Everything in reach';
  String get coachLangTitle => isAmharic ? 'ቋንቋ ይቀይሩ' : 'Switch language';
  String get coachLangBody => isAmharic
      ? 'የመተግበሪያውን ቋንቋ በማንኛውም ጊዜ መቀየር ይችላሉ።'
      : 'Change the app language any time.';

  ({String name, String desc}) get dockSummaryDetector => isAmharic
      ? (name: 'ፈላጊ', desc: 'የመዝሙሩን ቅኝት ይለዩ')
      : (name: 'Detector', desc: 'Find the kignit of a mezmur');
  ({String name, String desc}) get dockSummaryScales => isAmharic
      ? (name: 'ቅኝቶች', desc: 'ሁሉንም ቅኝቶች በመነሻ ድምፅ ይመልከቱ')
      : (name: 'Scales', desc: 'Browse every kignit by tonic');
  ({String name, String desc}) get dockSummaryTuner => isAmharic
      ? (name: 'መቃኛ', desc: 'ማንኛውንም ድምፅ በሴንት ይለኩ')
      : (name: 'Tuner', desc: 'Check any pitch in cents');
  ({String name, String desc}) get dockSummaryHistory => isAmharic
      ? (name: 'ታሪክ', desc: 'ያለፉ ውጤቶችን ይመልከቱ')
      : (name: 'History', desc: 'Revisit past detections');

  // Coach Marks: Detector
  String get coachDetRingTitle =>
      isAmharic ? 'ቅኝቱን ይመልከቱ' : 'See the scale';
  String get coachDetRingBody => isAmharic
      ? 'ቀለበቱ የተገኘውን ቅኝት አምስት ኖታዎች ያሳያል።'
      : 'The ring lights the five notes of the detected kignit.';
  String get coachDetActionTitle =>
      isAmharic ? 'መዝሙር ይለዩ' : 'Detect a mezmur';
  String get coachDetActionBody => isAmharic
      ? 'በማይክሮፎን ያዳምጡ ወይም የድምፅ ፋይል ይምረጡ።'
      : 'Listen through the microphone, or upload an audio file.';

  // Coach Marks: Scales
  String get coachRefTonicTitle =>
      isAmharic ? 'መነሻ ድምፅ ይምረጡ' : 'Pick a tonic';
  String get coachRefTonicBody => isAmharic
      ? 'ዝርዝሩን ከፍተው መነሻ ድምፅ ይምረጡ።'
      : 'Open the dropdown and choose the starting note.';
  String get coachRefScaleTitle =>
      isAmharic ? 'ቅኝቱን ያንብቡ' : 'Read the scale';
  String get coachRefScaleBody => isAmharic
      ? 'ሳጥኖቹ የቅኝቱን ኖታዎች፣ ከስር ያለው መስመር ደግሞ በ12ቱ ድምፆች ውስጥ ያላቸውን ቦታ ያሳያል።'
      : 'The pills show the notes; the strip shows the steps between them.';

  // Coach Marks: Tuner
  String get coachTunGaugeTitle =>
      isAmharic ? 'ጠቋሚውን ያንብቡ' : 'Read the needle';
  String get coachTunGaugeBody => isAmharic
      ? 'ድምፁ ከትክክለኛው ምን ያህል እንደራቀ ያሳያል። መሃል ማለት ትክክል ነው።'
      : 'It shows how far a note is from perfect pitch. Centre means in tune.';
  String get coachTunStartTitle =>
      isAmharic ? 'መቃኛውን ይጀምሩ' : 'Start the tuner';
  String get coachTunStartBody => isAmharic
      ? 'አንድ ጊዜ ነክተው ድምፅ ያሰሙ ወይም ይዘምሩ።'
      : 'Tap once and play or sing a note.';

  // Coach Marks: History
  String get coachHisRowTitle =>
      isAmharic ? 'ውጤት ይክፈቱ' : 'Open a result';
  String get coachHisRowBody => isAmharic
      ? 'ማንኛውንም መዝገብ ነክተው ሙሉ የቅኝት ዝርዝሩን ይመልከቱ።'
      : 'Tap any entry to see its full list of matching scales.';
  String get coachHisClearTitle =>
      isAmharic ? 'ሁሉንም ያጥፉ' : 'Clear everything';
  String get coachHisClearBody => isAmharic
      ? 'የተቀመጡ ውጤቶችን በአንድ ጊዜ ያስወግዱ።'
      : 'Remove all saved detections at once.';
}
