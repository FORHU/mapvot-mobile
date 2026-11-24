// Welcome, globe home with the story deck, expanded story, settings.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../icons.dart';
import '../models.dart';
import '../sample.dart';
import '../theme.dart';
import '../widgets/parts.dart';

/* ---------------- welcome ---------------- */

class CountrySelect extends StatelessWidget {
  const CountrySelect({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    return Container(
      height: 50,
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: app.home,
          isExpanded: true,
          dropdownColor: p.surface,
          borderRadius: BorderRadius.circular(16),
          icon: Icn(Ic.down, s: 18, color: p.muted),
          style: body(14, w: FontWeight.w700, c: p.fg),
          hint: Text(label),
          items: [for (final e in countryOptions) DropdownMenuItem(value: e.key, child: Text(e.value.$1))],
          onChanged: (v) {
            if (v == null) return;
            app.setPrefs(home: v);
            if (app.screen != Screen.welcome) app.toast('Home set to ${countryName(v)}', Ic.home);
          },
        ),
      ),
    );
  }
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final pad = MediaQuery.paddingOf(context);
    void enter() {
      app.setPrefs(welcomed: true);
      app.go(Screen.globe);
      Future.delayed(const Duration(milliseconds: 50), app.flyHome);
      app.toast('Starting with ${countryName(app.home)}. Change it in Settings.', Ic.home);
    }

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.fade.withValues(alpha: 0), p.fade, p.fadeSolid],
                  stops: const [0.3, 0.56, 0.76],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: pad.top + 14,
          right: 18,
          child: Glass(
            radius: 999,
            child: Tap(
              onTap: enter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text('Skip', style: body(13, w: FontWeight.w700)),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: pad.top + 60,
          bottom: 0,
          // Bottom-aligned; scrolls on short screens.
          child: SingleChildScrollView(
            reverse: true,
            padding: EdgeInsets.fromLTRB(24, 0, 24, pad.bottom + 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icn(Ic.globe, s: 14, color: p.acc),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text('GLOBAL SENTIMENT OBSERVATORY', style: mono(11, c: p.acc)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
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
                  style: display(36, w: FontWeight.w800, h: 1.02).copyWith(letterSpacing: -0.9),
                ),
                const SizedBox(height: 14),
                const _Rule(Ic.clock, 'Every story lives 12 hours', 'Then the globe wipes clean for a new cycle'),
                const SizedBox(height: 8),
                const _Rule(Ic.mic, 'Voices vanish in 30 minutes', '20 seconds, no name, no permanent record'),
                const SizedBox(height: 8),
                const _Rule(Ic.shield, 'No likes, no followers', 'Disagree with evidence, not comments'),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icn(Ic.home, s: 18, color: p.fg),
                    const SizedBox(width: 10),
                    const Expanded(child: CountrySelect(label: 'Your country')),
                  ],
                ),
                const SizedBox(height: 14),
                Btn('Start with ${countryName(app.home)}', onTap: enter, icon: Ic.arrow, iconRight: true),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.icon, this.t, this.d);
  final Ic icon;
  final String t, d;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: p.soft2, borderRadius: BorderRadius.circular(10)),
          child: Center(child: Icn(icon, s: 17, color: p.acc)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t, style: body(13.5, w: FontWeight.w700)),
              Text(d, style: body(12, c: p.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

/* ---------------- globe home ---------------- */

class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.s, required this.onOpen});
  final Story s;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final live = app.voices.where((v) => v.storyId == s.id).length;
    final fresh = app.now.difference(s.updatedAt).inMinutes < 45;
    // Where "now" sits on the first-report → now line, across the 12-hour cycle.
    final start = app.cycle?.startsAt ?? s.firstAt;
    final end = app.cycle?.endsAt ?? s.firstAt.add(const Duration(hours: 12));
    final span = end.difference(start).inMilliseconds;
    final at = span <= 0 ? 0.5 : (app.now.difference(start).inMilliseconds / span).clamp(0.08, 0.92);
    return Glass(
      radius: 28,
      child: Tap(
        onTap: onOpen,
        radius: 28,
        label: '${s.title}. Open story',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  StoryBadge(s),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: body(15, w: FontWeight.w800, h: 1.25),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: const Color(0x290AD1C8),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0x590AD1C8)),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              s.cat,
                              style: body(10.5, w: FontWeight.w700, c: p.pillFg),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${s.n}', style: mono(17, w: FontWeight.w700, ls: 0)),
                      Text(s.n == 1 ? 'article' : 'articles', style: body(11, c: p.muted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icn(Ic.nav, s: 13, color: p.acc),
                  const SizedBox(width: 5),
                  Flexible(
                    flex: 3,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: clock(s.firstAt),
                            style: TextStyle(color: p.fg, fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' first report'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: body(12, c: p.muted),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: _Dash(at.toDouble())),
                  const SizedBox(width: 10),
                  Icn(Ic.pin, s: 13, color: p.acc),
                  const SizedBox(width: 5),
                  Flexible(
                    flex: 3,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: s.city,
                            style: TextStyle(color: p.fg, fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' now'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: body(12, c: p.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    Icn(Ic.gauge, s: 22, color: p.fg),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mood',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(13, w: FontWeight.w800, h: 1.25),
                          ),
                          Text(
                            '${moodWord(s.sent)} · ${fmtS(s.sent)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(11.5, c: p.muted, h: 1.25),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          Text(
                            '$live live',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(13, w: FontWeight.w800, h: 1.25),
                          ),
                          Text('voices', maxLines: 1, style: body(11.5, c: p.muted, h: 1.25)),
                        ],
                      ),
                    ),
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.line),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(fresh ? 'Rising' : 'Steady', style: body(12.5, w: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dash extends StatelessWidget {
  const _Dash(this.at);
  final double at;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return LayoutBuilder(
      builder: (_, b) {
        return SizedBox(
          height: 10,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 4,
                child: CustomPaint(size: Size(b.maxWidth, 2), painter: _DashPainter(p.soft2)),
              ),
              Positioned(
                left: b.maxWidth * at - 5,
                top: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: p.acc,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: p.ring, spreadRadius: 3)],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.c);
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = c;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 3, 2), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.c != c;
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _topKey = GlobalKey();
  PageController? _pc;
  double _pcWidth = 0;
  bool _programmatic = false;

  @override
  void dispose() {
    _pc?.dispose();
    super.dispose();
  }

  void _reportTop() {
    final box = _topKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    AppScope.of(context).setFreeTop((bottom + 8).roundToDouble());
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final pad = MediaQuery.paddingOf(context);
    final deck = app.deck;
    final idx = deck.indexWhere((x) => x.id == app.story?.id).clamp(0, deck.isEmpty ? 0 : deck.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportTop());

    // Keep the deck on the selected story (pin taps, search, first load).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pc = _pc;
      if (pc == null || !pc.hasClients || deck.isEmpty) return;
      final cur = pc.page?.round() ?? idx;
      if (cur != idx && !pc.position.isScrollingNotifier.value) {
        _programmatic = true;
        pc.animateToPage(idx, duration: const Duration(milliseconds: 350), curve: Curves.easeOut).whenComplete(() => _programmatic = false);
      }
    });

    return Stack(
      children: [
        Positioned(
          top: pad.top + 12,
          left: 0,
          right: 0,
          child: Column(
            key: _topKey,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    IconBtn(Ic.grid, onTap: () => app.setSheet(Sheet.settings), label: 'Settings and map options', glass: true, size: 52),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Glass(
                        radius: 26,
                        child: Tap(
                          onTap: () => app.go(Screen.search),
                          child: SizedBox(
                            height: 52,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              child: Row(
                                children: [
                                  Icn(Ic.search, s: 18, color: p.muted),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Search stories, cities, countries',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: body(14, c: p.muted),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (deck.isNotEmpty) ...[
                LayoutBuilder(
                  builder: (context, box) {
                    final w = box.maxWidth;
                    if (_pc == null || _pcWidth != w) {
                      _pc?.dispose();
                      _pcWidth = w;
                      _pc = PageController(initialPage: idx, viewportFraction: (w - 32 + 10) / w);
                    }
                    // The deck takes the height of the card with the longest headline, laid out
                    // invisibly at page width, so text size and font never clip a card.
                    final probe = deck.reduce((a, b) => b.title.length > a.title.length ? b : a);
                    return Stack(
                      children: [
                        IgnorePointer(
                          child: Opacity(
                            opacity: 0,
                            child: ExcludeSemantics(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: StoryCard(s: probe, onOpen: () {}),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: PageView.builder(
                            controller: _pc,
                            itemCount: deck.length,
                            padEnds: true,
                            onPageChanged: (i) {
                              // Swiping the deck selects the card that snaps into place.
                              if (_programmatic) return;
                              if (deck[i].id != app.story?.id) app.selectStory(deck[i].id);
                            },
                            itemBuilder: (_, i) => Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: StoryCard(
                                  s: deck[i],
                                  onOpen: () {
                                    if (deck[i].id != app.story?.id) {
                                      app.selectStory(deck[i].id);
                                    } else {
                                      app.setSheet(Sheet.story);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                Tap(
                  onTap: () => app.setSheet(Sheet.story),
                  label: 'Expand story',
                  radius: 14,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                    child: Column(
                      children: [
                        Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(color: p.fg.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${idx + 1} / ${deck.length} · TOP STORIES',
                          style: mono(10, c: p.muted).copyWith(shadows: [Shadow(color: p.fadeSolid, blurRadius: 8)]),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Glass(
                    radius: 28,
                    padding: const EdgeInsets.all(18),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        app.loading
                            ? "Loading this cycle's stories…"
                            : app.error != null
                            ? "Couldn't load stories (${app.error}). Retrying…"
                            : 'No stories in this cycle yet.',
                        textAlign: TextAlign.center,
                        style: body(13, c: p.muted),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: pad.bottom + 120,
          child: Column(
            children: [
              IconBtn(
                Ic.replay,
                onTap: deck.isEmpty ? null : () => app.go(Screen.replay),
                label: 'Today in 60 seconds',
                glass: true,
                size: 52,
                iconSize: 21,
              ),
              const SizedBox(height: 12),
              IconBtn(
                Ic.home,
                onTap: () {
                  app.flyHome();
                  app.toast('Back to ${countryName(app.home)}', Ic.home);
                },
                label: 'Fly to your country',
                glass: true,
                size: 52,
                iconSize: 21,
              ),
            ],
          ),
        ),
        const Tabs(active: TabId.globe),
      ],
    );
  }
}

/* ---------------- expanded story ---------------- */

void openVoices(AppState app, String storyId) {
  app.setVf(storyId);
  app.go(Screen.voices);
}

Future<void> openUrl(String url) async {
  final u = Uri.tryParse(url);
  if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
}

class StorySheet extends StatelessWidget {
  const StorySheet({super.key, required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final pad = MediaQuery.paddingOf(context);
    final rated = s.ratings;
    // Share of readers who picked each indicator. Older APIs send no ratings: fall back to sample bars.
    final inds = rated != null
        ? [for (final x in allInd) IndPct(x, rated.total > 0 ? ((rated.counts[x.k] ?? 0) / rated.total * 100).round() : 0)]
        : sampleIndicators(s, app.myPicks[s.id] ?? const []);
    final org = origins(s, app.stories);
    final vs = app.voices.where((v) => v.storyId == s.id).toList();
    final meta = [
      '${s.n} article${s.n == 1 ? '' : 's'}',
      '${s.outlets} outlet${s.outlets == 1 ? '' : 's'}',
      'Updated ${minsAgo(s.updatedAt, app.now)}',
    ];

    return Positioned(
      top: pad.top + 64,
      left: 8,
      right: 8,
      bottom: pad.bottom + 8,
      child: _Rise(
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30), bottom: Radius.circular(40)),
            border: Border.all(color: p.line),
            boxShadow: p.shadow,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 12, 4),
                child: Row(
                  children: [
                    StoryBadge(s),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${s.cat} · ${s.city}, ${s.cc}'.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono(10.5, c: p.muted),
                      ),
                    ),
                    IconBtn(Ic.up, onTap: () => app.setSheet(null), label: 'Collapse story', size: 44, iconSize: 22),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  children: [
                    Text(s.title, style: display(24)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [for (final m in meta) Text(m, style: body(12.5, c: p.muted))],
                    ),
                    if (s.imageUrl != null) ...[
                      const SizedBox(height: 20),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          s.imageUrl!,
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Text('World mood', maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13)),
                        ),
                        Dot(sentColor(s.sent), size: 9),
                        const SizedBox(width: 6),
                        Text('${moodWord(s.sent)} ${fmtS(s.sent)}', style: mono(13, w: FontWeight.w700, ls: 0)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _MoodBar(s.sent),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final t in ['Tense', 'Mixed', 'Hopeful']) Text(t, style: body(11, c: p.muted)),
                      ],
                    ),
                    if (s.summary.isNotEmpty) ...[const SizedBox(height: 20), const Label('AI summary'), Text(s.summary, style: body(14, h: 1.6))],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: Label('Voices · ${vs.length} live', bottom: 0, trailing: [if (app.voicesAreSample) const SampleTag()])),
                        Tap(
                          onTap: () => openVoices(app, s.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                            child: Row(
                              children: [
                                Text(
                                  'Hear all',
                                  style: body(12.5, w: FontWeight.w700, c: p.acc),
                                ),
                                const SizedBox(width: 4),
                                Icn(Ic.chev, s: 13, w: 2.4, color: p.acc),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (vs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No voices yet. Be the first.',
                          textAlign: TextAlign.center,
                          style: body(13, c: p.muted),
                        ),
                      )
                    else
                      for (final v in vs.take(2)) ...[VoiceClip(v: v, compact: true), const SizedBox(height: 8)],
                    const SizedBox(height: 12),
                    Label(
                      'How readers rated it',
                      trailing: [
                        if (rated == null) const SampleTag(),
                        if (rated != null && rated.total > 0)
                          Text('· ${rated.total} reader${rated.total == 1 ? '' : 's'}', style: mono(10.5, c: p.fg, ls: 0.1)),
                      ],
                    ),
                    if (rated != null && rated.total == 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text('No ratings yet. Record a reaction and pick two to be the first.', style: body(13, c: p.muted, h: 1.45)),
                      ),
                    _Grid(
                      children: [
                        for (final x in inds)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text(x.ind.t, style: body(12))),
                                  Text('${x.pct}%', style: mono(11.5, w: FontWeight.w700, ls: 0)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Bar(x.pct.toDouble(), x.ind.c),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Label('Where the votes came from', trailing: [SampleTag()]),
                    for (final o in org)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 30,
                              child: Text(o.cc, style: mono(11, c: p.muted, ls: 0)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Bar(o.p.toDouble(), accGrad[0], gradient: const LinearGradient(colors: accGrad)),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 40,
                              child: Text(
                                '${o.p}%',
                                textAlign: TextAlign.right,
                                style: mono(11.5, w: FontWeight.w700, ls: 0),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    const Label('Original reporting'),
                    for (final (i, a) in s.articles.indexed)
                      Container(
                        decoration: BoxDecoration(
                          border: i == 0 ? null : Border(top: BorderSide(color: p.line)),
                        ),
                        child: Tap(
                          onTap: () => openUrl(a.sourceUrl),
                          radius: 8,
                          child: Padding(
                            padding: EdgeInsets.only(top: i == 0 ? 0 : 12, bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${a.publisher} · ${minsAgo(a.publishedAt, app.now)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: body(11.5, c: p.muted),
                                      ),
                                    ),
                                    Text(
                                      'Read',
                                      style: body(11.5, w: FontWeight.w700, c: p.acc),
                                    ),
                                    const SizedBox(width: 4),
                                    Icn(Ic.ext, s: 13, color: p.acc),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(a.title, style: body(13.5, w: FontWeight.w600, h: 1.35)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: p.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 13,
                      child: Btn('React in 20s', onTap: () => app.go(Screen.voice), icon: Ic.mic),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 10,
                      child: Btn('Evidence', onTap: () => app.go(Screen.evidence), icon: Ic.branch, kind: BtnKind.ghost),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodBar extends StatelessWidget {
  const _MoodBar(this.sent);
  final double sent;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return LayoutBuilder(
      builder: (_, b) {
        return SizedBox(
          height: 18,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 5,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(colors: [neg, mid, pos]),
                  ),
                ),
              ),
              Positioned(
                left: b.maxWidth * (sent + 1) / 2 - 9,
                top: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.fg, width: 4),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Two-column grid that sizes rows to their content.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < children.length; i += 2)
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < children.length ? 8 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 14),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
            ],
          ),
        ),
    ],
  );
}

/// Grow-in for the expanded story.
class _Rise extends StatelessWidget {
  const _Rise({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 450),
    curve: const Cubic(0.2, 0.8, 0.2, 1),
    builder: (_, v, c) => Opacity(
      opacity: 0.4 + 0.6 * v,
      child: Transform.translate(offset: Offset(0, 30 * (1 - v)), child: c),
    ),
    child: child,
  );
}

/* ---------------- settings ---------------- */

class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final pad = MediaQuery.paddingOf(context);
    final l = app.layers;

    Widget tg(bool on, Layers next, Ic icon, Color col, String t, String d) => Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
      child: Semantics(
        toggled: on,
        child: Tap(
          onTap: () => app.setPrefs(layers: next),
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Icn(icon, s: 18, w: 2, color: Colors.white)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t, style: body(14, w: FontWeight.w700, h: 1.3)),
                      Text(d, style: body(11.5, c: p.muted, h: 1.3)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _Switch(on),
              ],
            ),
          ),
        ),
      ),
    );

    Widget themeBtn(Appearance m, Ic icon, String label) {
      final on = app.themeMode == m;
      return Expanded(
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: on ? p.active : null,
            borderRadius: BorderRadius.circular(14),
            boxShadow: on ? const [BoxShadow(color: Color(0x590E2838), blurRadius: 12, offset: Offset(0, 4), spreadRadius: -6)] : null,
          ),
          child: Tap(
            onTap: () => app.setPrefs(theme: m),
            radius: 14,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icn(icon, s: 16, color: on ? p.activeFg : p.muted),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: body(13.5, w: FontWeight.w700, c: on ? p.activeFg : p.muted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget mapType(String style, String label, Gradient img) {
      final on = app.mapStyle == style;
      return Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: p.soft,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? p.acc : Colors.transparent, width: 1.5),
          ),
          child: Tap(
            onTap: () => app.setPrefs(mapStyle: style),
            radius: 20,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
              child: Column(
                children: [
                  Container(
                    height: 80,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(15), gradient: img),
                  ),
                  const SizedBox(height: 8),
                  Text(label, style: body(13, w: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: 8,
      right: 8,
      bottom: pad.bottom + 8,
      child: _Rise(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height - pad.top - pad.bottom - 24),
          child: Container(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(34), bottom: Radius.circular(40)),
              border: Border.all(color: p.line),
              boxShadow: p.shadow,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 5,
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  decoration: BoxDecoration(color: p.soft2, borderRadius: BorderRadius.circular(3)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
                  child: Row(
                    children: [
                      Expanded(child: Text('Settings', style: display(22))),
                      IconBtn(Ic.x, onTap: () => app.setSheet(null), label: 'Close settings'),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Label('Appearance'),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
                          child: Row(
                            children: [
                              themeBtn(Appearance.light, Ic.sun, 'Light'),
                              const SizedBox(width: 4),
                              themeBtn(Appearance.dark, Ic.moon, 'Dark'),
                              const SizedBox(width: 4),
                              themeBtn(Appearance.auto, Ic.auto, 'Auto'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Label('Your country'),
                        const CountrySelect(label: 'Your country'),
                        const SizedBox(height: 18),
                        const Label('Map style'),
                        Row(
                          children: [
                            mapType(
                              'day',
                              'Satellite',
                              const RadialGradient(
                                center: Alignment(-0.4, -0.6),
                                radius: 1.2,
                                colors: [Color(0xFF3F86B8), Color(0xFF12406B)],
                                stops: [0, 0.7],
                              ),
                            ),
                            const SizedBox(width: 10),
                            mapType(
                              'night',
                              'Night lights',
                              const RadialGradient(
                                center: Alignment(-0.4, -0.6),
                                radius: 1.2,
                                colors: [Color(0xFF10263B), Color(0xFF02070D)],
                                stops: [0, 0.7],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Label('Show on globe'),
                        tg(l.heat, l.copyWith(heat: !l.heat), Ic.flame, const Color(0xFFE9792F), 'Mood heat', "Glow coloured by each story's mood"),
                        tg(l.pop, l.copyWith(pop: !l.pop), Ic.pin, teal, 'Headline pop-outs', 'Cards on the countries facing you'),
                        tg(
                          l.arcs,
                          l.copyWith(arcs: !l.arcs),
                          Ic.arcs,
                          const Color(0xFF1FBF8F),
                          'Reaction arcs',
                          "Where a story's votes come from (sample)",
                        ),
                        tg(l.cib, l.copyWith(cib: !l.cib), Ic.eye, const Color(0xFFD9A21B), 'Manipulation alerts', 'Flag coordinated voting'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch(this.on);
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    width: 46,
    height: 28,
    padding: const EdgeInsets.all(3),
    alignment: on ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(color: on ? teal : context.p.soft2, borderRadius: BorderRadius.circular(14)),
    child: Container(
      width: 22,
      height: 22,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))],
      ),
    ),
  );
}
