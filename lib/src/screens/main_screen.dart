// The one screen. The globe stays behind everything; a card at the top grows and shrinks
// over it (country bar, picker, states, or where you are in a headline's mind map), and a
// dock at the bottom carries what you can do with the open headline or link.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../icons.dart';
import '../links.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/globe.dart' show MarkChip;
import '../widgets/parts.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final _top = GlobalKey();
  final _bottom = GlobalKey();

  /// Tells the globe which band of the screen is free, so it centres in it.
  void _measure() {
    if (!mounted) return;
    final app = AppScope.of(context);
    final mq = MediaQuery.of(context);
    final t = _top.currentContext?.findRenderObject() as RenderBox?;
    final b = _bottom.currentContext?.findRenderObject() as RenderBox?;
    final top = t != null && t.hasSize ? t.localToGlobal(Offset(0, t.size.height)).dy + 10 : mq.padding.top + 10;
    final bottom = b != null && b.hasSize ? b.localToGlobal(Offset.zero).dy - 10 : mq.size.height - mq.padding.bottom;
    app.setBand(top, bottom);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final mq = MediaQuery.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    if (app.welcome) {
      return Stack(
        children: [
          Positioned(
            left: 10,
            right: 10,
            bottom: mq.padding.bottom + 10,
            child: KeyedSubtree(key: _bottom, child: const _Welcome()),
          ),
        ],
      );
    }

    final s = app.story;
    final Widget top = s == null
        ? const _CountryTop()
        : app.lens == Lens.map
        ? _Crumbs(s: s)
        : _LensHead(s: s);

    return Stack(
      children: [
        Positioned(
          left: 10,
          right: 10,
          top: mq.padding.top + 8,
          child: KeyedSubtree(key: _top, child: top),
        ),
        if (s == null)
          Positioned(
            right: 12,
            bottom: mq.padding.bottom + 16,
            child: Column(
              children: [
                IconBtn(
                  app.zout ? Ic.expand : Ic.globe,
                  onTap: app.toggleZout,
                  label: app.zout ? 'Zoom back in' : 'Zoom out to the whole globe',
                  glass: true,
                ),
                const SizedBox(height: 10),
                IconBtn(Ic.home, onTap: app.goHome, label: 'Fly to ${app.nameOf(app.home)}', glass: true),
              ],
            ),
          ),
        if (s != null)
          Positioned(
            left: 10,
            right: 10,
            bottom: mq.padding.bottom + 10 + mq.viewInsets.bottom,
            child: KeyedSubtree(
              key: _bottom,
              child: _Dock(s: s),
            ),
          ),
      ],
    );
  }
}

/* ---------------- welcome ---------------- */

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final opts = app.countryCodes.toList()..sort((a, b) => app.nameOf(a).compareTo(app.nameOf(b)));
    if (!opts.contains(app.home)) opts.insert(0, app.home);
    return Glass(
      radius: 32,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Logo(),
          const SizedBox(height: 14),
          Text(
            'GLOBAL SENTIMENT OBSERVATORY',
            style: mono(10.5, w: FontWeight.w700, c: p.acc, ls: 0.1),
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: "Today's news, "),
                TextSpan(
                  text: 'felt',
                  style: TextStyle(color: p.acc),
                ),
                const TextSpan(text: ' around the world.'),
              ],
            ),
            style: display(30, w: FontWeight.w800, h: 1.04),
          ),
          const SizedBox(height: 14),
          for (final (ic, b, t) in [
            (Ic.globe, 'One screen.', 'The globe stays with you, from headline to vote.'),
            (Ic.scale, 'People judge the links.', 'Link sources for or against a headline, then give each one of six marks.'),
            (Ic.clock, 'Every issue lives 12 hours.', 'Voices vanish after 30 minutes.'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icn(ic, s: 17, color: p.acc),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$b ',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: t),
                        ],
                      ),
                      style: body(13.5, h: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: p.line),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: app.home,
                isExpanded: true,
                icon: Icn(Ic.down, s: 18, color: p.fg),
                dropdownColor: p.surface,
                borderRadius: BorderRadius.circular(18),
                style: body(15, w: FontWeight.w700, c: p.fg),
                items: [for (final c in opts) DropdownMenuItem(value: c, child: Text(app.nameOf(c)))],
                onChanged: (v) {
                  if (v != null) app.setHome(v);
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Btn('Start with ${app.nameOf(app.home)}', onTap: app.start, icon: Ic.chev, iconRight: true, height: 54),
        ],
      ),
    );
  }
}

