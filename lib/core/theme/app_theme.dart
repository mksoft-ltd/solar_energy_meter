import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Every colour, radius and spacing value in the app comes from here, so the
/// design stage can restyle the app in one file.
///
/// Brand: "Daylight Instrument" (store_assets/BRAND.md). The app is read in
/// direct sun, so every foreground colour clears WCAG AA (4.5:1) on the surface
/// it sits on; contrast ratios are noted beside each value. No blue anywhere:
/// the sibling app SolarWise owns sky blue.
abstract final class AppColors {
  // Dark theme + icon ground.
  static const Color meterInk = Color(0xFF17140F); // dark surface, icon ground
  static const Color inkCard = Color(0xFF25201A); // dark cards
  static const Color sunGold = Color(0xFFFFB21E); // dark primary, 10.2:1 on ink
  static const Color sunDisc = Color(0xFFFFD46B); // icon disc, highlights
  static const Color daylight = Color(0xFFF5EEE3); // dark on-surface, 15.9:1
  static const Color inkTrack = Color(0xFF4A3F30); // dark gauge track (= icon)

  // Light theme (default outdoors).
  static const Color paper = Color(0xFFFFFBF4); // light surface
  static const Color paperCard = Color(0xFFF3ECE0); // light cards
  static const Color amberInk = Color(
    0xFF9C4A00,
  ); // light primary, 6.0:1 / 5.3:1 on card
  static const Color inkText = Color(0xFF1C1813); // light on-surface, 17:1
  static const Color paperTrack = Color(0xFFE6DCCB); // light gauge track

  // Status. Light values are AA as text on paper; dark values on ink.
  static const Color goodLight = Color(0xFF1E7A46); // 5.2:1
  static const Color warnLight = Color(0xFF8A5800); // 5.9:1
  static const Color badLight = Color(0xFFB3261E); // 6.3:1; white on it 6.5:1
  static const Color goodDark = Color(0xFF5CCB8A); // 9.1:1
  static const Color warnDark = Color(0xFFF2C14E); // 10.9:1
  static const Color badDark = Color(
    0xFFD9483F,
  ); // swipe-to-delete fill; white icon 4.2:1
  static const Color errorDark = Color(0xFFFF8A80); // error text on ink, 8.1:1
}

abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

abstract final class AppRadius {
  static const double card = 20;
  static const double chip = 12;
}

/// Semantic colours that are not part of Material's ColorScheme.
@immutable
class SolarPalette extends ThemeExtension<SolarPalette> {
  const SolarPalette({
    required this.good,
    required this.warn,
    required this.bad,
    required this.gaugeTrack,
  });

  final Color good;
  final Color warn;
  final Color bad;
  final Color gaugeTrack;

  @override
  SolarPalette copyWith({
    Color? good,
    Color? warn,
    Color? bad,
    Color? gaugeTrack,
  }) => SolarPalette(
    good: good ?? this.good,
    warn: warn ?? this.warn,
    bad: bad ?? this.bad,
    gaugeTrack: gaugeTrack ?? this.gaugeTrack,
  );

  @override
  SolarPalette lerp(SolarPalette? other, double t) {
    if (other == null) return this;
    return SolarPalette(
      good: Color.lerp(good, other.good, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      bad: Color.lerp(bad, other.bad, t)!,
      gaugeTrack: Color.lerp(gaugeTrack, other.gaugeTrack, t)!,
    );
  }
}

extension SolarThemeX on BuildContext {
  SolarPalette get palette => Theme.of(this).extension<SolarPalette>()!;
}

abstract final class AppTheme {
  static ThemeData light() => _build(
    ColorScheme.fromSeed(
      seedColor: AppColors.sunGold,
      brightness: Brightness.light,
      primary: AppColors.amberInk,
      onPrimary: Colors.white,
      surface: AppColors.paper,
      onSurface: AppColors.inkText,
      error: AppColors.badLight,
    ),
    const SolarPalette(
      good: AppColors.goodLight,
      warn: AppColors.warnLight,
      bad: AppColors.badLight,
      gaugeTrack: AppColors.paperTrack,
    ),
  );

  static ThemeData dark() => _build(
    ColorScheme.fromSeed(
      seedColor: AppColors.sunGold,
      brightness: Brightness.dark,
      primary: AppColors.sunGold,
      onPrimary: AppColors.meterInk,
      surface: AppColors.meterInk,
      onSurface: AppColors.daylight,
      error: AppColors.errorDark,
    ),
    const SolarPalette(
      good: AppColors.goodDark,
      warn: AppColors.warnDark,
      bad: AppColors.badDark,
      gaugeTrack: AppColors.inkTrack,
    ),
  );

  /// Platform fonts (SF Pro / Roboto) stay: they are the most legible faces on
  /// each OS in glare. Tabular figures everywhere so the 4 Hz live readouts do
  /// not jitter sideways as digits change.
  static TextTheme _textTheme(TextTheme base) {
    const List<FontFeature> tnum = <FontFeature>[FontFeature.tabularFigures()];
    TextStyle? t(TextStyle? s) => s?.copyWith(fontFeatures: tnum);
    return base.copyWith(
      displayLarge: t(base.displayLarge),
      displayMedium: t(base.displayMedium),
      displaySmall: t(base.displaySmall),
      headlineLarge: t(base.headlineLarge),
      headlineMedium: t(base.headlineMedium),
      headlineSmall: t(base.headlineSmall),
      titleLarge: t(base.titleLarge),
      titleMedium: t(base.titleMedium),
      titleSmall: t(base.titleSmall),
      bodyLarge: t(base.bodyLarge),
      bodyMedium: t(base.bodyMedium),
      bodySmall: t(base.bodySmall),
      labelLarge: t(base.labelLarge),
      labelMedium: t(base.labelMedium),
      labelSmall: t(base.labelSmall),
    );
  }

  static ThemeData _build(ColorScheme scheme, SolarPalette palette) {
    final bool dark = scheme.brightness == Brightness.dark;
    final ThemeData base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      textTheme: _textTheme(base.textTheme),
      scaffoldBackgroundColor: scheme.surface,
      extensions: <ThemeExtension<dynamic>>[palette],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        // Icon brightness only: bar colours are the APIs Android 15
        // deprecates (edge-to-edge).
        systemOverlayStyle: dark
            ? const SystemUiOverlayStyle(
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
                systemNavigationBarIconBrightness: Brightness.light,
              )
            : const SystemUiOverlayStyle(
                statusBarIconBrightness: Brightness.dark,
                statusBarBrightness: Brightness.light,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: dark ? AppColors.inkCard : AppColors.paperCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        margin: EdgeInsets.zero,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpace.md),
      ),
    );
  }
}
