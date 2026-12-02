import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/begena_library.dart';
import 'core/history_store.dart';
import 'core/settings_store.dart';
import 'l10n/app_strings.dart';
import 'screens/detector_screen.dart';
import 'screens/history_screen.dart';
import 'screens/language_screen.dart';
import 'screens/library_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/reference_screen.dart';
import 'screens/song_detail_screen.dart';
import 'screens/tuner_screen.dart';
import 'services/analytics_service.dart';
import 'services/audio_input_service.dart';
import 'theme/kignit_theme.dart';
import 'widgets/coach_mark_overlay.dart';
import 'widgets/floating_dock.dart';
import 'widgets/grain_overlay.dart';

Future<void> _migrateLegacyPrefsIfNeeded() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('kignit-legacy-migrated') == true) return;
    if (prefs.containsKey('kignit-history')) {
      await prefs.setBool('kignit-legacy-migrated', true);
      return;
    }
    const channel = MethodChannel('com.kignit.app/audio_decoder');
    final raw = await channel.invokeMethod<Map<Object?, Object?>>('importLegacyPrefs');
    if (raw != null && raw.isNotEmpty) {
      for (final entry in raw.entries) {
        final key = entry.key as String?;
        final val = entry.value;
        if (key == null || val == null) continue;
        if (val is String) {
          await prefs.setString(key, val);
        } else if (val is bool) {
          await prefs.setBool(key, val);
        } else if (val is int) {
          await prefs.setInt(key, val);
        }
      }
      await prefs.setBool('kignit-legacy-migrated', true);
    }
  } catch (_) {
    // Non-Android / legacy app not installed.
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  await _migrateLegacyPrefsIfNeeded();

  final settings = SettingsStore();
  final history = HistoryStore();
  final library = LibraryStore();
  await Future.wait([
    settings.load(),
    history.load(),
    library.load(),
    AnalyticsService.instance.initFirebase(),
  ]);

  runApp(
    KignitApp(
      settingsStore: settings,
      historyStore: history,
      libraryStore: library,
      audioInputService: PlatformAudioInputService(),
    ),
  );
}

class KignitApp extends StatelessWidget {
  const KignitApp({
    super.key,
    required this.settingsStore,
    required this.historyStore,
    required this.audioInputService,
    this.libraryStore,
  });

  final SettingsStore settingsStore;
  final HistoryStore historyStore;
  final AudioInputService audioInputService;
  final LibraryStore? libraryStore;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settingsStore,
      builder: (context, _) {
        final lightTheme = KignitTheme.buildTheme(KignitColors.light);
        final darkTheme = KignitTheme.buildTheme(KignitColors.dark);
        final strings = AppStrings.of(settingsStore.isAmharic);

        return MaterialApp(
          title: 'Kignit',
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: settingsStore.themeMode,
          home: settingsStore.onboardingSeen
              ? KignitHomeShell(
                  settingsStore: settingsStore,
                  historyStore: historyStore,
                  libraryStore: libraryStore ?? LibraryStore(),
                  audioInputService: audioInputService,
                )
              : Builder(
                  builder: (navContext) => OnboardingScreen(
                    strings: strings,
                    themeMode: settingsStore.themeMode,
                    onSelectTheme: (mode) => settingsStore.setThemeMode(mode),
                    onComplete: () => settingsStore.completeOnboarding(),
                    onOpenLanguage: () {
                      Navigator.of(navContext).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              LanguageScreen(settings: settingsStore),
                        ),
                      );
                    },
                  ),
                ),
        );
      },
    );
  }
}

class KignitHomeShell extends StatefulWidget {
  const KignitHomeShell({
    super.key,
    required this.settingsStore,
    required this.historyStore,
    required this.libraryStore,
    required this.audioInputService,
  });

  final SettingsStore settingsStore;
  final HistoryStore historyStore;
  final LibraryStore libraryStore;
  final AudioInputService audioInputService;

  @override
  State<KignitHomeShell> createState() => _KignitHomeShellState();
}

class _KignitHomeShellState extends State<KignitHomeShell> {
  KignitTab _activeTab = KignitTab.detector;
  BegenaSong? _tunerTargetSong;