/// The MapVot logo: the pin mark and "Map" + "Vot", with "Vot" in lime on dark and
/// deep teal on light (the theme accent), as the logo kit asks.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 26});

  /// Wordmark size; the pin is about 1.25× its cap height.
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Semantics(
      label: 'MapVot',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset('assets/brand/mapvot-mark.svg', height: size * 1.15),
          SizedBox(width: size * 0.3),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Map',
                  style: TextStyle(color: p.fg),
                ),
                TextSpan(
                  text: 'Vot',
                  style: TextStyle(color: p.acc),
                ),
              ],
            ),
            style: display(size, w: FontWeight.w800, h: 1).copyWith(letterSpacing: -0.035 * size),
          ),
        ],
      ),
    );
  }
}

/* ---------------- country bar and states ---------------- */

class _CcTag extends StatelessWidget {
  const _CcTag(this.cc, {this.d = 32});
  final String cc;
  final double d;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      width: d,
      height: d,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.fg, shape: BoxShape.circle),
      child: Text(
        cc,
        style: mono(d * 0.32, w: FontWeight.w700, c: p.bgSolid, ls: 0),
      ),
    );
  }
}

class _CountryTop extends StatelessWidget {
  const _CountryTop();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final n = app.ofCountry(app.cc).length;
    final sub = app.loading
        ? 'loading…'
        : app.error != null && app.stories.isEmpty
        ? 'offline'
        : n > 0
        ? '$n issue${n == 1 ? '' : 's'} today'
        : 'no issues yet';
    final ci = cycleInfo(app.cycle, app.now);

