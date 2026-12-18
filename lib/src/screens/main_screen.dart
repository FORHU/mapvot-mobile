// The one screen. The globe stays behind everything, on every state; a card at the top
// grows and shrinks over it (country bar, picker, states, or where you are in a headline's
// mind map), a tapped claim or headline grows into a card right on the map, and History
// and What's trending take the globe over with their own top and bottom.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_state.dart';
import '../glyphs.dart';
import '../icons.dart';
import '../links.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/claim_card.dart';
import '../widgets/parts.dart';
import 'history_page.dart';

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
    Widget at({required Widget top, required Widget bottom, List<Widget> over = const []}) => Stack(
      children: [
        Positioned(
          left: 10,
          right: 10,
          top: mq.padding.top + 8,
          child: KeyedSubtree(key: _top, child: top),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: mq.padding.bottom + 10,
          child: KeyedSubtree(key: _bottom, child: bottom),
        ),
        ...over,
      ],
    );

    if (s == null) {
      return Stack(
        children: [
          Positioned(
            left: 10,
            right: 10,
            top: mq.padding.top + 8,
            child: KeyedSubtree(key: _top, child: const _CountryTop()),
          ),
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
        ],
      );
    }

    if (app.lens == Lens.history) {
      return at(
        top: HistoryTop(s: s),
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HistorySheet(s: s),
            const SizedBox(height: 8),
            const _LensBar(),
          ],
        ),
      );
    }

    if (app.trend != null && app.root != null) {
      return at(
        top: _TrendTop(s: s),
        bottom: _TrendSheet(s: s),
      );
    }

    return at(
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Crumbs(s: s),
          if (!app.mapOnly) ...[const SizedBox(height: 6), const _StatusFilter()],
        ],
      ),
      bottom: const _LensBar(),
      over: [if (app.cardOpen) Positioned.fill(child: _CardLayer(s: s))],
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
            style: mono(Fs.meta, w: FontWeight.w700, c: p.acc, ls: 0.1),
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
            style: display(Fs.display, w: FontWeight.w800, h: 1.04),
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
                      style: body(Fs.body, h: 1.4),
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
                style: body(Fs.body, w: FontWeight.w700, c: p.fg),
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

