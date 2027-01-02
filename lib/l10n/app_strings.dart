import '../core/ear_training.dart';
import '../core/instrument.dart';
import '../core/pitch.dart';

class AppStrings {
  const AppStrings._(this.isAmharic);

  factory AppStrings.of(bool isAmharic) => AppStrings._(isAmharic);

  final bool isAmharic;

  List<String> get pitchNames => isAmharic ? pitchNamesAm : pitchNamesEn;

  // Brand & Navigation
  String get brand => isAmharic ? 'ቅኝት' : 'Kignit';
  String get langLabel => isAmharic ? 'ቋንቋ' : 'Language';
  String instrumentName(Instrument i) => switch (i) {
        Instrument.kirar => isAmharic ? 'ክራር' : 'Kirar',
        Instrument.begena => isAmharic ? 'በገና' : 'Begena',
      };
  String get navDetector => isAmharic ? 'ፈላጊ' : 'Detector';
  String get navLibrary => isAmharic ? 'መዝሙር' : 'Library';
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
  String get speakerHintTitle =>
      isAmharic ? 'በሌላ መተግበሪያ እየተጫወተ ነው?' : 'Playing from another app?';
  String get speakerHint => isAmharic
      ? 'በሳምሰንግ ሙዚቃ ወይም በዩቲዩብ ሙዚቃ ይክፈቱና «መዝሙር አዳምጥ»ን ይጫኑ — ከስፒከሩ የሚሰማውን ያዳምጣል።'
      : 'Start the mezmur on YouTube Music or Samsung Music, then press Listen — it captures audio from your speaker.';
  String get uploadAccuracyTipTitle => isAmharic
      ? 'ለበለጠ ትክክለኛ ውጤት'
      : 'Want better accuracy?';
  String get uploadAccuracyTipBody => isAmharic
      ? 'መዝሙሩን ከጀርባ (በYouTube Music ወይም በSamsung Music) ከፍተው «መዝሙር አዳምጥ»ን ይጠቀሙ — በቀጥታ ማዳመጥ ከፋይል ይልቅ ቅኝቱን በበለጠ ትክክለኛነት ይለያል።'
      : 'Play the mezmur in a background music app and use "Listen to Mezmur" — live speaker listening gives higher accuracy than file upload.';
  String get noClearPitch => isAmharic ? '… ግልጽ ድምፅ የለም' : '… no clear pitch';
  String get lowMicTitle =>
      isAmharic ? 'ድምፁ በጣም ዝቅተኛ ነው' : 'Mic level is very low';
  String get lowMicWarning => isAmharic
      ? 'ከስፒከር የሚጫወት ከሆነ ድምፁን ከፍ ያድርጉ ወይም ስልኩን ያቅርቡ።'
      : 'Turn the speaker volume up or move your phone a little closer.';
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
  String get tonesHeardLabel => isAmharic ? 'ድምፆች ተሰምተዋል' : 'tones heard';
  String get listeningLabel => isAmharic ? 'በማዳመጥ ላይ…' : 'Listening…';
  String get keepListeningTip => isAmharic
      ? 'ለበለጠ ትክክለኛ ውጤት ማዳመጥዎን ይቀጥሉ።'
      : 'Keep listening for a surer result.';
  String get enoughTonesTip => isAmharic
      ? 'በቂ ድምፅ ተሰምቷል። አሁን ማቆም ይችላሉ።'
      : 'That is enough tones. You can stop now.';
  String get fewTonesResultTip => isAmharic
      ? 'የተሰሙት ድምፆች ጥቂት ናቸው። ረዘም ያለ ክፍል ይሞክሩ።'
      : 'Few tones were heard. Try a longer clip to be sure.';
  String get goodSampleTip =>
      isAmharic ? 'ውጤቱ በበቂ ድምፅ ላይ የተመሠረተ ነው።' : 'Based on a good number of tones.';
  String onTonic(String note) => isAmharic ? 'መነሻ $note' : 'on $note';
  String get detectedKignitHeading =>
      isAmharic ? 'የተገኘው ቅኝት' : 'Detected Kignit';
  String get adjustSegmentBtn =>
      isAmharic ? '← ክፍሉን አስተካክል' : '← Adjust segment';
  String get saveToHistoryLabel =>
      isAmharic ? 'ወደ ታሪክ አስቀምጥ' : 'Save to history';
  String get noNotesTitle =>
      isAmharic ? 'ምንም ድምፅ አልተሰማም' : 'No clear melody heard';
  String get noNotesWarning => isAmharic
      ? 'ቅረጻው አጭር ወይም ጸጥ ያለ ሊሆን ይችላል። ረዘም አድርገው እንደገና ይሞክሩ።'
      : 'This capture was too short or quiet — try recording a bit longer.';
  String get mezmurNameHint =>
      isAmharic ? 'የመዝሙሩ ስም (አማራጭ)' : 'Mezmur name (optional)';
  String get saveBtn => isAmharic ? 'አስቀምጥ' : 'Save';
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
  String get refTipTitle =>
      isAmharic ? 'ለተሻለ የቅኝት መለየት ምክር' : 'Tip for accurate detection';
  String get refTip => isAmharic
      ? 'ከጀርባ ድምፅ ነጻ የሆነ 10–30 ሰከንድ ግልጽ የክራር ወይም የበገና ዜማ ይጠቀሙ።'
      : 'Play a clear 10–30s solo kirar or begena phrase in a quiet space.';