    final bar = Row(
      children: [
        Expanded(
          child: Glass(
            radius: 22,
            child: Tap(
              onTap: app.togglePicker,
              radius: 22,
              label: 'Change country, now ${app.nameOf(app.cc)}',
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const SizedBox(width: 6),
                    _CcTag(app.cc),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: app.nameOf(app.cc)),
                            TextSpan(
                              text: '  $sub',
                              style: body(12.5, c: p.muted),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(14, w: FontWeight.w700),
                      ),
                    ),
                    Icn(app.picker ? Ic.up : Ic.down, s: 18, color: p.fg),
                    const SizedBox(width: 14),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (ci != null) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: "Every issue's numbers reset when the 12-hour cycle ends",
            child: Glass(
              radius: 22,
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icn(Ic.clock, s: 15, color: p.muted),
                      const SizedBox(width: 6),
                      Text(
                        ci.reset,
                        style: mono(10.5, w: FontWeight.w700, c: p.muted, ls: 0),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );

    final Widget below;
    if (app.picker) {
      below = const _Picker();
    } else if (app.loading && app.stories.isEmpty) {
      below = _loading(context, app);
    } else if (app.error != null && app.stories.isEmpty) {
      below = _State(
        icon: Ic.wifi,
        bad: true,
        title: "Couldn't load today's headlines",
        text: 'Check your connection. The globe still works, and nothing you posted was lost.',
        child: Btn('Try again', onTap: app.retryLoad, icon: Ic.refresh, height: 44),
      );
    } else if (n == 0) {
      below = _empty(context, app);
    } else {
      below = Center(
        child: Glass(
          radius: 999,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icn(Ic.pin, s: 14, w: 2.2, color: p.acc),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${n > 4 ? 'Top 4 of $n' : '$n'} headline${n == 1 ? '' : 's'} around ${app.nameOf(app.cc)} · tap one',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: body(12, w: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [bar, const SizedBox(height: 8), below]);
  }

  Widget _loading(BuildContext context, AppState app) {
    final p = context.p;
    Widget bone(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: p.soft2, borderRadius: BorderRadius.circular(6)),
    );
    return Semantics(
      label: 'Loading headlines',
      child: Glass(
        radius: 24,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('TODAY IN ${app.nameOf(app.cc).toUpperCase()} · LOADING…', style: mono(10, c: p.muted)),
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    bone(40, 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [bone(double.infinity, 10), const SizedBox(height: 6), bone(120, 10)],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Text("Fetching today's headlines…", style: body(12, c: p.muted)),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, AppState app) {
    final p = context.p;
    final (la, ln) = app.centreOf(app.cc);
    final near = app.countryCodes.where((c) => c != app.cc && app.ofCountry(c).isNotEmpty).toList()
      ..sort((a, b) {
        final (a1, a2) = app.centreOf(a);
        final (b1, b2) = app.centreOf(b);
        return angDist(la, ln, a1, a2).compareTo(angDist(la, ln, b1, b2));
      });
    return _State(
      icon: Ic.pin,
      title: 'No issues in ${app.nameOf(app.cc)} yet today',
      text: near.isEmpty
          ? 'Headlines appear here as soon as outlets report a story.'
          : 'Headlines appear here as soon as outlets report a story. Nearby:',
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final c in near.take(3))
            Container(
              decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
              child: Tap(
                onTap: () => app.pickCountry(c),
                radius: 18,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CcTag(c, d: 28),
                      const SizedBox(width: 6),
                      Text(app.nameOf(c), style: body(12.5, w: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _State extends StatelessWidget {
  const _State({required this.icon, required this.title, required this.text, required this.child, this.bad = false});
  final Ic icon;
  final String title, text;
  final Widget child;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Semantics(
      liveRegion: true,
      child: Glass(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: bad ? neg.withValues(alpha: 0.14) : p.soft, shape: BoxShape.circle),
              child: Center(child: Icn(icon, s: 24, color: bad ? neg : p.acc)),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: body(15, w: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: body(12.5, c: p.muted, h: 1.45),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Picker extends StatelessWidget {
  const _Picker();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final list = app.countryCodes.toList()
      ..sort((a, b) {
        final d = app.ofCountry(b).length - app.ofCountry(a).length;
        return d != 0 ? d : app.nameOf(a).compareTo(app.nameOf(b));
      });
    return Glass(
      radius: 22,
      padding: const EdgeInsets.all(8),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
        child: GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 44,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final c = list[i];
            final n = app.ofCountry(c).length;
            final on = c == app.cc;
            return Container(
              decoration: BoxDecoration(color: on ? p.soft2 : null, borderRadius: BorderRadius.circular(14)),
              child: Tap(
                onTap: () => app.pickCountry(c),
                radius: 14,
                label: '${app.nameOf(c)}, ${n == 0 ? 'no issues yet' : '$n issues'}',
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      _CcTag(c, d: 28),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          app.nameOf(c),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: body(13, w: FontWeight.w600),
                        ),
                      ),
                      Text(n == 0 ? 'none yet' : '$n', style: body(11.5, c: p.muted)),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/* ---------------- an open headline: top cards ---------------- */

/// Where you are: country › headline › link › link. Each step goes back there.
class _Crumbs extends StatelessWidget {
  const _Crumbs({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final f = app.focus;
    final path = f == null ? const <LinkNode>[] : f.path.skip(1).toList();
    Widget sep() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text('›', style: body(14, c: p.muted)),
    );
    Widget step(String t, VoidCallback? onTap, bool current) => Flexible(
      child: Tap(
        onTap: onTap,
        radius: 8,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: body(12.5, w: current ? FontWeight.w800 : FontWeight.w600, c: current ? p.fg : p.muted),
          ),
        ),
      ),
    );
    return Glass(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
      child: Row(
        children: [
          IconBtn(
            Ic.back,
            onTap: path.isEmpty ? app.toList : app.up,
            label: path.isEmpty ? 'Back to ${app.nameOf(s.cc)}' : 'Back up one level',
            size: 36,
            iconSize: 16,
            bg: p.soft,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Tap(
                  onTap: app.toList,
                  radius: 8,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      s.cc,
                      style: mono(11, w: FontWeight.w700, c: p.muted),
                    ),
                  ),
                ),
                sep(),
                step(s.title, path.isEmpty ? null : () => app.goNode(null), path.isEmpty),
                for (var i = 0; i < path.length; i++) ...[
                  sep(),
                  step(path[i].outlet, i == path.length - 1 ? null : () => app.goNode(path[i].id), i == path.length - 1),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LensHead extends StatelessWidget {
  const _LensHead({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final c = sentColor(s.sent);
    return Glass(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconBtn(Ic.back, onTap: app.toList, label: 'Back to ${app.nameOf(s.cc)}', size: 36, iconSize: 16, bg: p.soft),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
                          child: Text(
                            s.cat.toUpperCase(),
                            style: mono(8.5, w: FontWeight.w700, c: Colors.white, ls: 0.08),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${s.city}, ${s.cc} · day ${daysRunning(s, app.now)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(11, c: p.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: body(13.5, w: FontWeight.w800, h: 1.25),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.only(left: 6), child: MoodBar(s.sent)),
        ],
      ),
    );
  }
}

/// Mood slider: tense red to hopeful green, with the story's score.
class MoodBar extends StatelessWidget {
  const MoodBar(this.sent, {super.key});
  final double sent;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Row(
      children: [
        Text('Mood', style: body(11.5, c: p.muted)),
        const SizedBox(width: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) => SizedBox(
              height: 12,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: const LinearGradient(colors: [neg, mid, pos]),
                    ),
                  ),
                  Positioned(
                    left: (sent + 1) / 2 * box.maxWidth - 5,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.fg, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Dot(sentColor(sent), size: 8),
        const SizedBox(width: 5),
        Text('${moodWord(sent)} ${fmtS(sent)}', style: body(11.5, w: FontWeight.w700)),
      ],
    );
  }
}

/* ---------------- the dock ---------------- */

class _Dock extends StatelessWidget {
  const _Dock({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final claim = app.lens == Lens.map && app.selected != null && !app.attaching && !app.rec.recording;
    final Widget ctx = app.lens == Lens.map ? _MapDock(s: s) : _HistoryDock(s: s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(duration: const Duration(milliseconds: 200), alignment: Alignment.bottomCenter, child: ctx),
        if (!claim) ...[
          const SizedBox(height: 8),
          Glass(
            radius: 24,
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                for (final (l, t, ic) in [(Lens.map, 'Mind map', Ic.branch), (Lens.history, 'History', Ic.pulse)])
                  Expanded(
                    child: Semantics(
                      selected: app.lens == l,
                      child: Container(
                        height: 40,
                        decoration: BoxDecoration(color: app.lens == l ? p.chipOn : null, borderRadius: BorderRadius.circular(20)),
                        child: Tap(
                          onTap: () => app.setLens(l),
                          radius: 20,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icn(ic, s: 15, color: app.lens == l ? p.chipOnFg : p.muted),
                              const SizedBox(width: 6),
                              Text(
                                t,
                                style: body(12.5, w: FontWeight.w700, c: app.lens == l ? p.chipOnFg : p.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DockCard extends StatelessWidget {
  const _DockCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Glass(radius: 20, padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), child: child);
}

class _MapDock extends StatelessWidget {
  const _MapDock({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.attaching) return const _Attach();
    if (app.rec.recording || app.rec.asking) return const _Recording();
    final n = app.selected;
    if (n == null) return _Overview(s: s);
    return _LinkDock(n: n);
  }
}

/// Nothing selected: the headline's mood, summary and how its links split.
class _Overview extends StatelessWidget {
  const _Overview({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final root = app.root!;
    final sc = sideCount(root);
    final voices = app.voicesOnStory(root);
    return _DockCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MoodBar(s.sent),
          if (s.summary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(s.summary, maxLines: 3, overflow: TextOverflow.ellipsis, style: body(12.5, h: 1.45)),
          ],
          const SizedBox(height: 8),
          SideBar(against: sc.against, support: sc.support),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: [
              Text(
                '${sc.against} against',
                style: body(11, w: FontWeight.w800, c: Side.against.color),
              ),
              Text('·', style: body(11, c: p.muted)),
              Text(
                '${sc.support} support',
                style: body(11, w: FontWeight.w800, c: Side.support.color),
              ),
              Text('· $voices voices on links', style: body(11, c: p.muted)),
              const SampleTag(),
            ],
          ),
          const SizedBox(height: 6),
          const _MarkLegend(),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('Tap a link to vote. Tap it again to see its own links.', style: body(11.5, c: p.muted, h: 1.35)),
              ),
              const SizedBox(width: 8),
              Btn('Link', onTap: () => app.attachOpen(), icon: Ic.plus, height: 36),
            ],
          ),
        ],
      ),
    );
  }
}

class SideBar extends StatelessWidget {
  const SideBar({super.key, required this.against, required this.support});
  final int against, support;

  @override
  Widget build(BuildContext context) {
    final t = against + support;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: t == 0
            ? ColoredBox(color: context.p.soft2)
            : Row(
                children: [
                  if (against > 0)
                    Expanded(
                      flex: against,
                      child: ColoredBox(color: Side.against.color),
                    ),
                  if (support > 0)
                    Expanded(
                      flex: support,
                      child: ColoredBox(color: Side.support.color),
                    ),
                ],
              ),
      ),
    );
  }
}

class _MarkLegend extends StatelessWidget {
  const _MarkLegend();

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 9,
    runSpacing: 4,
    children: [
      for (final m in Mark.values)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Dot(m.color),
            const SizedBox(width: 4),
            Text(
              m.word,
              style: body(10.5, w: FontWeight.w600, c: context.p.muted),
            ),
          ],
        ),
    ],
  );
}

/// A link: its six marks (one vote) or its voices, and what you can do with it.
class _LinkDock extends StatelessWidget {
  const _LinkDock({required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final voices = app.ntab == DockTab.voices;
    final clips = app.clipsOn(n);
    final canDeeper = app.lsel == n.id;
    return Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(color: p.fg, borderRadius: BorderRadius.circular(5)),
                child: Text(
                  n.kind.word.toUpperCase(),
                  style: mono(9, w: FontWeight.w700, c: p.bgSolid, ls: 0.06),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Tooltip(
                  message: 'Published in ${countryName(n.from)}',
                  child: Text(
                    n.outlet,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: body(12, w: FontWeight.w700, c: p.muted),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                n.side.word,
                style: body(12, w: FontWeight.w800, c: n.side.color),
              ),
              const Spacer(),
              if (n.url.isNotEmpty)
                IconBtn(
                  Ic.ext,
                  onTap: () => launchUrl(Uri.parse(n.url), mode: LaunchMode.externalApplication),
                  label: 'Open the source',
                  size: 32,
                  iconSize: 15,
                ),
              IconBtn(Ic.x, onTap: app.up, label: 'Close', size: 32, iconSize: 14),
            ],
          ),
          Text(
            n.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: body(14, w: FontWeight.w800, h: 1.3),
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: voices ? _Voices(key: const ValueKey('v'), n: n, clips: clips) : _Votes(key: const ValueKey('m'), n: n),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Ghost(
                      voices ? 'Votes' : '${clips.length} voice${clips.length == 1 ? '' : 's'}',
                      icon: voices ? Ic.back : Ic.play,
                      on: voices,
                      onTap: () => app.setNtab(voices ? DockTab.vote : DockTab.voices),
                    ),
                    if (canDeeper) _Ghost('${n.kids.length}', icon: Ic.branch, label: 'Open its ${n.kids.length} links', onTap: app.deeper),
                    _Ghost('', icon: Ic.mic, label: 'Record a 20-second voice on this link', onTap: app.recStart),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Btn('Link', onTap: () => app.attachOpen(), icon: Ic.plus, height: 36),
            ],
          ),
        ],
      ),
    );
  }
}

class _Ghost extends StatelessWidget {
  const _Ghost(this.text, {required this.icon, required this.onTap, this.on = false, this.label});
  final String text;
  final Ic icon;
  final VoidCallback onTap;
  final bool on;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: on ? p.soft2 : p.soft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      child: Tap(
        onTap: onTap,
        radius: 18,
        label: label ?? text,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: text.isEmpty ? 10 : 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icn(icon, s: 14, w: 2.2, color: p.fg),
              if (text.isNotEmpty) ...[const SizedBox(width: 5), Text(text, style: body(12, w: FontWeight.w700))],
            ],
          ),
        ),
      ),
    );
  }
}

class _Votes extends StatelessWidget {
  const _Votes({super.key, required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final tot = n.total == 0 ? 1 : n.total;
    Widget btn(Mark m) {
      final on = n.my == m;
      final v = n.votes(m);
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: '${m.word}: $v votes',
          child: GestureDetector(
            onTap: () => app.vote(n.id, m),
            child: Container(
              height: 44,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: on ? m.color : m.color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: on ? m.color : m.color.withValues(alpha: 0.55), width: 1.5),
              ),
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: FractionallySizedBox(
                      widthFactor: v / tot,
                      child: Container(height: 3, color: on ? Colors.white60 : m.color),
                    ),
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$v',
                          style: body(13.5, w: FontWeight.w800, c: on ? Colors.white : p.fg, h: 1.1),
                        ),
                        Text(
                          m.short,
                          maxLines: 1,
                          style: body(8.5, w: FontWeight.w800, c: on ? Colors.white : m.color),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (n.my != null) ...[
              Icn(Ic.check, s: 11, w: 2.8, color: p.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'You voted '),
                      TextSpan(
                        text: n.my!.word,
                        style: TextStyle(color: n.my!.color, fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(text: ' · tap again to undo'),
                    ],
                  ),
                  style: body(10.5, c: p.muted),
                ),
              ),
            ] else
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Tap to vote',
                        style: TextStyle(color: p.fg, fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(text: ' · pick one'),
                    ],
                  ),
                  style: body(10.5, c: p.muted),
                ),
              ),
            Text('${n.total} votes', style: body(10.5, c: p.muted)),
            if (n.sample) ...[const SizedBox(width: 6), const SampleTag()],
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final m in Mark.values.take(3)) ...[btn(m), const SizedBox(width: 4)],
            Container(width: 1, height: 30, color: p.line),
            for (final m in Mark.values.skip(3)) ...[const SizedBox(width: 4), btn(m)],
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Flexible(child: MarkChip(n)),
            const SizedBox(width: 8),
            Text('${n.by} linked it', style: body(10.5, c: p.muted)),
          ],
        ),
      ],
    );
  }
}

class _Voices extends StatelessWidget {
  const _Voices({super.key, required this.n, required this.clips});
  final LinkNode n;
  final List<LinkVoice> clips;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    if (clips.isEmpty) return Text('No voices on this link yet. Add one in 20 seconds.', style: body(12, c: p.muted));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: clips.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (_, i) => _VoiceRow(c: clips[i], playing: app.playing == clips[i].id, now: app.now),
      ),
    );
  }
}

class _VoiceRow extends StatelessWidget {
  const _VoiceRow({required this.c, required this.playing, required this.now});
  final LinkVoice c;
  final bool playing;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final st = c.state;
    final String right = switch (st) {
      ClipState.uploading => 'UPLOADING ${(c.prog * 100).round()}%',
      ClipState.failed => 'FAILED',
      ClipState.expired => 'EXPIRED',
      ClipState.live => '0:${pad2(c.dur)} · ${mmss(c.exp.difference(now).inMilliseconds)} LEFT',
    };
    final String sub = c.cap.isNotEmpty
        ? '“${c.cap}”'
        : st == ClipState.expired
        ? 'Deleted after 30 minutes. Its vote still counts.'
        : 'Voice reaction';
    return Opacity(
      opacity: st == ClipState.expired ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(color: st == ClipState.failed ? neg.withValues(alpha: 0.1) : p.soft, borderRadius: BorderRadius.circular(11)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: st == ClipState.live ? p.acc : p.soft2, shape: BoxShape.circle),
                  child: Tap(
                    onTap: st == ClipState.live ? () => app.play(c) : null,
                    label: playing ? 'Stop voice' : 'Play voice',
                    child: Center(
                      child: st == ClipState.uploading
                          ? SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2, color: p.muted))
                          : Icn(
                              st == ClipState.failed ? Ic.alert : (playing ? Ic.pause : Ic.play),
                              s: 12,
                              w: 2.2,
                              color: st == ClipState.live ? p.onAcc : p.muted,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${c.mine ? 'You' : 'Anonymous'} · ${c.cc} · '),
                            TextSpan(
                              text: c.emo,
                              style: TextStyle(color: c.color),
                            ),
                          ],
                        ),
                        style: body(11.5, w: FontWeight.w800),
                      ),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(10.5, c: p.muted),
                      ),
                      if (st == ClipState.live)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: _Progress(dur: c.dur, playing: playing),
                        ),
                      if (st == ClipState.uploading)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(value: c.prog, minHeight: 3, color: p.acc, backgroundColor: p.soft2),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(right, style: mono(9, c: st == ClipState.failed ? neg : p.muted, ls: 0.04)),
              ],
            ),
            if (st == ClipState.failed) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text('No connection. Saved on this phone.', style: body(10.5, c: p.muted)),
                  ),
                  Btn('Retry', onTap: () => app.retry(c), icon: Ic.refresh, height: 30),
                  const SizedBox(width: 6),
                  Btn('Delete', onTap: () => app.drop(c), kind: BtnKind.ghost, height: 30),
                ],
              ),
            ],
            if (c.sample && st == ClipState.live)
              const Align(
                alignment: Alignment.centerRight,
                child: Padding(padding: EdgeInsets.only(top: 4), child: SampleTag()),
              ),
          ],
        ),
      ),
    );
  }
}

