import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Every colour, radius and spacing value in the app comes from here, so the
/// design stage can restyle the app in one file.
abstract final class AppColors {
  static const Color sun = Color(0xFFF5A623);
  static const Color sunDeep = Color(0xFFE07B00);
  static const Color sky = Color(0xFF2F80ED);
  static const Color night = Color(0xFF0E1A2B);
  static const Color nightSurface = Color(0xFF16263C);
  static const Color good = Color(0xFF2E9E5B);
  static const Color warn = Color(0xFFE0A100);
  static const Color bad = Color(0xFFD64545);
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
      seedColor: AppColors.sun,
      brightness: Brightness.light,
      primary: AppColors.sunDeep,
    ),
    const SolarPalette(
      good: AppColors.good,
      warn: AppColors.warn,
      bad: AppColors.bad,
      gaugeTrack: Color(0x1F000000),
    ),
  );

  static ThemeData dark() => _build(
    ColorScheme.fromSeed(
      seedColor: AppColors.sun,
      brightness: Brightness.dark,
      primary: AppColors.sun,
      surface: AppColors.night,
    ),
    const SolarPalette(
      good: Color(0xFF52C57F),
      warn: AppColors.warn,
      bad: Color(0xFFF06A6A),
      gaugeTrack: Color(0x33FFFFFF),
    ),
  );

  static ThemeData _build(ColorScheme scheme, SolarPalette palette) {
    final bool dark = scheme.brightness == Brightness.dark;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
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
        color: dark ? AppColors.nightSurface : scheme.surfaceContainerLow,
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
