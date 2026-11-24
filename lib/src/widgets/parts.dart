// Shared building blocks: glass panels, buttons, badges, tab bar, story rows, voice clips.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../icons.dart';
import '../models.dart';
import '../sample.dart';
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
        child: BackdropFilter(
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
                  style: body(15, w: FontWeight.w700, c: fg),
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
        Text(text.toUpperCase(), style: mono(10.5, c: context.p.muted, ls: 0.1)),
        ...trailing,
      ],
    ),
  );
}

/// Marks numbers that are sample data until mapvot-api serves them.
class SampleTag extends StatelessWidget {
  const SampleTag({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Tooltip(
      message: 'Sample data until mapvot-api serves this',
      child: CustomPaint(
        painter: _DashedBorder(p.muted, 5),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Text(
            'SAMPLE',
            style: mono(9, w: FontWeight.w700, c: p.muted),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color, this.radius);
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
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

class CcBadge extends StatelessWidget {
  const CcBadge(this.cc, this.color, {super.key, this.sm = false});
  final String cc;
  final Color color;
  final bool sm;

  @override
  Widget build(BuildContext context) {
    final d = sm ? 26.0 : 44.0;
    return Container(
      width: d,
      height: d,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        gradient: RadialGradient(
          center: const Alignment(-0.4, -0.4),
          radius: 0.8,
          colors: [Color.lerp(color, Colors.white, 0.45)!, color],
          stops: const [0, 0.7],
        ),
        border: Border.all(color: context.p.ring, width: 2),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 10, offset: const Offset(0, 4), spreadRadius: -4)],
      ),
      child: Text(
        cc,
        style: mono(sm ? 9 : 12, w: FontWeight.w700, c: Colors.white, ls: 0),
      ),
    );
  }
}

class StoryBadge extends StatelessWidget {
  const StoryBadge(this.s, {super.key});
  final Story s;
  @override
  Widget build(BuildContext context) => CcBadge(s.cc, sentColor(s.sent));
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

class TagChip extends StatelessWidget {
  const TagChip(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    height: 28,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(color: context.p.soft, borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Dot(color),
        const SizedBox(width: 6),
        Text(text, style: body(11.5, w: FontWeight.w700)),
      ],
    ),
  );
}

/// Filter chip (Search categories, Voices stories).
class Pick extends StatelessWidget {
  const Pick(this.text, {super.key, required this.on, required this.onTap});
  final String text;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: on ? p.chipOn : p.soft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: on ? p.chipOn : p.line),
      ),
      child: Tap(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Center(
            child: Text(
              text,
              style: body(13, w: FontWeight.w700, c: on ? p.chipOnFg : p.fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain panel used on solid screens (glass in light mode, soft fill in dark).
class Card2 extends StatelessWidget {
  const Card2({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 22, this.borderColor});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: p.dark ? p.soft : p.glass,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? (p.dark ? p.line : p.glassLine)),
        boxShadow: p.dark ? null : p.shadow,
      ),
      child: child,
    );
  }
}

/// Thin progress bar.
class Bar extends StatelessWidget {
  const Bar(this.pct, this.color, {super.key, this.height = 6, this.gradient});
  final double pct;
  final Color color;
  final double height;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: Container(
      height: height,
      color: context.p.soft2,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: (pct / 100).clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(color: color, gradient: gradient, borderRadius: BorderRadius.circular(height / 2)),
        ),
      ),
    ),
  );
}

enum TabId { globe, voices, pulse, none }

class Tabs extends StatelessWidget {
  const Tabs({super.key, required this.active});
  final TabId active;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    Widget t(TabId k, Ic icon, String label, Screen s) {
      final on = active == k;
      return Expanded(
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: on ? p.active : null,
            borderRadius: BorderRadius.circular(28),
            boxShadow: on ? const [BoxShadow(color: Color(0x590E2838), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -8)] : null,
          ),
          child: Tap(
            onTap: () => app.go(s),
            label: label,
            child: Center(child: Icn(icon, s: 22, color: on ? p.activeFg : p.muted)),
          ),
        ),
      );
    }

    return Positioned(
      left: 42,
      right: 42,
      bottom: MediaQuery.paddingOf(context).bottom + 20,
      child: Glass(
        radius: 34,
        padding: const EdgeInsets.all(6),
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              t(TabId.globe, Ic.globe, 'Globe', Screen.globe),
              const SizedBox(width: 4),
              t(TabId.voices, Ic.wave, 'Voices', Screen.voices),
              const SizedBox(width: 4),
              Expanded(
                child: Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
                    child: Tap(
                      onTap: () => app.go(Screen.voice),
                      label: 'Record a reaction',
                      child: Center(child: Icn(Ic.mic, s: 24, w: 2.1, color: p.onAcc)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              t(TabId.pulse, Ic.pulse, 'Pulse', Screen.pulse),
            ],
          ),
        ),
      ),
    );
  }
}