/// Playback bar: fills over the clip's length while it plays.
class _Progress extends StatelessWidget {
  const _Progress({required this.dur, required this.playing});
  final int dur;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 3,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(playing),
          tween: Tween(begin: 0, end: playing ? 1 : 0),
          duration: Duration(seconds: playing ? dur : 0),
          builder: (_, v, _) => LinearProgressIndicator(value: v, color: p.acc, backgroundColor: p.soft2),
        ),
      ),
    );
  }
}

class _Recording extends StatelessWidget {
  const _Recording();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    return ListenableBuilder(
      listenable: app.rec,
      builder: (_, _) {
        final r = app.rec;
        return Glass(
          radius: 20,
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: neg, shape: BoxShape.circle),
                child: Tap(
                  onTap: r.recording ? app.recStop : null,
                  label: 'Stop recording',
                  child: Center(child: Icn(Ic.stop, s: 20, color: Colors.white)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.asking ? 'Allow the microphone…' : 'Recording…', style: body(14, w: FontWeight.w800)),
                    Text('On this link. Tap to stop. It posts with no name.', style: body(11.5, c: p.muted)),
                  ],
                ),
              ),
              Text('0:${pad2((r.left / 1000).ceil())}', style: mono(18, w: FontWeight.w700, ls: 0)),
            ],
          ),
        );
      },
    );
  }
}