/// The MapVot logo: the woven globe and "Map" + "Vot". The globe is Deep teal on light and
/// Mist on dark, as the logo deck asks; "Vot" takes the theme accent.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 26});

  /// Wordmark size; the globe is about 1.15× its cap height.
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'MapVot',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/brand/mapvot-mark.svg',
            height: size * 1.15,
            colorFilter: dark ? const ColorFilter.mode(offWhite, BlendMode.srcIn) : null,
          ),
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

  /// v4: the country's round flag, as on the globe.
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
      boxShadow: const [BoxShadow(color: Color(0x401D3557), blurRadius: 6, offset: Offset(0, 2))],
    ),
    child: Semantics(
      label: cc,
      child: RoundFlag(cc, size: d - 4),
    ),
  );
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
                              style: body(Fs.body, c: p.muted),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(Fs.body, w: FontWeight.w700),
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
                        style: mono(Fs.meta, w: FontWeight.w700, c: p.muted, ls: 0),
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
                  style: body(Fs.meta, w: FontWeight.w700),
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
            Text('TODAY IN ${app.nameOf(app.cc).toUpperCase()} · LOADING…', style: mono(Fs.meta, c: p.muted)),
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
            Text("Fetching today's headlines…", style: body(Fs.meta, c: p.muted)),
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
                      Text(app.nameOf(c), style: body(Fs.body, w: FontWeight.w700)),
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
              style: body(Fs.body, w: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: body(Fs.body, c: p.muted, h: 1.45),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context);
        final columns = constraints.maxWidth >= 520 && scale.scale(13) <= 18 ? 2 : 1;
        final rowHeight = math.max(56.0, scale.scale(13) * 2.4 + 16);
        return Glass(
          radius: 22,
          padding: const EdgeInsets.all(8),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Choose a country', style: body(Fs.body, w: FontWeight.w800)),
                      ),
                      IconBtn(Ic.x, onTap: app.togglePicker, label: 'Close country picker', size: 44, iconSize: 16),
                    ],
                  ),
                ),
                Flexible(
                  child: Scrollbar(
                    child: GridView.builder(
                      key: const ValueKey('country-picker-list'),
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: rowHeight,
                        crossAxisSpacing: 4,
                        mainAxisSpacing: 4,
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final c = list[i];
                        final n = app.ofCountry(c).length;
                        final on = c == app.cc;
                        final count = app.loading
                            ? 'Loading'
                            : app.error != null && app.stories.isEmpty
                            ? 'Unavailable'
                            : n == 0
                            ? 'No issues'
                            : '$n';
                        return Semantics(
                          selected: on,
                          child: Container(
                            key: ValueKey('country-option-$c'),
                            decoration: BoxDecoration(color: on ? p.soft2 : null, borderRadius: BorderRadius.circular(14)),
                            child: Tap(
                              onTap: () => app.pickCountry(c),
                              radius: 14,
                              label:
                                  '${app.nameOf(c)}, ${app.loading || (app.error != null && app.stories.isEmpty)
                                      ? count
                                      : n == 0
                                      ? 'no issues yet'
                                      : '$n issues'}',
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Row(
                                  children: [
                                    _CcTag(c, d: 28),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        app.nameOf(c),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: body(Fs.body, w: FontWeight.w600),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(count, style: body(Fs.meta, c: p.muted)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/* ---------------- an open headline ---------------- */

/// Where you are: country › headline › claim › claim. Each step goes back there. Trending
/// and "just the map" sit at the end.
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
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Text('›', style: body(Fs.body, c: p.muted)),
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
            style: body(Fs.body, w: current ? FontWeight.w800 : FontWeight.w600, c: current ? p.fg : p.muted),
          ),
        ),
      ),
    );
    return Glass(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Row(
        children: [
          IconBtn(
            Ic.back,
            onTap: path.isEmpty && !app.cardOpen ? app.toList : app.up,
            label: path.isEmpty && !app.cardOpen ? 'Back to ${app.nameOf(s.cc)}' : 'Back one step',
            size: 36,
            iconSize: 16,
            bg: p.soft,
          ),
          const SizedBox(width: 6),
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
                      style: mono(Fs.meta, w: FontWeight.w700, c: p.muted),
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
          const SizedBox(width: 4),
          Container(
            height: 34,
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: p.line),
            ),
            child: Tap(
              onTap: app.openTrend,
              radius: 17,
              label: "What's trending on this headline",
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: Row(
                  children: [
                    Icn(Ic.pulse, s: 13, w: 2.4, color: p.acc),
                    const SizedBox(width: 4),
                    Text('Trending', style: body(Fs.meta, w: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            selected: app.mapOnly,
            child: IconBtn(
              app.mapOnly ? Ic.eye : Ic.globe,
              onTap: app.toggleMapOnly,
              label: app.mapOnly ? 'Show claims' : 'Just the map: hide every claim',
              size: 34,
              iconSize: 16,
              bg: app.mapOnly ? p.soft2 : p.soft,
            ),
          ),
        ],
      ),
    );
  }
}

/// ✓/✗ for each status: a hidden status fades its claims on the map. "Not related" starts hidden.
class _StatusFilter extends StatelessWidget {
  const _StatusFilter();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    // v3.1: a Λ or V in front of each side shows or hides all three of its statuses.
    Widget group(bool up) {
      final on = (up ? Mark.ups : Mark.downs).any((m) => !app.hidden.contains(m));
      return Semantics(
        button: true,
        toggled: on,
        label: '${on ? 'Hide' : 'Show'} all claims that ${up ? 'hold up' : 'fall'}',
        child: GestureDetector(
          key: ValueKey('sfg-${up ? 'up' : 'dn'}'),
          onTap: () => app.toggleGroup(up),
          child: Opacity(
            opacity: on ? 1 : 0.4,
            child: Container(
              width: 24,
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(color: up ? holdsUpColor : fallsColor, borderRadius: BorderRadius.circular(12)),
              child: Center(child: AvGlyph(up, s: 15, w: 3.2, color: onFillLight)),
            ),
          ),
        ),
      );
    }

    return Glass(
      radius: 18,
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final m in Mark.values) ...[
            if (m == Mark.ups.first) group(true),
            if (m == Mark.downs.first) group(false),
            Expanded(
              flex: m == Mark.unrel ? 6 : 10,
              child: Semantics(
                button: true,
                toggled: !app.hidden.contains(m),
                label: '${app.hidden.contains(m) ? 'Show' : 'Hide'} claims marked ${m.word}',
                child: GestureDetector(
                  onTap: () => app.toggleStatus(m),
                  child: Container(
                    height: 34,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: app.hidden.contains(m) ? null : m.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: app.hidden.contains(m) ? 0.45 : 1,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            StatusIcon(m, s: 13, color: app.hidden.contains(m) ? p.muted : m.tone.ink(p.dark)),
                            if (m != Mark.unrel)
                              Text(
                                m.short,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: body(
                                  Fs.meta,
                                  w: FontWeight.w800,
                                  c: app.hidden.contains(m) ? p.muted : m.tone.ink(p.dark),
                                ).copyWith(decoration: app.hidden.contains(m) ? TextDecoration.lineThrough : null),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Mind map or History.
class _LensBar extends StatelessWidget {
  const _LensBar();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    return Glass(
      radius: 24,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          // v4: the red back button sits next to Mind map / History.
          if (app.open) ...[
            Semantics(
              button: true,
              label: 'Back a level',
              child: GestureDetector(
                key: const ValueKey('lens-back'),
                onTap: app.back,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: neg, shape: BoxShape.circle),
                  child: Center(child: Icn(Ic.back, s: 17, w: 2.6, color: onFillLight)),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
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
                          style: body(Fs.body, w: FontWeight.w700, c: app.lens == l ? p.chipOnFg : p.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The open card (a claim's or the headline's), grown over the map where its pin is and
/// kept inside the free band between the top card and the lens bar.
class _CardLayer extends StatelessWidget {
  const _CardLayer({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final mq = MediaQuery.of(context);
    final root = app.root;
    final n = app.selected;
    if (root == null) return const SizedBox.shrink();
    final top = app.bandTop;
    final bottom = mq.viewInsets.bottom > 0 ? mq.size.height - mq.viewInsets.bottom - 8 : app.bandBottom;
    final w = (mq.size.width - 20).clamp(240.0, 360.0);
    final pill = n != null && app.lmin;
    final Widget child = pill
        ? ClaimPill(n: n)
        : SizedBox(
            width: w,
            child: Glass(
              radius: 22,
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 12),
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: 6),
                child: n != null ? ClaimCard(key: ValueKey('card-${n.id}'), n: n, s: s) : HeadlineCard(s: s, root: root),
              ),
            ),
          );
    return ValueListenableBuilder<Offset?>(
      valueListenable: app.anchor,
      builder: (_, at, _) => CustomSingleChildLayout(delegate: _CardPos(at, top, bottom, w), child: child),
    );
  }
}

class _CardPos extends SingleChildLayoutDelegate {
  _CardPos(this.at, this.top, this.bottom, this.w);
  final Offset? at;
  final double top, bottom, w;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: w, maxHeight: (bottom - top).clamp(120.0, c.maxHeight));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final cx = at?.dx ?? size.width / 2;
    final cy = at?.dy ?? (top + bottom) / 2;
    final x = (cx - child.width / 2).clamp(10.0, (size.width - 10 - child.width).clamp(10.0, double.infinity));
    final y = (cy - child.height / 2).clamp(top, (bottom - child.height).clamp(top, double.infinity));
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_CardPos o) => o.at != at || o.top != top || o.bottom != bottom || o.w != w;
}

/* ---------------- what's trending ---------------- */

/// Story-style bars and the header, at the top.
class _TrendTop extends StatelessWidget {
  const _TrendTop({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final root = app.root!;
    final n = 1 + trendList(root).take(5).length;
    final i = app.trend!.clamp(0, n - 1);
    return Glass(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                for (var q = 0; q < n; q++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: p.soft2, borderRadius: BorderRadius.circular(2)),
                      child: q < i
                          ? ColoredBox(color: p.fg)
                          : q == i
                          ? TweenAnimationBuilder<double>(
                              key: ValueKey('bar$i'),
                              tween: Tween(begin: 0, end: 1),
                              duration: const Duration(milliseconds: AppState.trendMs),
                              builder: (_, v, _) => FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: v,
                                child: ColoredBox(color: p.fg),
                              ),
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
                child: Center(child: Icn(Ic.pulse, s: 15, w: 2.4, color: p.onAcc)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("What's trending", style: body(Fs.body, w: FontWeight.w800)),
                    Text('${s.city}, ${s.cc} · right now', style: body(Fs.meta, c: p.muted)),
                  ],
                ),
              ),
              IconBtn(Ic.x, onTap: app.closeTrend, label: 'Close', size: 36, iconSize: 15),
            ],
          ),
        ],
      ),
    );
  }
}

/// One slide: the topic, or a trending claim. Tap the left third to go back, the rest to go on.
class _TrendSheet extends StatelessWidget {
  const _TrendSheet({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final root = app.root!;
    final L = trendList(root).take(5).toList();
    final i = app.trend!.clamp(0, L.length);
    final n = i == 0 ? null : L[i - 1];
    Widget k(String label, Widget bar, InlineSpan line) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: body(Fs.meta, w: FontWeight.w800, c: p.muted),
          ),
          const SizedBox(height: 3),
          bar,
          const SizedBox(height: 3),
          Text.rich(line, style: body(Fs.meta, c: p.muted)),
        ],
      ),
    );
    InlineSpan feel(Map<String, int> e) {
      if (sumOf(e) == 0) return const TextSpan(text: 'No voices yet');
      final t = math.max(1, sumOf(e)), top = topEmo(e);
      return TextSpan(
        children: [
          TextSpan(
            text: '$top ${(e[top]! / t * 100).round()}%',
            style: TextStyle(color: emotionTone(top).ink(context.p.dark), fontWeight: FontWeight.w800),
          ),
          TextSpan(text: ' of ${sumOf(e)} voices'),
        ],
      );
    }

    final Widget content;
    if (n == null) {
      final e = app.emoOf(root), sc = sideCount(root);
      final votes = root.all.fold<int>(0, (a, q) => a + q.total);
      content = Column(
        key: const ValueKey('t0'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'THE TOPIC',
            style: mono(Fs.meta, w: FontWeight.w700, c: p.acc),
          ),
          const SizedBox(height: 4),
          Text(
            s.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: display(Fs.title, w: FontWeight.w800, h: 1.2),
          ),
          if (s.summary.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              s.summary,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: body(Fs.meta, c: p.muted, h: 1.4),
            ),
          ],
          k('How people feel', EmoBar(e), feel(e)),
          if (L.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              app.trendingErrors.contains(s.id)
                  ? 'Trending activity unavailable.'
                  : !app.trendingData.containsKey(s.id)
                  ? 'Loading trending activity…'
                  : 'No trending claims yet.',
              style: body(Fs.meta, c: p.muted),
            ),
          ],
          k(
            'Which side the claims take',
            ShareBar([(Side.against.color, sc.against), (Side.support.color, sc.support)]),
            TextSpan(text: '${sc.against} against · ${sc.support} support · $votes votes'),
          ),
          const SizedBox(height: 8),
          Text(
            sumOf(e) == 0 ? 'No voices yet. Add your voice on a claim.' : 'Voices are mostly ${topEmo(e).toLowerCase()}.',
            style: body(Fs.body, w: FontWeight.w700, h: 1.35),
          ),
        ],
      );
    } else {
      final e = app.emoOf(n), tm = n.top;
      content = Column(
        key: ValueKey('t$i'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '#$i TRENDING${n.rising ? ' · ▲ RISING' : ''}',
            style: mono(Fs.meta, w: FontWeight.w700, c: p.acc),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              PlatIcon(n.kind, s: 15),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  n.outlet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
                ),
              ),
              Text(' · ', style: body(Fs.meta, c: p.muted)),
              SideTag(
                n.side,
                style: body(Fs.meta, w: FontWeight.w800, c: n.side.tone.ink(p.dark)),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            n.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: display(Fs.title, w: FontWeight.w800, h: 1.2),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (v, l) in [(n.hour.votes, 'votes'), (n.hour.voices, 'voices'), (n.hour.links, 'claims')])
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '+$v',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      TextSpan(text: ' $l'),
                    ],
                  ),
                  style: body(Fs.meta),
                ),
              Text('in the last hour', style: body(Fs.meta, c: p.muted)),
            ],
          ),
          if (tm != null)
            k(
              'How people vote',
              VoteBar(n, h: 6),
              TextSpan(
                children: [
                  TextSpan(
                    text: '${tm.word} ${n.topPct}%',
                    style: TextStyle(color: tm.color, fontWeight: FontWeight.w800),
                  ),
                  TextSpan(text: ' of ${n.total} votes'),
                ],
              ),
            ),
          k('How people feel', EmoBar(e), feel(e)),
          const SizedBox(height: 8),
          Text(
            '${tm == null ? 'No votes yet' : 'Most voters mark it ${tm.word.toLowerCase()}'}. ${sumOf(e) == 0 ? 'No voices yet.' : 'Voices are mostly ${topEmo(e).toLowerCase()}.'}',
            style: body(Fs.body, w: FontWeight.w700, h: 1.35),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn('See it on the map', onTap: () => app.trendGo(n.id), icon: Ic.pin, height: 38),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (_, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => app.trendStep(d.localPosition.dx < box.maxWidth / 3 ? -1 : 1),
        child: Semantics(
          label: 'Tap the left side for the previous slide, the right side for the next',
          child: Glass(
            radius: 22,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: content),
          ),
        ),
      ),
    );
  }
}
