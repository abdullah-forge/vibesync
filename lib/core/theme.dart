import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// VibeSync colour tokens.
///
/// Modelled on Apple Music: a white page (black in dark mode), grey grouped surfaces, strong
/// titles, grey secondary text, and one purple accent for every action (vote, play, the
/// selected item). The album covers bring the rest of the colour. Ember and cobalt only ever
/// mark the two battle sides. The neutral tokens follow [dark]; the accents are the same in
/// both modes.
abstract final class C {
  /// True while the app is drawn dark. The app root sets it before it builds.
  static bool dark = false;

  static Color get bg => dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  static Color get surface => dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
  static Color get surface2 => dark ? const Color(0xFF2C2C2E) : const Color(0xFFE9E9EE);
  static Color get line => dark ? const Color(0xFF38383A) : const Color(0xFFE2E2E7);

  static Color get ink => dark ? const Color(0xFFF5F5F7) : const Color(0xFF0B0B0C);
  static Color get muted => dark ? const Color(0xFF98989F) : const Color(0xFF6E6E73);
  static Color get faint => dark ? const Color(0xFF636366) : const Color(0xFFAEAEB2);

  /// Search fields and the segmented control's track.
  static Color get fill => dark ? const Color(0x3D767680) : const Color(0x1F767680);

  /// The raised segment of a segmented control.
  static Color get knob => dark ? const Color(0xFF636366) : const Color(0xFFFFFFFF);

  /// The phone tab bar and its top hairline.
  static Color get bar => dark ? const Color(0xF0151517) : const Color(0xF7F9F9F9);
  static Color get barLine => dark ? const Color(0xFF38383A) : const Color(0xFFD1D1D6);

  // The share poster: accent ground, white type.
  static const paper = Color(0xFF7C5CFF);
  static const paperInk = Color(0xFFFFFFFF);
  static const paperMuted = Color(0xFFDCD3FF);

  static const accent = Color(0xFF7C5CFF);
  static const onAccent = Color(0xFFFFFFFF);

  static const ember = Color(0xFFFF6A1F); // battle side A
  static const cobalt = Color(0xFF3D6FF2); // battle side B
}

/// Type system: Inter, the closest free face to Apple's San Francisco. Large titles are bold
/// and slightly tight, lists are regular, secondary lines are grey.
abstract final class T {
  static TextStyle display(double size, {Color? color, FontWeight w = FontWeight.w700}) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: w,
        color: color ?? C.ink,
        height: 1.12,
        letterSpacing: -size * 0.025,
      );

  static TextStyle body(double size, {Color? color, FontWeight w = FontWeight.w400, double h = 1.35}) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: w,
        color: color ?? C.ink,
        height: h,
        letterSpacing: -size * 0.01,
      );

  /// Numbers and handles: same face, figures that line up in columns.
  static TextStyle mono(double size, {Color? color, FontWeight w = FontWeight.w500}) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: w,
        color: color ?? C.muted,
        height: 1.2,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// Layout constants.
abstract final class S {
  static const pad = 20.0;
  static const radius = 10.0;
  static const coverRadius = 8.0;
}

ThemeData buildTheme() {
  return ThemeData(
    brightness: C.dark ? Brightness.dark : Brightness.light,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    fontFamily: GoogleFonts.inter().fontFamily,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    colorScheme: (C.dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: C.accent,
      onPrimary: C.onAccent,
      surface: C.surface,
      onSurface: C.ink,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: C.accent,
      selectionColor: C.accent.withValues(alpha: 0.28),
      selectionHandleColor: C.accent,
    ),
  );
}