  // Tuner Screen
  String get tunerEyebrow => isAmharic ? 'መቃኛ' : 'Tuner';
  String get tunerTitleA => 'Chromatic';
  String get tunerTitleB => isAmharic ? 'መቃኛ' : 'Tuner';
  String get startTunerBtn => isAmharic ? 'መቃኛውን ጀምር' : 'Start Tuner';
  String get stopTunerBtn => isAmharic ? 'መቃኛውን አቁም' : 'Stop Tuner';
  String centsStatusLabel(int cents) {
    if (cents.abs() <= 3) {
      return isAmharic ? 'Cents · ትክክል ነው' : 'Cents · In tune';
    }
    if (cents > 0) {
      return isAmharic ? 'Cents · ከፍ ብሏል' : 'Cents · Sharp';
    }
    return isAmharic ? 'Cents · ዝቅ ብሏል' : 'Cents · Flat';
  }

  String get freqLabel => 'Frequency';
  String get hzUnit => 'Hz';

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
  String get clearHistoryTitle =>
      isAmharic ? 'ታሪኩ በሙሉ ይጥፋ?' : 'Delete all history?';
  String get clearHistoryBody => isAmharic
      ? 'የተቀመጡት ውጤቶች በሙሉ ይጠፋሉ። መመለስ አይቻልም።'
      : 'All saved results will be deleted. This cannot be undone.';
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
                'Chromatic መቃኛው እያንዳንዱ ድምፅ ምን ያህል ከፍ ወይም ዝቅ እንዳለ በ Cents ያሳያል።',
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

  String get coachInstrumentTitle =>
      isAmharic ? 'መሣሪያዎን ይምረጡ' : 'Pick your instrument';
  String get coachInstrumentBody => isAmharic
      ? 'በገና ሲመርጡ የመዝሙር ስብስቡና የክር ቁጥር ማውጫው ይታያሉ፤ የጆሮ ልምምዱም በበገና ድምፅ ይሆናል።'
      : 'Begena adds the hymn library and string numbers, and ear training plays a begena sound.';

