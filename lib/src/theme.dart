// Design tokens from the MapVot v4 phone prototype: five colours only, navy #1D3557,
// teal #0F8B8D, red #E63946, off-white #F1FAEE and light blue #A8DADC, plus their shades.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const navy = Color(0xFF1D3557);
const ink = Color(0xFF132640);
const offWhite = Color(0xFFF1FAEE);
const lightBlue = Color(0xFFA8DADC);
const neg = Color(0xFFE63946);
const mid = Color(0xFFA8DADC);
const pos = Color(0xFF0F8B8D);
const refute = Color(0xFFE63946);
const modify = Color(0xFFA8DADC);
const support = Color(0xFF0F8B8D);
const teal = Color(0xFF0F8B8D);
const accGrad = [Color(0xFF1D3557), Color(0xFF0F8B8D)];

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
      colors: [Color(0xFFF1FAEE), Color(0xFFE4F1EF), Color(0xFFD6E8E9)],
      stops: [0, 0.5, 1],
    ),
    bgSolid: Color(0xFFEAF5F0),
    fg: Color(0xFF1D3557),
    muted: Color(0xFF5B6B82),
    glass: Color(0xEBFFFFFF),
    glassLine: Color(0xF2FFFFFF),
    surface: Color(0xFFF7FBF6),
    soft: Color(0x0D1D3557),
    soft2: Color(0x1A1D3557),
    line: Color(0x171D3557),
    acc: Color(0xFF1D3557),
    onAcc: Color(0xFFFFFFFF),
    active: Color(0xFFFFFFFF),
    activeFg: Color(0xFF1D3557),
    ring: Color(0xE6FFFFFF),
    chipOn: Color(0xFF1D3557),
    chipOnFg: Color(0xFFF1FAEE),
    warnBg: Color(0x33A8DADC),
    warnLine: Color(0x99A8DADC),
    warnFg: Color(0xFF1D3557),
    fade: Color(0xEBF1FAEE),
    fadeSolid: Color(0xFFF1FAEE),
    veil: Color(0x80EAF5F0),
    shadow: [BoxShadow(color: Color(0x661D3557), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -14)],
    pillFg: Color(0xFF0E7D80),
    shockFg: Color(0xFFCE3542),
    matureFg: Color(0xFF0E7D80),
  );

  static const darkPal = Pal(
    dark: true,
    bg: RadialGradient(center: Alignment(0, 0.1), radius: 1.1, colors: [Color(0xFF1D3557), Color(0xFF132640)], stops: [0, 0.7]),
    bgSolid: Color(0xFF132640),
    fg: Color(0xFFF1FAEE),
    muted: Color(0xFFA8BFD0),
    glass: Color(0xED132640),
    glassLine: Color(0x21F1FAEE),
    surface: Color(0xFF162C4A),
    soft: Color(0x0FF1FAEE),
    soft2: Color(0x1FF1FAEE),
    line: Color(0x29A8BFD0),
    acc: Color(0xFFA8DADC),
    onAcc: Color(0xFF132640),
    active: Color(0x29F1FAEE),
    activeFg: Color(0xFFF1FAEE),
    ring: Color(0x99132640),
    chipOn: Color(0xFFF1FAEE),
    chipOnFg: Color(0xFF132640),
    warnBg: Color(0x1FA8DADC),
    warnLine: Color(0x66A8DADC),
    warnFg: Color(0xFFA8DADC),
    fade: Color(0xDB132640),
    fadeSolid: Color(0xFF132640),
    veil: Color(0x8C132640),
    shadow: [BoxShadow(color: Color(0xB30A1424), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -12)],
    pillFg: Color(0xFFA8DADC),
    shockFg: Color(0xFFEF828A),
    matureFg: Color(0xFFA8DADC),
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