class StoryRow extends StatelessWidget {
  const StoryRow({super.key, required this.s, required this.sub, required this.onOpen});
  final Story s;
  final String sub;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      decoration: BoxDecoration(
        color: p.dark ? p.soft : p.glass,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.dark ? p.line : p.glassLine),
      ),
      child: Tap(
        onTap: onOpen,
        radius: 20,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              StoryBadge(s),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: body(13.5, w: FontWeight.w700, h: 1.3),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        Dot(sentColor(s.sent), size: 7),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(11.5, c: p.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icn(Ic.chev, s: 18, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class VoiceClip extends StatelessWidget {
  const VoiceClip({super.key, required this.v, this.story, this.compact = false, this.onOpenStory});
  final Voice v;
  final Story? story;
  final bool compact;
  final VoidCallback? onOpenStory;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final playing = app.playing == v.id;
    final inSheet = compact;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.dark || inSheet ? p.soft : p.glass,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: v.mine ? p.acc : (p.dark || inSheet ? p.line : p.glassLine)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CcBadge(v.cc, emo[v.emo]!, sm: true),
              const SizedBox(width: 8),
              Text(
                '${v.mine ? 'You' : 'Anonymous'} · ${v.cc}',
                style: body(12, w: FontWeight.w600, c: p.muted),
              ),
              const Spacer(),
              Icn(Ic.clock, s: 13, color: p.muted),
              const SizedBox(width: 4),
              Text(mmss(v.exp.difference(app.now).inMilliseconds), style: mono(11, c: p.muted, ls: 0)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
                child: Tap(
                  onTap: () => app.play(v),
                  label: playing ? 'Stop clip' : 'Play clip',
                  child: Center(child: Icn(playing ? Ic.pause : Ic.play, s: 16, color: p.onAcc)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Waveform(id: v.id, playing: playing, dur: v.dur),
              ),
              const SizedBox(width: 10),
              Text('0:${pad2(v.dur)}', style: mono(11.5, c: p.muted, ls: 0)),
            ],
          ),
          if (v.cap.isNotEmpty) ...[const SizedBox(height: 10), Text('“${v.cap}”', style: body(13.5, h: 1.45))],
          if (!compact) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TagChip(v.emo, emo[v.emo]!),
                for (final x in allInd.where((x) => v.picks.contains(x.k))) TagChip(x.t, x.c),
                if (story != null && onOpenStory != null)
                  Tap(
                    onTap: onOpenStory,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 120),
                            child: Text(
                              story!.city,
                              overflow: TextOverflow.ellipsis,
                              style: body(11.5, w: FontWeight.w700, c: p.acc),
                            ),
                          ),
                          Icn(Ic.chev, s: 12, w: 2.4, color: p.acc),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Clip waveform; fills left to right over [dur] seconds while playing.
class Waveform extends StatefulWidget {
  const Waveform({super.key, required this.id, required this.playing, required this.dur});
  final String id;
  final bool playing;
  final int dur;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.dur),
  );
  late final _bars = bars(widget.id);

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(Waveform old) {
    super.didUpdateWidget(old);
    if (widget.playing && !old.playing) _c.forward(from: 0);
    if (!widget.playing && old.playing) _c.value = 0;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return SizedBox(
      height: 30,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(painter: _WavePainter(_bars, _c.value, p.soft2, p.acc), size: Size.infinite),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.bars, this.progress, this.off, this.on);
  final List<double> bars;
  final double progress;
  final Color off, on;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 2.0;
    final w = (size.width - gap * (bars.length - 1)) / bars.length;
    for (var i = 0; i < bars.length; i++) {
      final h = size.height * bars[i];
      final x = i * (w + gap);
      final lit = (x + w / 2) / size.width < progress;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, (size.height - h) / 2, w, h), const Radius.circular(2)),
        Paint()..color = lit ? on : off,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.progress != progress || o.off != off || o.on != on;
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
              child: Text(t.msg, style: body(13, w: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Header for full screens: optional back button, title, trailing bits.
class FHead extends StatelessWidget {
  const FHead(this.title, {super.key, this.back = false, this.glassBack = false, this.trailing = const []});
  final String title;
  final bool back;
  final bool glassBack;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 14, 16, 0),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            if (back) ...[
              IconBtn(Ic.back, onTap: () => app.go(Screen.globe), label: 'Back to globe', glass: glassBack, bg: glassBack ? null : p.soft),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(title, style: display(26))),
            for (final w in trailing) ...[const SizedBox(width: 10), w],
          ],
        ),
      ),
    );
  }
}

/// Bottom padding for scroll views that sit above the tab bar.
double tabClearance(BuildContext context) => MediaQuery.paddingOf(context).bottom + 120;