  ({String name, String desc}) get dockSummaryDetector => isAmharic
      ? (name: 'ፈላጊ', desc: 'የመዝሙሩን ቅኝት ይለዩ')
      : (name: 'Detector', desc: 'Find the kignit of a mezmur');
  ({String name, String desc}) get dockSummaryLibrary => isAmharic
      ? (name: 'መዝሙር', desc: 'የበገና መዝሙሮችን እና ክር ቁጥሮችን ያንብቡ')
      : (name: 'Library', desc: 'Read begena hymns & string numbers');
  ({String name, String desc}) get dockSummaryScales => isAmharic
      ? (name: 'ቅኝቶች', desc: 'ሁሉንም ቅኝቶች በመነሻ ድምፅ ይመልከቱ')
      : (name: 'Scales', desc: 'Browse every kignit by tonic');
  ({String name, String desc}) get dockSummaryTuner => isAmharic
      ? (name: 'መቃኛ', desc: 'ማንኛውንም ድምፅ በ Cents ይለኩ')
      : (name: 'Tuner', desc: 'Check any pitch in cents');
  ({String name, String desc}) get dockSummaryHistory => isAmharic
      ? (name: 'ታሪክ', desc: 'ያለፉ ውጤቶችን ይመልከቱ')
      : (name: 'History', desc: 'Revisit past detections');

  // Coach Marks: Detector
  String get coachDetRingTitle =>
      isAmharic ? 'ቅኝቱን ይመልከቱ' : 'See the scale';
  String get coachDetRingBody => isAmharic
      ? 'የሚሰማው ድምፅ ክር ይንቀጠቀጣል፤ ብዙ የተሰማ ድምፅ ክሩ ይሞላል።'
      : 'The string you hear vibrates, and tones heard more often fill up.';
  String get coachDetActionTitle =>
      isAmharic ? 'መዝሙር ይለዩ' : 'Detect a mezmur';
  String get coachDetActionBody => isAmharic
      ? 'በማይክሮፎን ያዳምጡ ወይም የድምፅ ፋይል ይምረጡ።'
      : 'Listen through the microphone, or upload an audio file.';

  // Coach Marks: Library
  String get coachLibSearchTitle =>
      isAmharic ? 'መዝሙሮችን ይፈልጉ' : 'Search hymns & strings';
  String get coachLibSearchBody => isAmharic
      ? 'በመዝሙር ስም፣ በዘማሪ ወይም በቅኝት ይፈልጉ እና ያጣሩ።'
      : 'Search by title, zemari, or lyrics, and filter by kignit.';
  String get coachLibSetlistsTitle =>
      isAmharic ? 'የእኔ መዝሙሮች' : 'Saved & Setlists';
  String get coachLibSetlistsBody => isAmharic
      ? 'የወደዷቸውን መዝሙሮች ያስቀምጡ ወይም ለመለማመጃ Setlists ይፍጠሩ።'
      : 'Bookmark hymns or organize them into practice setlists.';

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

  // Begena Library
  String get libraryEyebrow => isAmharic ? 'መዝሙር' : 'Mezmur';
  String get libraryTitleA => isAmharic ? 'የበገና' : 'Begena';
  String get libraryTitleB => isAmharic ? 'መዝሙሮች' : 'Library';
  String get searchHymnsHint =>
      isAmharic ? 'መዝሙር፣ ዘማሪ ወይም ቃላት ይፈልጉ…' : 'Search title, zemari or lyrics…';
  String get filterAll => isAmharic ? 'ሁሉም' : 'All';
  String get filterWithStrings => isAmharic ? 'ክር ቁጥር ያላቸው' : 'With Strings';
  String hymnCountLabel(int count) {
    if (isAmharic) return '$count መዝሙሮች';
    return '$count ${count == 1 ? 'hymn' : 'hymns'}';
  }

  String sortLabel(String mode) => switch (mode) {
        'withStringsFirst' => isAmharic ? 'ቅድሚያ ቁጥር' : 'Strings 1st',
        _ => isAmharic ? 'ሀ–ፐ' : 'A–Z',
      };
  String get noMatchingHymns =>
      isAmharic ? 'ምንም የሚመሳሰል መዝሙር አልተገኘም' : 'No matching hymns found';
  String get resetFiltersBtn => isAmharic ? 'ማጣሪያ አጥፋ' : 'Reset filters';

