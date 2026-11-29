import 'package:flutter/material.dart';

import '../core/settings_store.dart';
import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';
import '../widgets/grain_overlay.dart';
import '../widgets/lyre_logo.dart';

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({
    super.key,
    required this.settings,
  });

  final SettingsStore settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final c = context.kignit;
        final s = AppStrings.of(settings.isAmharic);

        return Scaffold(
          backgroundColor: c.bg,
          body: Stack(
            children: [
              Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Material(
                          color: c.card,
                          shape: CircleBorder(
                            side: BorderSide(color: c.line, width: 1),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => Navigator.of(context).pop(),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(
                                Icons.close_rounded,
                                color: c.ink,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: c.markBg,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Center(
                          child: LyreLogo(size: 56, color: c.markFg),
                        ),
                      ),
                      const SizedBox(height: 36),
                      Text(
                        'Language\nቋንቋ',
                        style: KignitTheme.display(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: c.ink,
                          height: 1.05,
                          letterSpacing: -1.6,
                        ),
                      ),
                      const SizedBox(height: 32),
                      _LanguageOptionCard(
                        title: 'English',
                        subtitle: 'CONTINUE IN ENGLISH',
                        isSelected: settings.language == AppLanguage.en,
                        isAmharicOption: false,
                        onTap: () async {
                          await settings.setLanguage(AppLanguage.en);
                          if (context.mounted) Navigator.of(context).pop();
                        },
                      ),
                      const SizedBox(height: 14),
                      _LanguageOptionCard(
                        title: 'አማርኛ',
                        subtitle: 'በአማርኛ ቀጥል',
                        isSelected: settings.language == AppLanguage.am,
                        isAmharicOption: true,
                        onTap: () async {
                          await settings.setLanguage(AppLanguage.am);
                          if (context.mounted) Navigator.of(context).pop();
                        },
                      ),
                      const SizedBox(height: 28),
                      Text(
                        s.appearanceLabel.toUpperCase(),
                        style: KignitTheme.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: c.mute,
                          letterSpacing: s.isAmharic ? 0.5 : 1.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: c.card,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: c.line, width: 1),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ThemeChoice(
                                label: s.lightModeLabel,
                                icon: Icons.light_mode_outlined,
                                selected: !settings.isDark,
                                onTap: () =>
                                    settings.setThemeMode(ThemeMode.light),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _ThemeChoice(
                                label: s.darkModeLabel,
                                icon: Icons.dark_mode_outlined,
                                selected: settings.isDark,
                                onTap: () =>
                                    settings.setThemeMode(ThemeMode.dark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LanguageOptionCard extends StatelessWidget {
  const _LanguageOptionCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.isAmharicOption,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final bool isAmharicOption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(
          color: isSelected ? c.acc : c.line,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: KignitTheme.display(
                      fontSize: isAmharicOption ? 32 : 34,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                      height: 1.1,
                      letterSpacing: isAmharicOption ? -0.3 : -1.36,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: KignitTheme.mono(
                      fontSize: isAmharicOption ? 12 : 10.5,
                      fontWeight: FontWeight.w500,
                      color: c.mute,
                      letterSpacing: isAmharicOption ? 0.2 : 1.47,
                    ),
                  ),
                ],
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.acc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: c.onAcc,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: selected ? c.acc : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? c.onAcc : c.mute,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: KignitTheme.display(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: selected ? c.onAcc : c.mute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
