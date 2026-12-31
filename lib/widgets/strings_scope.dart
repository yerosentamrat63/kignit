import 'package:flutter/widgets.dart';

import '../l10n/app_strings.dart';

/// Carries the current language to pages already open on top of the tabs, so
/// they change as soon as the user picks another language.
class StringsScope extends InheritedWidget {
  const StringsScope({super.key, required this.strings, required super.child});

  final AppStrings strings;

  /// The current language, or [fallback] when a page is shown on its own.
  static AppStrings of(BuildContext context, AppStrings fallback) =>
      context.dependOnInheritedWidgetOfExactType<StringsScope>()?.strings ??
      fallback;

  @override
  bool updateShouldNotify(StringsScope oldWidget) =>
      strings.isAmharic != oldWidget.strings.isAmharic;
}