  // Library Filters Sheet
  String get filtersTitle => isAmharic ? 'ማጣሪያ' : 'Filters';
  String get filterReset => isAmharic ? 'አጽዳ' : 'Reset';
  String get filterKignitHeading => isAmharic ? 'ቅኝት' : 'Kignit';
  String get filterSingerHeading => isAmharic ? 'ዘማሪ' : 'Singer';
  String showHymnsBtn(int count) => isAmharic
      ? '$count መዝሙሮችን አሳይ'
      : 'Show $count ${count == 1 ? 'hymn' : 'hymns'}';

  // Song Detail
  String get tuneForSongBtn => isAmharic ? 'ለዚህ መዝሙር ቃኝ' : 'Tune for this song';
  String get stringNumbersHeading => isAmharic ? 'የክር ቁጥሮች' : 'String numbers';
  String get lyricsHeading => isAmharic ? 'ግጥም' : 'Lyrics';
  String get noStringTabNote => isAmharic
      ? 'የክር ቁጥር አልተመዘገበም — ግጥሙን እና ቅኝቱን ይጠቀሙ።'
      : 'String numbers not included in this book edition — follow the kignit above.';
  String get noStringTabShort => isAmharic
      ? 'የክር ቁጥር አልተመዘገበም።'
      : 'String numbers not included in this book edition.';
  String get kignitUnknownNote => isAmharic
      ? 'መጽሐፉ የዚህን መዝሙር ቅኝት አልጠቀሰም፤ ስለዚህ የሚቃኙባቸው ኖታዎች የሉም።'
      : "The book doesn't name this hymn's kignit, so there are no notes to tune to.";
  String get keepTuningLabel => isAmharic ? 'ቅኝቱ እንዳለ ይቆይ' : 'Keep the same tuning';
  String pageShort(int page) => isAmharic ? 'ገጽ $page' : 'p. $page';

  // Add to Setlist Sheet
  String get addToSetlistTitle => isAmharic ? 'ወደ Setlist ጨምር' : 'Add to setlist';
  String get newSetlistBtn => isAmharic ? 'አዲስ Setlist' : 'New setlist';
  String get newSetlistPrompt =>
      isAmharic ? 'የ Setlist ስም' : 'Setlist name';
  String get newSetlistHint =>
      isAmharic ? 'ለምሳሌ፡ የጾም ልምምድ' : 'e.g. Sunday fasting practice';
  String get createBtn => isAmharic ? 'ፍጠር' : 'Create';
  String get cancelBtn => isAmharic ? 'ሰርዝ' : 'Cancel';
  String get doneBtn => isAmharic ? 'ተጠናቋል' : 'Done';

  // My Hymns / Setlists
  String get myHymnsTitleA => isAmharic ? 'የእኔ' : 'My';
  String get myHymnsTitleB => isAmharic ? 'መዝሙሮች' : 'Hymns';
  String get setlistsTab => isAmharic ? 'Setlists' : 'Setlists';
  String get savedTab => isAmharic ? 'የተቀመጡ' : 'Saved';
  String get noSetlistsYet =>
      isAmharic ? 'እስካሁን Setlist አልተፈጠረም' : 'No setlists yet';
  String get noSetlistsSub => isAmharic
      ? 'ለልምምድ መዝሙሮችን በቅኝት ለማደራጀት አዲስ Setlist ይፍጠሩ።'
      : 'Create a practice list to group hymns by kignit.';
  String get noSavedYet =>
      isAmharic ? 'እስካሁን የተቀመጠ መዝሙር የለም' : 'No saved hymns yet';
  String get noSavedSub => isAmharic
      ? 'በማንኛውም መዝሙር ላይ ያለውን የዕልባት ምልክት ነክተው እዚህ ያስቀምጡ።'
      : 'Tap the bookmark icon on any hymn to keep it handy here.';
  String retuneCountLabel(int retunes) {
    if (retunes == 0) return isAmharic ? 'ድጋሚ መቃኘት አያስፈልግም' : 'no retune';
    if (isAmharic) return '$retunes ጊዜ መቃኘት';
    return '$retunes ${retunes == 1 ? 'retune' : 'retunes'}';
  }

