import 'package:flutter/material.dart';

@immutable
class KignitColors extends ThemeExtension<KignitColors> {
  const KignitColors({
    required this.bg,
    required this.card,
    required this.card2,
    required this.ink,
    required this.mute,
    required this.acc,
    required this.onAcc,
    required this.line,
    required this.dim,
    required this.dockBg,
    required this.dockActive,
    required this.dockInactive,
    required this.dockLine,
    required this.shadow,
    required this.chip,
    required this.chipBorder,
    required this.chipTint,
    required this.dash,
    required this.seg,
    required this.track,
    required this.tick,
    required this.tickMajor,
    required this.sage,
    required this.thumb,
    required this.ring,
    required this.nonote,
    required this.dangerFg,
    required this.dangerBg,
    required this.dangerBorder,
    required this.resBg,
    required this.resTop,
    required this.bar,
    required this.markBg,
    required this.markFg,
    required this.isDark,
  });

  final Color bg;
  final Color card;
  final Color card2;
  final Color ink;
  final Color mute;
  final Color acc;
  final Color onAcc;
  final Color line;
  final Color dim;
  final Color dockBg;
  final Color dockActive;
  final Color dockInactive;
  final Color dockLine;
  final Color shadow;
  final Color chip;
  final Color chipBorder;
  final Color chipTint;
  final Color dash;
  final Color seg;
  final Color track;
  final Color tick;
  final Color tickMajor;
  final Color sage;
  final Color thumb;
  final Color ring;
  final Color nonote;
  final Color dangerFg;
  final Color dangerBg;
  final Color dangerBorder;
  final Color resBg;
  final Color resTop;
  final Color bar;
  final Color markBg;
  final Color markFg;
  final bool isDark;

  static const light = KignitColors(
    bg: Color(0xFFD8CFBC),
    card: Color(0xFFFFFBF4),
    card2: Color(0xFFF1EBDD),
    ink: Color(0xFF11120D),
    mute: Color(0xFF565449),
    acc: Color(0xFF565449),
    onAcc: Color(0xFFFFFBF4),
    line: Color.fromRGBO(17, 18, 13, 0.08),
    dim: Color(0xFF8E8776),
    dockBg: Color(0xFF565449),
    dockActive: Color(0xFFFFFBF4),
    dockInactive: Color(0xFFD8CFBC),
    dockLine: Colors.transparent,
    shadow: Color.fromRGBO(17, 18, 13, 0.22),
    chip: Color(0xFFE9E2D0),
    chipBorder: Color.fromRGBO(17, 18, 13, 0.12),
    chipTint: Color.fromRGBO(86, 84, 73, 0.12),
    dash: Color(0xFF8E8776),
    seg: Color(0xFFE3DCC9),
    track: Color(0xFFE9E2D0),
    tick: Color(0xFFB7AF9B),
    tickMajor: Color(0xFF8E8776),
    sage: Color(0xFF3F5A2B),
    thumb: Color(0xFF11120D),
    ring: Color(0xFFFFFBF4),
    nonote: Color(0xFFD1C9B4),
    dangerFg: Color(0xFFB23A2E),
    dangerBg: Color(0xFFF5DDD8),
    dangerBorder: Color(0xFFE3B3AA),
    resBg: Color(0xFFF1EBDD),
    resTop: Color(0xFFE9E2D0),
    bar: Color(0xFF8E8776),
    markBg: Color(0xFF565449),
    markFg: Color(0xFFFFFBF4),
    isDark: false,
  );

  static const dark = KignitColors(
    bg: Color(0xFF11120D),
    card: Color(0xFF1B1C16),
    card2: Color(0xFF23241C),
    ink: Color(0xFFFFFBF4),
    mute: Color(0xFFB3AC97),
    acc: Color(0xFFA29E87),
    onAcc: Color(0xFF11120D),
    line: Color.fromRGBO(255, 251, 244, 0.08),
    dim: Color(0xFF5C5A4C),
    dockBg: Color(0xFF565449),
    dockActive: Color(0xFFD8CFBC),
    dockInactive: Color(0xFFD8CFBC),
    dockLine: Color.fromRGBO(255, 251, 244, 0.14),
    shadow: Color.fromRGBO(0, 0, 0, 0.5),
    chip: Color(0xFF2B2C23),
    chipBorder: Color.fromRGBO(255, 251, 244, 0.10),
    chipTint: Color.fromRGBO(255, 251, 244, 0.09),
    dash: Color(0xFF6E6B58),
    seg: Color(0xFF2B2C23),
    track: Color(0xFF2B2C23),
    tick: Color(0xFF4A4A3C),
    tickMajor: Color(0xFF8A8670),
    sage: Color(0xFF8FB26B),
    thumb: Color(0xFFFFFBF4),
    ring: Color(0xFF1B1C16),
    nonote: Color(0xFF3A3B30),
    dangerFg: Color(0xFFF2A596),
    dangerBg: Color.fromRGBO(178, 58, 46, 0.22),
    dangerBorder: Color.fromRGBO(227, 179, 170, 0.35),
    resBg: Color(0xFF23241C),
    resTop: Color(0xFF2E2F25),
    bar: Color(0xFF6E6B58),
    markBg: Color(0xFFD8CFBC),
    markFg: Color(0xFF11120D),
    isDark: true,
  );

  @override
  KignitColors copyWith({bool? isDark}) => this;

  @override
  KignitColors lerp(ThemeExtension<KignitColors>? other, double t) {
    if (other is! KignitColors) return this;
    return t < 0.5 ? this : other;
  }
}

extension KignitThemeExt on BuildContext {
  KignitColors get kignit => Theme.of(this).extension<KignitColors>()!;
}

class KignitTheme {
  static const String displayFamily = 'BricolageGrotesque';
  static const String monoFamily = 'JetBrainsMono';
  static const List<String> ethiopicFallback = ['NotoSansEthiopic'];

  static TextStyle display({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w800,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    final normalizedWeight = switch (fontWeight) {
      FontWeight.w600 => FontWeight.w600,
      FontWeight.w700 => FontWeight.w700,
      _ => FontWeight.w800,
    };
    return TextStyle(
      fontFamily: displayFamily,
      fontFamilyFallback: ethiopicFallback,
      fontSize: fontSize,
      fontWeight: normalizedWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing ??
          (fontSize >= 26 ? -0.038 * fontSize : -0.015 * fontSize),
    );
  }

  static TextStyle mono({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    final normalizedWeight = switch (fontWeight) {
      FontWeight.w500 => FontWeight.w500,
      FontWeight.w600 || FontWeight.w700 || FontWeight.w800 => FontWeight.w700,
      _ => FontWeight.w400,
    };
    return TextStyle(
      fontFamily: monoFamily,
      fontFamilyFallback: ethiopicFallback,
      fontSize: fontSize,
      fontWeight: normalizedWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static ThemeData buildTheme(KignitColors colors) {
    final brightness = colors.isDark ? Brightness.dark : Brightness.light;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.bg,
      fontFamily: monoFamily,
      fontFamilyFallback: ethiopicFallback,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: colors.acc,
        onPrimary: colors.onAcc,
        secondary: colors.sage,
        onSecondary: colors.onAcc,
        error: colors.dangerFg,
        onError: colors.onAcc,
        surface: colors.card,
        onSurface: colors.ink,
      ),
      extensions: [colors],
    );
  }
}
