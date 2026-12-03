// Design tokens from the Mapvot phone prototype (same values as mapvot-web's mapvot.css).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const neg = Color(0xFFE8553A);
const mid = Color(0xFFE2AE2A);
const pos = Color(0xFF2FBF8F);
const refute = Color(0xFFF04B4B);
const modify = Color(0xFFE2AE2A);
const support = Color(0xFF3E8EF7);
const teal = Color(0xFF14919B);
const accGrad = [Color(0xFF0B6477), Color(0xFF0AD1C8)];

class Pal extends ThemeExtension<Pal> {
  const Pal({
    required this.dark,
    required this.bg,
    required this.bgSolid,
    required this.fg,
    required this.muted,
    required this.glass,
    required this.glassLine,
    required this.surface,
    required this.soft,
    required this.soft2,
    required this.line,
    required this.acc,
    required this.onAcc,
    required this.active,
    required this.activeFg,
    required this.ring,
    required this.chipOn,
    required this.chipOnFg,
    required this.warnBg,
    required this.warnLine,
    required this.warnFg,
    required this.fade,
    required this.fadeSolid,
    required this.veil,
    required this.shadow,
    required this.pillFg,
    required this.shockFg,
    required this.matureFg,
  });

  final bool dark;
  final Gradient bg;
  final Color bgSolid, fg, muted, glass, glassLine, surface, soft, soft2, line, acc, onAcc;
  final Color active, activeFg, ring, chipOn, chipOnFg, warnBg, warnLine, warnFg;
  final Color fade, fadeSolid, veil, pillFg, shockFg, matureFg;
  final List<BoxShadow> shadow;

  static const light = Pal(
    dark: false,
    bg: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFF5F8F9), Color(0xFFE9EFF1), Color(0xFFDCE5E8)],
      stops: [0, 0.45, 1],
    ),
    bgSolid: Color(0xFFEEF3F5),
    fg: Color(0xFF0E1B26),
    muted: Color(0xFF536772),
    glass: Color(0xEDF6F9FA),
    glassLine: Color(0xF2FFFFFF),
    surface: Color(0xFFF6F9FA),
    soft: Color(0x0D0E1B26),
    soft2: Color(0x1A0E1B26),
    line: Color(0x170E1B26),
    acc: Color(0xFF0B6477),
    onAcc: Color(0xFFF7FBFB),
    active: Color(0xFFFBFDFD),
    activeFg: Color(0xFF0B6477),
    ring: Color(0xE6FFFFFF),
    chipOn: Color(0xFF0E1B26),
    chipOnFg: Color(0xFFF7FBFB),
    warnBg: Color(0x21E2AE2A),
    warnLine: Color(0x80E2AE2A),
    warnFg: Color(0xFF6B4A00),
    fade: Color(0xEBF5F8F9),
    fadeSolid: Color(0xFFF2F6F7),
    veil: Color(0x80F0F5F7),
    shadow: [BoxShadow(color: Color(0x590E2838), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -14)],
    pillFg: Color(0xFF0B6477),
    shockFg: Color(0xFFC2361C),
    matureFg: Color(0xFF0B6477),
  );

  static const darkPal = Pal(
    dark: true,
    bg: RadialGradient(center: Alignment(0, 0.1), radius: 1.1, colors: [Color(0xFF0B2233), Color(0xFF040B12)], stops: [0, 0.7]),
    bgSolid: Color(0xFF06121C),
    fg: Color(0xFFE9F5F2),
    muted: Color(0xFF9DBDC1),
    glass: Color(0xED091622),
    glassLine: Color(0x21E9F5F2),
    surface: Color(0xFF091622),
    soft: Color(0x0FE9F5F2),
    soft2: Color(0x1FE9F5F2),
    line: Color(0x299DBDC1),
    acc: Color(0xFF80ED99),
    onAcc: Color(0xFF0A2A1E),
    active: Color(0x29E9F5F2),
    activeFg: Color(0xFFE9F5F2),
    ring: Color(0x99040B12),
    chipOn: Color(0xFFE9F5F2),
    chipOnFg: Color(0xFF06111B),
    warnBg: Color(0x1AF5C85B),
    warnLine: Color(0x59F5C85B),
    warnFg: Color(0xFFF7DFA2),
    fade: Color(0xDB040B12),
    fadeSolid: Color(0xFF040B12),
    veil: Color(0x8C040B12),
    shadow: [BoxShadow(color: Color(0xB3000000), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -12)],
    pillFg: Color(0xFF7DEBE4),
    shockFg: Color(0xFFFFB3A3),
    matureFg: Color(0xFF7DEBE4),
  );

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(Pal? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PalX on BuildContext {
  Pal get p => Theme.of(this).extension<Pal>()!;
}

/* ---------------- type ---------------- */

/// Type scale: five steps about 1.27x apart, with an 11px floor so counts and
/// labels stay readable on a phone. Use weight and colour, not in-between sizes,
/// to separate roles within a step.
abstract final class Fs {
  /// Mono labels, counts, tags, chip text.
  static const double meta = 11;

  /// UI text, card titles, buttons.
  static const double body = 14;

  /// Panel headings, timers, large thumbnail text.
  static const double title = 18;

  /// Section headings.
  static const double headline = 23;

  /// The welcome headline.
  static const double display = 30;
}

/// Tests turn this off: they can't download fonts.
bool useGoogleFonts = true;

TextStyle _font(
  TextStyle Function({double? fontSize, FontWeight? fontWeight, Color? color, double? height, double? letterSpacing}) gf, {
  required double size,
  required FontWeight w,
  Color? c,
  double? h,
  double? ls,
}) => useGoogleFonts
    ? gf(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls)
    : TextStyle(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);

TextStyle display(double size, {FontWeight w = FontWeight.w700, Color? c, double h = 1.15}) =>
    _font(GoogleFonts.bricolageGrotesque, size: size, w: w, c: c, h: h, ls: -0.01 * size);

TextStyle body(double size, {FontWeight w = FontWeight.w500, Color? c, double? h}) => _font(GoogleFonts.manrope, size: size, w: w, c: c, h: h);

/// Uppercase mono labels. Pass the text already upper-cased.
TextStyle mono(double size, {FontWeight w = FontWeight.w500, Color? c, double ls = 0.08}) =>
    _font(GoogleFonts.jetBrainsMono, size: size, w: w, c: c, ls: ls * size);

ThemeData buildTheme(Pal p) {
  final base = p.dark ? ThemeData.dark() : ThemeData.light();
  return base.copyWith(
    extensions: [p],
    scaffoldBackgroundColor: p.bgSolid,
    colorScheme: base.colorScheme.copyWith(primary: p.acc, onPrimary: p.onAcc, surface: p.surface, onSurface: p.fg),
    textTheme: (useGoogleFonts ? GoogleFonts.manropeTextTheme(base.textTheme) : base.textTheme).apply(bodyColor: p.fg, displayColor: p.fg),
    splashFactory: InkRipple.splashFactory,
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.acc),
  );
}