  // Setlist Detail
  String get startPracticeBtn => isAmharic ? 'ልምምድ ጀምር' : 'Start practice';
  String get tuneFirstLabel => isAmharic ? 'መጀመሪያ ይቃኙ' : 'Tune first';
  String get retuneHereLabel => isAmharic ? 'እዚህ ቅኝት ይቀይሩ' : 'Retune here';
  String get tuneShortBtn => isAmharic ? 'ቃኝ' : 'Tune';
  String get deleteSetlistTitle =>
      isAmharic ? 'Setlist ይሰረዝ?' : 'Delete setlist?';

  // Tuner for Song
  String get tuneBegenaTitleA => isAmharic ? 'በገናን' : 'Tune';
  String get tuneBegenaTitleB => isAmharic ? 'ቃኝ' : 'Begena';
  String get tuningForLabel => isAmharic ? 'የሚቃኝበት መዝሙር' : 'TUNING FOR';
  String get stringsHeading => isAmharic ? 'ክሮች' : 'STRINGS';
  String stringLabel(int n) => isAmharic ? 'ክር $n' : 'String $n';
  String get chromaticModeLabel => isAmharic ? 'Chromatic መቃኛ' : 'Chromatic mode';

  // Begena String Extractor (from uploaded audio)
  String get extractStringsBtn =>
      isAmharic ? 'የበገና ክሮችን አውጣ' : 'Extract Begena Strings';
  String get extractEyebrow => isAmharic ? 'የክር አውጪ' : 'String Extractor';
  String get extractProgressTitleA => isAmharic ? 'ክሮችን' : 'Reading';
  String get extractProgressTitleB => isAmharic ? 'በማንበብ ላይ' : 'the strings';
  String get stepSeparateBegena =>
      isAmharic ? 'በገናውን ከድምፅ በመለየት ላይ' : 'Separate begena from voice';
  String get stepDetectPitches =>
      isAmharic ? 'የክሮችን ድምፅ በመለየት ላይ' : 'Detect string pitches';
  String get stepBuildNumbers =>
      isAmharic ? 'የክር ቁጥሮችን በማዘጋጀት ላይ' : 'Build string numbers';
  String get extractResultTitleA => isAmharic ? 'የተገኙ' : 'Strings';
  String get extractResultTitleB => isAmharic ? 'ክሮች' : 'found';
  String confidenceLabel(int pct) =>
      isAmharic ? '$pct% እርግጠኝነት' : '$pct% confidence';
  String get stringsOverTimeLabel =>
      isAmharic ? 'ክሮች በጊዜ ሂደት' : 'Strings over time';
  String get orderingTraditional =>
      isAmharic ? 'የበገና ቅደም ተከተል' : 'Begena (2-3-1-5-4)';
  String get orderingAscending => isAmharic ? '1–5 (ደረጃ)' : 'Scale (1–5)';
  String get checkByEarLabel => isAmharic ? 'በጆሮ ያረጋግጡ' : 'Check by ear';
  String get extractWarningBanner => isAmharic
      ? 'የድምፅ ማውጣት ግምታዊ ስለሆነ፣ የተቆራረጡ መስመሮችን በጆሮ ያረጋግጡ።'
      : 'Audio extraction is an estimate — verify dashed lines by ear.';
  String get saveToLibraryBtn =>
      isAmharic ? 'ወደ መዝሙር ቤት አስቀምጥ' : 'Save to Library';
  String get savedToLibraryBtn =>
      isAmharic ? 'በመዝሙር ቤት ተቀምጧል ✓' : 'Saved to Library ✓';
  String get stringsCopiedMsg =>
      isAmharic ? 'የክር ቁጥሮቹ ተቀድተዋል' : 'String numbers copied';
  String get songNameTitle => isAmharic ? 'የመዝሙሩ ስም' : 'Song name';
  String get saveNameBtn => isAmharic ? 'አስቀምጥ' : 'Save';
  String get renameSongLabel => isAmharic ? 'ስም ቀይር' : 'Rename song';
  String get deleteSongTitle => isAmharic ? 'መዝሙሩ ይሰረዝ?' : 'Delete song?';
  String get deleteSongBody => isAmharic
      ? 'ከመዝሙር ቤትዎና ከ Setlists ይጠፋል። መመለስ አይቻልም።'
      : 'It will be removed from your library and setlists. '
          'This cannot be undone.';