class _Attach extends StatefulWidget {
  const _Attach();

  @override
  State<_Attach> createState() => _AttachState();
}

class _AttachState extends State<_Attach> {
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _go(AppState app) {
    if (app.attach(_url.text)) _url.clear();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final to = app.selected;
    return Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Link to '),
                      TextSpan(
                        text: to == null ? 'the headline' : to.outlet,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(13),
                ),
              ),
              IconBtn(Ic.x, onTap: app.attachClose, label: 'Cancel', size: 32, iconSize: 14),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(21)),
            child: Row(
              children: [
                for (final sd in Side.values)
                  Expanded(
                    child: Semantics(
                      selected: app.side == sd,
                      child: Container(
                        height: 34,
                        decoration: BoxDecoration(
                          color: app.side == sd ? p.surface : null,
                          borderRadius: BorderRadius.circular(17),
                          boxShadow: app.side == sd ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 4, offset: Offset(0, 1))] : null,
                        ),
                        child: Tap(
                          onTap: () => app.setSide(sd),
                          radius: 17,
                          child: Center(
                            child: Text(
                              sd.word,
                              style: body(12, w: FontWeight.w700, c: app.side == sd ? sd.color : p.muted),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _url,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _go(app),
                  onChanged: (_) => setState(() {}),
                  style: body(13.5),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Paste a news, YouTube, Facebook or X link',
                    hintStyle: body(13, c: p.muted),
                    filled: true,
                    fillColor: p.soft,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: p.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: p.line),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Btn('Link', onTap: _url.text.trim().isEmpty ? null : () => _go(app), height: 44),
            ],
          ),
          const SizedBox(height: 6),
          Text('Already on the map? It counts as +1 there instead of a copy.', style: body(11, c: p.muted)),
        ],
      ),
    );
  }
}

