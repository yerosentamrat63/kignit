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
  String get liveInputLabel => isAmharic ? 'ቀጥታ ድምፅ' : 'Live input';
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
  String pitchDistributionLabel(int count) => isAmharic
      ? 'የተሰሙ ድምፆች · $count ኖታዎች'
      : 'Pitch distribution · $count notes';
  String toneProgressTitle(int count) => isAmharic
      ? (count >= 600 ? 'ጥሩ ናሙና · $count ኖታ' : 'ተጨማሪ ድምፅ ያስፈልጋል · $count / 900+')
      : (count >= 600 ? 'Strong sample · $count tones' : 'Low sample · $count / 900+ tones');
  String get aimLongerTip => isAmharic
      ? 'ለትክክለኛ ውጤት 900–1000+ ድምፆች እንዲሰሙ ረዘም ያለ ክፍል ይምረጡ።'
      : 'Record or select a slightly longer clip for the sharpest match.';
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
      ? 'ቀለበቱ የተገኘውን ቅኝት አምስት ኖታዎች ያሳያል።'
      : 'The ring lights the five notes of the detected kignit.';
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

  // YouTube Search, Preview & String Extractor
  String get findOnYouTubeBtn =>
      isAmharic ? 'በዩቲዩብ ፈልግ' : 'Find on YouTube';
  String get ytSearchEyebrow => isAmharic ? 'መዝሙር ፈልግ' : 'Search Mezmur';
  String get ytSearchTitleA => isAmharic ? 'በዩቲዩብ' : 'Find on';
  String get ytSearchTitleB => isAmharic ? 'ፈልግ' : 'YouTube';
  String get ytSearchHint => isAmharic
      ? 'የመዝሙር ስም ወይም ዘማሪ ይጻፉ…'
      : 'Search mezmur title or zemari…';
  String get ytModeTitle => isAmharic ? 'በመዝሙር ስም' : 'Title';
  String get ytModeZemari => isAmharic ? 'በዘማሪ' : 'Zemari';
  String ytResultsCount(int count) => isAmharic
      ? '$count ውጤቶች · ተዛማጅነት'
      : '$count ${count == 1 ? 'result' : 'results'} · Relevance';
  String get ytSearchEmptyHint => isAmharic
      ? 'ለምሳሌ፡ «አባታችን»፣ «በጌቴ ሴማኒ» ወይም የዘማሪ ስም ይፈልጉ።'
      : 'Try searching a Begena mezmur title or Zemari (e.g. "Abatachen", "Alemu Aga").';
  String get ytSelectPartHeading =>
      isAmharic ? 'የሚፈለገውን ክፍል ይምረጡ' : 'Select the part to use';
  String get ytPresetWhole => isAmharic ? 'ሙሉ መዝሙር' : 'Whole song';
  String get ytPresetFirst30 => isAmharic ? 'መጀመሪያ 30 ሰ' : 'First 30 s';
  String get ytPresetOneVerse => isAmharic ? 'አንድ አንቀጽ' : 'Middle clip';
  String get ytStartLabel => isAmharic ? 'መጀመሪያ' : 'START';
  String get ytEndLabel => isAmharic ? 'መጨረሻ' : 'END';
  String get ytSliceOnlyHint => isAmharic
      ? 'የተመረጠው ክፍል ብቻ ይወርዳል እና ይተነተናል።'
      : 'Only this selected part is downloaded and analysed.';
  String get extractStringsBtn =>
      isAmharic ? 'የበገና ክሮችን አውጣ' : 'Extract Begena Strings';
  String get useForKignitBtn =>
      isAmharic ? 'ለቅኝት መለያ ተጠቀም' : 'Use for Kignit Detection';
  String get ytLoadedFromYt => isAmharic ? 'ከዩቲዩብ' : 'From YouTube';
  String get ytDetectKignitBtn => isAmharic ? 'ቅኝቱን ለይ' : 'Detect Kignit';
  String get ytChooseAnotherClipBtn =>
      isAmharic ? 'ሌላ ክፍል ምረጥ' : 'Choose another clip';
  String get extractEyebrow => isAmharic ? 'የክር አውጪ' : 'String Extractor';
  String get extractProgressTitleA => isAmharic ? 'ክሮችን' : 'Reading';
  String get extractProgressTitleB => isAmharic ? 'በማንበብ ላይ' : 'the strings';
  String get stepDownloadClip =>
      isAmharic ? 'የተመረጠውን ክፍል በማውረድ ላይ' : 'Download the selected part';
  String get stepSeparateBegena =>
      isAmharic ? 'በገናውን ከድምፅ በመለየት ላይ' : 'Separate begena from voice';
  String get stepDetectPitches =>
      isAmharic ? 'የክሮችን ድምፅ በመለየት ላይ' : 'Detect string pitches';
  String get stepBuildNumbers =>
      isAmharic ? 'የክር ቁጥሮችን በማዘጋጀት ላይ' : 'Build string numbers';
  String get heardSoFarLabel => isAmharic ? 'እስካሁን የተሰሙ' : 'Heard so far';
  String get extractResultTitleA => isAmharic ? 'የተገኙ' : 'Strings';
  String get extractResultTitleB => isAmharic ? 'ክሮች' : 'found';
  String confidenceLabel(int pct) =>
      isAmharic ? '$pct% እርግጠኝነት' : '$pct% confidence';
  String get stringsOverTimeLabel =>
      isAmharic ? 'ክሮች በጊዜ ሂደት' : 'Strings over time';
  String get checkByEarLabel => isAmharic ? 'በጆሮ ያረጋግጡ' : 'Check by ear';
  String get invertStringsLabel =>
      isAmharic ? 'የክር ቅደም ተከተል ገልብጥ (5–1)' : 'Reverse string order (5–1)';
  String get extractWarningBanner => isAmharic
      ? 'የድምፅ ማውጣት ግምታዊ ስለሆነ፣ የተቆራረጡ መስመሮችን በጆሮ ያረጋግጡ።'
      : 'Audio extraction is an estimate — verify dashed lines by ear.';
  String get saveToLibraryBtn =>
      isAmharic ? 'ወደ መዝሙር ቤት አስቀምጥ' : 'Save to Library';
  String get savedToLibraryBtn =>
      isAmharic ? 'በመዝሙር ቤት ተቀምጧል ✓' : 'Saved to Library ✓';
}