  // App updates
  String updateAvailableTitle(String version) => isAmharic
      ? 'አዲስ የቅኝት ስሪት $version ወጥቷል'
      : 'Kignit $version is available';
  String get updateAvailableBody => isAmharic
      ? 'አዲሱን ስሪት ይጫኑ። ያስቀመጧቸው መዝሙሮችና ታሪክዎ አይጠፉም።'
      : 'Install the new version. Your saved songs and history are kept.';
  String updateDownloading(int pct) =>
      isAmharic ? 'በማውረድ ላይ… $pct%' : 'Downloading… $pct%';
  String get updateNeedsPermission => isAmharic
      ? 'ቅኝት መተግበሪያዎችን እንዲጭን ይፍቀዱ፣ ከዚያ ተመልሰው «ጫን»ን ይጫኑ።'
      : 'Allow Kignit to install apps, then come back and tap Install.';
  String get updateReady => isAmharic
      ? 'ወርዷል። ለመጨረስ «ጫን»ን ይጫኑ።'
      : 'Downloaded. Tap Install to finish.';
  String get updateFailed => isAmharic
      ? 'ማዘመን አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
      : "Couldn't update. Check your internet and try again.";
  String get updateBtn => isAmharic ? 'አዘምን' : 'Update';
  String get updateInstallBtn => isAmharic ? 'ጫን' : 'Install';
  String get updateRetryBtn => isAmharic ? 'እንደገና ሞክር' : 'Try again';
  String get updateLaterBtn => isAmharic ? 'በኋላ' : 'Later';

  // Ear training
  String get earTitle => isAmharic ? 'ጆሮዎን ያሠልጥኑ' : 'Train your ear';
  String get earCardBody => isAmharic
      ? 'ድምፆችንና ቅኝቶችን በጆሮዎ መለየት ይማሩ።'
      : 'Learn to recognise tones and kignits yourself.';
  String get earLead => isAmharic
      ? 'መጀመሪያ ቅኝቶቹን ያዳምጡ፣ ከዚያ የሰሙትን በመለየት ይለማመዱ።'
      : 'Listen to the kignits first, then practise naming what you hear.';
  String get earExploreTitle =>
      isAmharic ? 'ቅኝቶቹን ያዳምጡ' : 'Listen to the kignits';
  String get earToneSection => isAmharic ? 'ድምፁን ይለዩ' : 'Name the tone';
  /// [home] is the chosen home tone, 0 for C.
  String earToneSectionBody(int home) => isAmharic
      ? 'ሁለት ድምፆች ይሰማሉ። የመጀመሪያው ሁልጊዜ ${pitchNames[home % 12]} ነው። ሁለተኛው የትኛው እንደሆነ ይምረጡ።'
      : 'You hear two tones. The first is always ${pitchNames[home % 12]}. Pick which tone the second one was.';
  String get earKignitSection => isAmharic ? 'ቅኝቱን ይለዩ' : 'Name the kignit';
  String get earKignitSectionBody => isAmharic
      ? 'አጭር ዜማ ይሰማል። ዜማው በየትኛው ቅኝት እንደተጫወተ ይምረጡ።'
      : 'You hear a short melody. Pick which kignit it was played in.';
  String get earBest => isAmharic ? 'ምርጥ' : 'Best';

  int _earLevel(EarLesson lesson) =>
      earLessons.where((l) => l.kind == lesson.kind).toList().indexOf(lesson) +
      1;