/* ---------------- history ---------------- */

const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Labels for the last week, ending with "Today".
List<String> dayLabels(DateTime now) => [
  for (var i = histDays - 1; i >= 0; i--) i == 0 ? 'Today' : _dayNames[now.subtract(Duration(days: i)).weekday - 1],
];

class _HistoryDock extends StatelessWidget {
  const _HistoryDock({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final D = history(s, app.now);
    final labels = dayLabels(app.now);
    final d = D[app.hday];
    final act = D.whereType<HistDay>().toList();
    final maxV = act.map((x) => x.vol).fold(1, (a, b) => a > b ? a : b);
    final today = act.last;
    final prev = act.length > 1 ? act[act.length - 2] : null;
    final ch = prev == null ? 0 : ((today.pos - prev.pos) * 100).round();
    String k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
    return Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: _Num('${(today.pos * 100).round()}%', 'positive today')),
              Expanded(child: _Num('${ch >= 0 ? '▲' : '▼'} ${ch.abs()}', 'points vs yesterday', color: ch >= 0 ? pos : neg)),
              Expanded(child: _Num('${daysRunning(s, app.now)}', 'day${daysRunning(s, app.now) == 1 ? '' : 's'} running')),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 130,
            child: CustomPaint(
              painter: HistoryChart(D, app.hday, labels, fg: p.fg, posC: pos, negC: neg),
              child: Semantics(label: 'Share of positive and negative votes per day over the last week'),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [_Legend(pos, 'Positive votes'), _Legend(neg, 'Negative votes'), _Legend(p.soft2, 'Reactions'), const SampleTag()],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(labels[app.hday], style: body(13, w: FontWeight.w800)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  d == null ? "The issue hadn't started" : '${(d.pos * 100).round()}% positive · ${k(d.vol)} reactions',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(12, c: p.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < histDays; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == app.hday,
                    enabled: D[i] != null,
                    label: labels[i],
                    child: GestureDetector(
                      onTap: D[i] == null ? null : () => app.setHday(i),
                      child: Container(
                        height: 60,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(color: i == app.hday ? p.soft2 : null, borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              width: 14,
                              height: D[i] == null ? 4 : 6 + D[i]!.vol / maxV * 22,
                              decoration: BoxDecoration(
                                color: D[i] == null ? p.soft2 : sentColor(D[i]!.pos * 2 - 1),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                style: body(9.5, w: FontWeight.w700, c: D[i] == null ? p.muted.withValues(alpha: 0.5) : p.muted),
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            "Counted per day. When the issue comes back tomorrow, its line carries on instead of starting over. Day ${daysRunning(s, app.now)} of this issue.",
            style: body(11, c: p.muted, h: 1.4),
          ),
        ],
      ),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.v, this.l, {this.color});
  final String v, l;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(v, style: display(20, c: color)),
      Text(l, style: body(10.5, c: context.p.muted)),
    ],
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.c, this.t);
  final Color c;
  final String t;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 3, color: c),
      const SizedBox(width: 4),
      Text(t, style: body(10.5, c: context.p.muted)),
    ],
  );
}

