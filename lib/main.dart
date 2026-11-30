import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/history_store.dart';
import 'core/settings_store.dart';
import 'l10n/app_strings.dart';
import 'screens/detector_screen.dart';
import 'screens/history_screen.dart';
import 'screens/language_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/reference_screen.dart';
import 'screens/tuner_screen.dart';
import 'services/audio_input_service.dart';
import 'theme/kignit_theme.dart';
import 'widgets/coach_mark_overlay.dart';
import 'widgets/floating_dock.dart';
import 'widgets/grain_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final settings = SettingsStore();
  final history = HistoryStore();
  await Future.wait([settings.load(), history.load()]);

  runApp(
    KignitApp(
      settingsStore: settings,
      historyStore: history,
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
  });

  final SettingsStore settingsStore;
  final HistoryStore historyStore;
  final AudioInputService audioInputService;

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
    required this.audioInputService,
  });

  final SettingsStore settingsStore;
  final HistoryStore historyStore;
  final AudioInputService audioInputService;

  @override
  State<KignitHomeShell> createState() => _KignitHomeShellState();
}

class _KignitHomeShellState extends State<KignitHomeShell> {
  KignitTab _activeTab = KignitTab.detector;

  final GlobalKey _detGlobeKey = GlobalKey();
  final GlobalKey _refGlobeKey = GlobalKey();
  final GlobalKey _tunGlobeKey = GlobalKey();
  final GlobalKey _hisGlobeKey = GlobalKey();
  final GlobalKey _dockKey = GlobalKey();

  final GlobalKey _detRingKey = GlobalKey();
  final GlobalKey _detActionsKey = GlobalKey();

  final GlobalKey _refTonicKey = GlobalKey();
  final GlobalKey _refScaleKey = GlobalKey();

  final GlobalKey _tunGaugeKey = GlobalKey();
  final GlobalKey _tunStartKey = GlobalKey();

  final GlobalKey _hisRowKey = GlobalKey();
  final GlobalKey _hisClearKey = GlobalKey();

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
          s.dockSummaryScales,
          s.dockSummaryTuner,
          s.dockSummaryHistory,
        ],
      KignitTab.scales => [
          s.dockSummaryDetector,
          s.dockSummaryTuner,
          s.dockSummaryHistory,
        ],
      KignitTab.tuner => [
          s.dockSummaryDetector,
          s.dockSummaryScales,
          s.dockSummaryHistory,
        ],
      KignitTab.history => [
          s.dockSummaryDetector,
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