  final GlobalKey _detGlobeKey = GlobalKey();
  final GlobalKey _libGlobeKey = GlobalKey();
  final GlobalKey _refGlobeKey = GlobalKey();
  final GlobalKey _tunGlobeKey = GlobalKey();
  final GlobalKey _hisGlobeKey = GlobalKey();
  final GlobalKey _dockKey = GlobalKey();

  final GlobalKey _detRingKey = GlobalKey();
  final GlobalKey _detActionsKey = GlobalKey();

  final GlobalKey _libSearchKey = GlobalKey();
  final GlobalKey _libSetlistsKey = GlobalKey();

  final GlobalKey _refTonicKey = GlobalKey();
  final GlobalKey _refScaleKey = GlobalKey();

  final GlobalKey _tunGaugeKey = GlobalKey();
  final GlobalKey _tunStartKey = GlobalKey();

  final GlobalKey _hisRowKey = GlobalKey();
  final GlobalKey _hisClearKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (!widget.libraryStore.loaded) {
      unawaited(widget.libraryStore.load());
    }
  }

  void _openLanguageScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LanguageScreen(settings: widget.settingsStore),
      ),
    );
  }

  void _selectTab(KignitTab tab) {
    if (tab == _activeTab) return;
    setState(() => _activeTab = tab);
    AnalyticsService.instance.logTabView(tab.name);
  }

  void _tuneForSong(BegenaSong song) {
    setState(() {
      _tunerTargetSong = song;
      _activeTab = KignitTab.tuner;
    });
    AnalyticsService.instance.logTabView(KignitTab.tuner.name);
  }

  bool _shouldShowCoachMarks() {
    if (widget.settingsStore.isCoachSeen(_activeTab.name)) return false;
    if (_activeTab == KignitTab.history &&
        widget.historyStore.entries.isEmpty) {
      return false;
    }
    return true;
  }

  List<CoachMarkStep> _buildCoachSteps(AppStrings s) {
    final dockRows = switch (_activeTab) {
      KignitTab.detector => [
          s.dockSummaryLibrary,
          s.dockSummaryScales,
          s.dockSummaryTuner,
          s.dockSummaryHistory,
        ],
      KignitTab.library => [
          s.dockSummaryDetector,
          s.dockSummaryScales,
          s.dockSummaryTuner,
          s.dockSummaryHistory,
        ],
      KignitTab.scales => [
          s.dockSummaryDetector,
          s.dockSummaryLibrary,
          s.dockSummaryTuner,
          s.dockSummaryHistory,
        ],
      KignitTab.tuner => [
          s.dockSummaryDetector,
          s.dockSummaryLibrary,
          s.dockSummaryScales,
          s.dockSummaryHistory,
        ],
      KignitTab.history => [
          s.dockSummaryDetector,
          s.dockSummaryLibrary,
          s.dockSummaryScales,
          s.dockSummaryTuner,
        ],
    };

    final tabSpecific = switch (_activeTab) {
      KignitTab.detector => [
          CoachMarkStep(
            targetKey: _detRingKey,
            title: s.coachDetRingTitle,
            body: s.coachDetRingBody,
            borderRadius: 44,
            padding: 10,
          ),
          CoachMarkStep(
            targetKey: _detActionsKey,
            title: s.coachDetActionTitle,
            body: s.coachDetActionBody,
            borderRadius: 30,
            padding: 8,
          ),
        ],
      KignitTab.library => [
          CoachMarkStep(
            targetKey: _libSearchKey,
            title: s.coachLibSearchTitle,
            body: s.coachLibSearchBody,
            borderRadius: 26,
            padding: 6,
          ),
          CoachMarkStep(
            targetKey: _libSetlistsKey,
            title: s.coachLibSetlistsTitle,
            body: s.coachLibSetlistsBody,
            borderRadius: 26,
            padding: 6,
          ),
        ],
      KignitTab.scales => [
          CoachMarkStep(
            targetKey: _refTonicKey,
            title: s.coachRefTonicTitle,
            body: s.coachRefTonicBody,
            borderRadius: 24,
            padding: 4,
          ),
          CoachMarkStep(
            targetKey: _refScaleKey,
            title: s.coachRefScaleTitle,
            body: s.coachRefScaleBody,
            borderRadius: 26,
            padding: 4,
          ),
        ],
      KignitTab.tuner => [
          CoachMarkStep(
            targetKey: _tunGaugeKey,
            title: s.coachTunGaugeTitle,
            body: s.coachTunGaugeBody,
            borderRadius: 28,
            padding: 8,
          ),
          CoachMarkStep(
            targetKey: _tunStartKey,
            title: s.coachTunStartTitle,
            body: s.coachTunStartBody,
            borderRadius: 36,
            padding: 6,
          ),
        ],
      KignitTab.history => [
          CoachMarkStep(
            targetKey: _hisRowKey,
            title: s.coachHisRowTitle,
            body: s.coachHisRowBody,
            borderRadius: 20,
            padding: 4,
          ),
          CoachMarkStep(
            targetKey: _hisClearKey,
            title: s.coachHisClearTitle,
            body: s.coachHisClearBody,
            borderRadius: 26,
            padding: 6,
          ),
        ],
    };

    if (_activeTab == KignitTab.detector) {
      return [
        ...tabSpecific,
        CoachMarkStep(
          targetKey: _dockKey,
          title: s.coachDockTitle,
          summaryRows: dockRows,
          borderRadius: 38,
          padding: 4,
        ),
        CoachMarkStep(
          targetKey: _detGlobeKey,
          title: s.coachLangTitle,
          body: s.coachLangBody,
          borderRadius: 28,
          padding: 6,
        ),
      ];
    }

    return tabSpecific;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.settingsStore, widget.historyStore]),
      builder: (context, _) {
        final c = context.kignit;
        final strings = AppStrings.of(widget.settingsStore.isAmharic);

        final overlayStyle = c.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark;

        final showCoach = _shouldShowCoachMarks();

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle.copyWith(statusBarColor: Colors.transparent),
          child: Scaffold(
            backgroundColor: c.bg,
            body: Stack(
              children: [
                Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
                Positioned.fill(
                  child: IndexedStack(
                    index: _activeTab.index,
                    children: [
                      DetectorScreen(
                        strings: strings,
                        audioInput: widget.audioInputService,
                        historyStore: widget.historyStore,
                        onOpenLanguage: _openLanguageScreen,
                        isTabActive: _activeTab == KignitTab.detector,
                        globeKey: _detGlobeKey,
                        ringKey: _detRingKey,
                        actionsKey: _detActionsKey,
                      ),
                      LibraryScreen(
                        libraryStore: widget.libraryStore,
                        strings: strings,
                        onOpenLanguage: _openLanguageScreen,
                        onTuneForSong: _tuneForSong,
                        globeKey: _libGlobeKey,
                        searchKey: _libSearchKey,
                        setlistsKey: _libSetlistsKey,
                      ),
                      ReferenceScreen(
                        strings: strings,
                        onOpenLanguage: _openLanguageScreen,
                        globeKey: _refGlobeKey,
                        tonicKey: _refTonicKey,
                        scaleCardKey: _refScaleKey,
                      ),
                      TunerScreen(
                        strings: strings,
                        audioInput: widget.audioInputService,
                        onOpenLanguage: _openLanguageScreen,
                        isTabActive: _activeTab == KignitTab.tuner,
                        targetSong: _tunerTargetSong,
                        onClearTargetSong: () =>
                            setState(() => _tunerTargetSong = null),
                        onTapTargetSong: (song) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SongDetailScreen(
                                songId: song.id,
                                libraryStore: widget.libraryStore,
                                strings: strings,
                                onTuneForSong: _tuneForSong,
                              ),
                            ),
                          );
                        },
                        globeKey: _tunGlobeKey,
                        gaugeKey: _tunGaugeKey,
                        startKey: _tunStartKey,
                      ),
                      HistoryScreen(
                        strings: strings,
                        historyStore: widget.historyStore,
                        onGoToDetector: () => _selectTab(KignitTab.detector),
                        onOpenLanguage: _openLanguageScreen,
                        globeKey: _hisGlobeKey,
                        clearKey: _hisClearKey,
                        firstRowKey: _hisRowKey,
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FloatingDock(
                    activeTab: _activeTab,
                    onSelect: _selectTab,
                    strings: strings,
                    dockKey: _dockKey,
                  ),
                ),
                if (showCoach)
                  CoachMarkOverlay(
                    key: ValueKey('coach-${_activeTab.name}'),
                    steps: _buildCoachSteps(strings),
                    strings: strings,
                    onFinish: () =>
                        widget.settingsStore.markCoachSeen(_activeTab.name),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