  /// Says how many answers there are to pick from, e.g. "Level 1 · 3 tones".
  String earLessonTitle(EarLesson lesson) {
    final level =
        isAmharic ? 'ደረጃ ${_earLevel(lesson)}' : 'Level ${_earLevel(lesson)}';
    final n = lesson.optionCount;
    if (lesson.kind == LessonKind.kignit) {
      return isAmharic ? '$level · $n ቅኝቶች' : '$level · $n kignits';
    }
    if (n < 5) return isAmharic ? '$level · $n ድምፆች' : '$level · $n tones';
    final scale = kignitById(lesson.toneScale!).localizedName(isAmharic);
    return isAmharic ? '$level · የ$scale ድምፆች' : '$level · $scale tones';
  }

  /// Lists the possible answers, e.g. "Choose C, E or G". Tone lessons name
  /// the tones from home tone [home] (0 is C).
  String earLessonSubtitle(EarLesson lesson, {int home = 0}) {
    final List<String> options;
    if (lesson.kind == LessonKind.kignit) {
      options = [
        for (final id in lesson.choices) kignitById(id).localizedName(isAmharic),
      ];
    } else {
      final scale = kignitById(lesson.toneScale!);
      options = [
        for (final step in lesson.steps)
          pitchNames[(home + stepOffset(scale, step)) % 12],
      ];
    }
    final first =
        options.sublist(0, options.length - 1).join(isAmharic ? '፣ ' : ', ');
    return isAmharic
        ? 'ምርጫዎች፦ $first ወይም ${options.last}'
        : 'Choose $first or ${options.last}';
  }

  String earQuizTitle(EarLesson lesson) {
    final section =
        lesson.kind == LessonKind.tone ? earToneSection : earKignitSection;
    final level = _earLevel(lesson);
    return isAmharic ? '$section · ደረጃ $level' : '$section · Level $level';
  }

  String get earPlayScale => isAmharic ? 'ቅኝቱን አጫውት' : 'Play scale';
  /// The recording's licence (CC BY) asks for this.
  String get begenaSoundCredit => isAmharic
      ? 'የበገና ድምፅ፦ ዓለሙ አጋ፣ “The Harp of King David” (Vincent Moon እና Jacob Kirkegaard፣ CC BY)'
      : 'Begena sound: Alemu Aga, from “The Harp of King David” by Vincent Moon and Jacob Kirkegaard (CC BY), edited';
  String get earSoundCredit => isAmharic
      ? 'የክራር ድምፅ፦ ሚኪያስ ይርጋለም (YouTube)፣ CC BY 4.0፣ ተቆርጦ ተስተካክሏል'
      : 'Kirar sound: Mikiyas Yirgalem (YouTube), CC BY 4.0, cut and adjusted';
  String get earHomeLabel => isAmharic ? 'መነሻ ድምፅ' : 'Home tone (key)';
  String get earPitchLabel => isAmharic ? 'ከፍታ' : 'Pitch';
  String earPitchName(TonePitch pitch) => switch (pitch) {
        TonePitch.low => isAmharic ? 'ዝቅተኛ' : 'Low',
        TonePitch.medium => isAmharic ? 'መካከለኛ' : 'Medium',
        TonePitch.high => isAmharic ? 'ከፍተኛ' : 'High',
      };

  String get earPlayPhrase => isAmharic ? 'ዜማ አጫውት' : 'Play melody';
  String get earTapTones =>
      isAmharic ? 'ድምፁን ለመስማት ይንኩ' : 'Tap a tone to hear it';
  String get earListenFor => isAmharic ? 'ምን ያዳምጣሉ?' : 'What to listen for';
  String get earPhraseNote => isAmharic
      ? 'ዜማዎቹ ለልምምድ የተዘጋጁ ናቸው እንጂ መዝሙሮች አይደሉም።'
      : 'Melodies are made up for practice. They are not real mezmurs.';

