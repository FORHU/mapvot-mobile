// Shared building blocks: glass panels, buttons, labels and toasts.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../icons.dart';
import '../theme.dart';

/// Frosted panel over the globe.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 28, this.padding, this.blur = 18});

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: p.shadow),
      child: ClipRRect(
        borderRadius: r,
        // Grouped: every panel under the screen's BackdropGroup shares one blur pass.
        child: BackdropFilter.grouped(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: p.glass,
              borderRadius: r,
              border: Border.all(color: p.glassLine),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Tappable wrapper with an ink ripple clipped to [radius].
class Tap extends StatelessWidget {
  const Tap({super.key, required this.child, this.onTap, this.radius = 999, this.label});

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    enabled: onTap != null,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(radius), child: child),
    ),
  );
}

class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, required this.onTap, required this.label, this.size = 48, this.iconSize = 20, this.glass = false, this.bg});

  final Ic icon;
  final VoidCallback? onTap;
  final String label;
  final double size;
  final double iconSize;
  final bool glass;
  final Color? bg;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final inner = Tap(
      onTap: onTap,
      label: label,
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icn(icon, s: iconSize, color: onTap == null ? p.muted : p.fg),
        ),
      ),
    );
    if (glass) return Glass(radius: size / 2, child: inner);
    return Container(
      decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
      child: inner,
    );
  }
}

enum BtnKind { pri, ghost }

class Btn extends StatelessWidget {
  const Btn(this.text, {super.key, required this.onTap, this.icon, this.kind = BtnKind.pri, this.height = 50, this.iconRight = false});

  final String text;
  final VoidCallback? onTap;
  final Ic? icon;
  final BtnKind kind;
  final double height;
  final bool iconRight;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final pri = kind == BtnKind.pri;
    final disabled = onTap == null;
    final fg = pri ? (disabled ? p.muted : p.onAcc) : p.fg;
    final ic = icon == null ? null : Icn(icon!, s: 18, w: 2, color: fg);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: pri ? (disabled ? p.soft2 : p.acc) : p.soft,
        borderRadius: BorderRadius.circular(999),
        border: pri ? null : Border.all(color: p.line),
      ),
      child: Tap(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            // Fills the width when the parent stretches it; hugs the label inside a Row.
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (ic != null && !iconRight) ...[ic, const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: body(Fs.body, w: FontWeight.w700, c: fg),
                ),
              ),
              if (ic != null && iconRight) ...[const SizedBox(width: 8), ic],
            ],
          ),
        ),
      ),
    );
  }
}

/// Mono uppercase section label.
class Label extends StatelessWidget {
  const Label(this.text, {super.key, this.trailing = const [], this.bottom = 8});
  final String text;
  final List<Widget> trailing;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: bottom),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        Text(text.toUpperCase(), style: mono(Fs.meta, c: context.p.muted, ls: 0.1)),
        ...trailing,
      ],
    ),
  );
}

class DashedBorder extends CustomPainter {
  DashedBorder(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) => old.color != color;
}

class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class ToastView extends StatelessWidget {
  const ToastView(this.t, {super.key});
  final ToastMsg t;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(t.key),
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOut,
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, -8 * (1 - v)), child: child),
    ),
    child: Semantics(
      liveRegion: true,
      child: Glass(
        radius: 999,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icn(t.icon, s: 16, w: 2.4, color: context.p.fg),
            const SizedBox(width: 8),
            Flexible(
              child: Text(t.msg, style: body(Fs.body, w: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A country's flag emoji from its two-letter code (regional indicator letters).
String flagEmoji(String cc) {
  final c = cc.toUpperCase();
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(c)) return '';
  return String.fromCharCodes([0x1F1E6 + c.codeUnitAt(0) - 65, 0x1F1E6 + c.codeUnitAt(1) - 65]);
}

/// v4: a country as a round flag (on the globe and in the top bar): its emoji flag cropped
/// to a circle, on off-white in case the font has no glyph for it.
class RoundFlag extends StatelessWidget {
  const RoundFlag(this.cc, {super.key, required this.size});
  final String cc;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: SizedBox(
      width: size,
      height: size,
      child: ColoredBox(
        color: offWhite,
        child: OverflowBox(
          maxWidth: size * 3,
          maxHeight: size * 3,
          child: Center(
            child: Text(
              flagEmoji(cc),
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: size * 1.3, height: 1),
            ),
          ),
        ),
      ),
    ),
  );
}