/// A stock-style chart of an issue's week: positive and negative share per day, with
/// reaction volume as bars along the bottom and the picked day marked.
class HistoryChart extends CustomPainter {
  HistoryChart(this.days, this.pick, this.labels, {required this.fg, required this.posC, required this.negC});
  final List<HistDay?> days;
  final int pick;
  final List<String> labels;
  final Color fg, posC, negC;

  @override
  void paint(Canvas canvas, Size size) {
    const pl = 30.0, pr = 8.0, pt = 8.0, pb = 18.0;
    final w = size.width, h = size.height;
    double xs(int i) => pl + i * (w - pl - pr) / (histDays - 1);
    double ys(double v) => pt + (1 - v) * (h - pt - pb);
    final grid = Paint()..color = fg.withValues(alpha: 0.12);
    for (final v in [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(pl, ys(v)), Offset(w - pr, ys(v)), grid);
      _text(canvas, '${(v * 100).round()}%', Offset(pl - 5, ys(v)), fg.withValues(alpha: 0.55), right: true);
    }
    final act = [
      for (var i = 0; i < days.length; i++)
        if (days[i] != null) (i, days[i]!),
    ];
    if (act.isEmpty) return;
    final maxV = act.map((e) => e.$2.vol).reduce((a, b) => a > b ? a : b);
    for (final (i, d) in act) {
      final bh = d.vol / maxV * 26;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(xs(i) - 6, ys(0) - bh, 12, bh), const Radius.circular(2)),
        Paint()..color = fg.withValues(alpha: 0.1),
      );
    }
    Path line(double Function(HistDay) f) {
      final p = Path();
      for (var j = 0; j < act.length; j++) {
        final (i, d) = act[j];
        j == 0 ? p.moveTo(xs(i), ys(f(d))) : p.lineTo(xs(i), ys(f(d)));
      }
      return p;
    }

    if (act.length > 1) {
      final area = line((d) => d.pos)
        ..lineTo(xs(act.last.$1), ys(0))
        ..lineTo(xs(act.first.$1), ys(0))
        ..close();
      canvas.drawPath(area, Paint()..color = posC.withValues(alpha: 0.12));
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      line((d) => d.neg),
      stroke
        ..color = negC
        ..strokeWidth = 2,
    );
    canvas.drawPath(
      line((d) => d.pos),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..color = posC
        ..strokeWidth = 2.4,
    );
    for (final (i, d) in act) {
      canvas.drawCircle(Offset(xs(i), ys(d.pos)), i == pick ? 4.5 : 2.5, Paint()..color = posC);
      if (i == pick) canvas.drawCircle(Offset(xs(i), ys(d.pos)), 7, Paint()..color = posC.withValues(alpha: 0.25));
    }
    for (var i = 0; i < histDays; i++) {
      _text(canvas, labels[i], Offset(xs(i), h - 7), fg.withValues(alpha: days[i] == null ? 0.35 : 0.85), bold: i == pick, centre: true);
    }
  }

  void _text(Canvas c, String t, Offset at, Color color, {bool right = false, bool centre = false, bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(fontSize: 8.5, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = right ? at.dx - tp.width : (centre ? at.dx - tp.width / 2 : at.dx);
    tp.paint(c, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(HistoryChart o) => o.days != days || o.pick != pick || o.fg != fg;
}