  String earHint(KignitId id) => switch (id) {
        KignitId.tizitaMajor => isAmharic
            ? 'ሁሉም እርምጃዎች ሰፊ ናቸው፤ ተጠጋግተው የሚሰሙ ሁለት ድምፆች የሉም።'
            : 'Every step is wide. No two tones sound squeezed together.',
        KignitId.tizitaMinor => isAmharic
            ? 'ሁለተኛውና ሦስተኛው፣ አራተኛውና አምስተኛው ድምፆች በጣም ይቀራረባሉ።'
            : 'Two close pairs: the 2nd and 3rd tones, and the 4th and 5th.',
        KignitId.batiMajor => isAmharic
            ? 'በትልቅ ዝላይ ይጀምራል፤ መጨረሻው ድምፅ ወደ መነሻው በጣም ይጠጋል።'
            : 'Starts with a big jump, and the last tone pulls up into home.',
        KignitId.batiMinor => isAmharic
            ? 'በዝላይ ይጀምራል፤ ነገር ግን በጣም የሚቀራረቡ ድምፆች የሉትም።'
            : 'Starts with a jump, but no two tones sound squeezed together.',
        KignitId.ambassel => isAmharic
            ? 'ከመነሻው በጣም ቅርብ በሆነ ድምፅ ይጀምራል፣ ከዚያ ትልቅ ዝላይ ይከተላል።'
            : 'Opens with a tiny step up from home, then a big jump.',
        KignitId.anchihoye => isAmharic
            ? 'እንደ አምባሰል በትንሽ እርምጃ ይጀምራል፤ መሃል ላይ ግን ሌላ ትንሽ እርምጃ አለው።'
            : 'Opens like Ambassel, but has a second tiny step in the middle.',
      };

  String get earToneQuestion =>
      isAmharic ? 'ሁለተኛው ድምፅ የትኛው ነው?' : 'Which tone came second?';
  String earToneInstruction(String home) => isAmharic
      ? 'የመጀመሪያው ድምፅ ሁልጊዜ $home ነው።'
      : 'The first tone is always $home.';
  String get earKignitQuestion =>
      isAmharic ? 'ይህ የትኛው ቅኝት ነው?' : 'Which kignit is this?';
  String get earKignitInstruction => isAmharic
      ? 'ዜማው የሚጀምረውና የሚያበቃው በመነሻው ድምፅ ነው።'
      : 'The melody starts and ends on its home tone.';
  String get earCompareHint => isAmharic
      ? 'ለማነጻጸር ማንኛውንም መልስ ይንኩና ያዳምጡ።'
      : 'Tap any answer to hear it and compare.';
  String get earPlayAgain => isAmharic ? 'እንደገና አጫውት' : 'Play again';
  String get earPlaying => isAmharic ? 'በመጫወት ላይ…' : 'Playing…';
  String earCorrect(String answer) =>
      isAmharic ? 'ትክክል! $answer' : 'Correct! $answer';
  String earWrong(String answer) =>
      isAmharic ? 'ትክክለኛው መልስ፦ $answer' : 'It was $answer';
  String get earNext => isAmharic ? 'ቀጣይ' : 'Next';
  String get earSeeScore => isAmharic ? 'ውጤት እይ' : 'See score';
  String get earTryAgain => isAmharic ? 'እንደገና ሞክር' : 'Try again';
  String get earDone => isAmharic ? 'ጨርስ' : 'Done';
  String get earNewBest => isAmharic ? 'አዲስ ምርጥ ውጤት!' : 'New best score!';
  String earResult(int score) {
    if (score >= 8) {
      return isAmharic
          ? 'በጣም ጥሩ! ለሚቀጥለው ትምህርት ዝግጁ ነዎት።'
          : 'Great ears. You are ready for the next lesson.';
    }
    if (score >= 5) {
      return isAmharic
          ? 'ጥሩ ጅምር። እንደገና ሲሞክሩ ይሻሻላል።'
          : 'Good start. Another round will sharpen it.';
    }
    return isAmharic
        ? 'ቅኝቶቹን እንደገና ያዳምጡና ይሞክሩ።'
        : 'Listen to the kignits again, then give it another try.';
  }

  String get earMutedTitle => isAmharic ? 'ድምፅ አይሰማም' : 'No sound';
  String get earMutedBody =>
      isAmharic ? 'የስልክዎን የሚዲያ ድምፅ ከፍ ያድርጉ።' : "Turn up your phone's media volume.";
}
