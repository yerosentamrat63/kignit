import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/history_store.dart';
import 'core/settings_store.dart';
import 'l10n/app_strings.dart';
import 'screens/detector_screen.dart';
import 'screens/history_screen.dart';
import 'screens/language_screen.dart';
import 'screens/reference_screen.dart';
import 'screens/tuner_screen.dart';
import 'services/audio_input_service.dart';
import 'theme/kignit_theme.dart';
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

        return MaterialApp(
          title: 'Kignit',
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: settingsStore.themeMode,
          home: KignitHomeShell(
            settingsStore: settingsStore,
            historyStore: historyStore,
            audioInputService: audioInputService,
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

  void _openLanguageScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LanguageScreen(settings: widget.settingsStore),
      ),
    );
  }

  void _selectTab(KignitTab tab) {
    if (tab == _activeTab) return;
    // Stop any live mic stream cleanly when switching between audio tabs.
    unawaited(widget.audioInputService.stopMicStream());
    setState(() => _activeTab = tab);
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

        Widget body;
        switch (_activeTab) {
          case KignitTab.detector:
            body = DetectorScreen(
              strings: strings,
              audioInput: widget.audioInputService,
              historyStore: widget.historyStore,
              onOpenLanguage: _openLanguageScreen,
            );
          case KignitTab.scales:
            body = ReferenceScreen(
              strings: strings,
              onOpenLanguage: _openLanguageScreen,
            );
          case KignitTab.tuner:
            body = TunerScreen(
              strings: strings,
              audioInput: widget.audioInputService,
              onOpenLanguage: _openLanguageScreen,
            );
          case KignitTab.history:
            body = HistoryScreen(
              strings: strings,
              historyStore: widget.historyStore,
              onGoToDetector: () => _selectTab(KignitTab.detector),
              onOpenLanguage: _openLanguageScreen,
            );
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle.copyWith(statusBarColor: Colors.transparent),
          child: Scaffold(
            backgroundColor: c.bg,
            body: Stack(
              children: [
                Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
                Positioned.fill(child: body),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FloatingDock(
                    activeTab: _activeTab,
                    onSelect: _selectTab,
                    strings: strings,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
