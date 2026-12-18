// Claims as link previews, and the cards that grow over the map:
// - ClaimThumb: a claim's thumbnail with its big text and platform mark
// - ClaimPreview: a claim pinned on the map (platform, outlet, side, title, vote bar)
// - ClaimCard: a tapped claim, open on the map: watch or read it, vote, record and play voices
// - HeadlineCard: the tapped headline: its summary, who posted it, the cycle, feelings, sides

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../glyphs.dart';
import '../icons.dart';
import '../links.dart';
import '../models.dart';
import '../visual_utils.dart' show visualRandom;
import '../theme.dart';
import 'parts.dart';

/* ---------------- small shared pieces ---------------- */

/// Country code in a small dark pill.
class CcPill extends StatelessWidget {
  const CcPill(this.cc, {super.key});
  final String cc;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Tooltip(
      message: countryName(cc),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(color: p.fg, borderRadius: BorderRadius.circular(4)),
        child: Text(
          cc,
          style: mono(Fs.meta, w: FontWeight.w700, c: p.bgSolid, ls: 0.04),
        ),
      ),
    );
  }
}

/// A segmented bar of shares, e.g. statuses or feelings.
class ShareBar extends StatelessWidget {
  const ShareBar(this.parts, {super.key, this.h = 6});
  final List<(Color, int)> parts;
  final double h;

  @override
  Widget build(BuildContext context) {
    final t = parts.fold<int>(0, (a, x) => a + x.$2);
    return ClipRRect(
      borderRadius: BorderRadius.circular(h / 2),
      child: SizedBox(
        height: h,
        child: t == 0
            ? ColoredBox(color: context.p.soft2)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (c, v) in parts)
                    if (v > 0)
                      Expanded(
                        flex: v,
                        child: ColoredBox(color: c),
                      ),
                ],
              ),
      ),
    );
  }
}

/// A claim's votes as one bar, status by status.
class VoteBar extends StatelessWidget {
  const VoteBar(this.n, {super.key, this.h = 4});
  final LinkNode n;
  final double h;

  @override
  Widget build(BuildContext context) => ShareBar([for (final m in Mark.values) (m.color, n.votes(m))], h: h);
}

/// Feelings as one bar.
class EmoBar extends StatelessWidget {
  const EmoBar(this.e, {super.key, this.h = 6});
  final Map<String, int> e;
  final double h;

  @override
  Widget build(BuildContext context) => ShareBar([for (final x in emotions.entries) (x.value, e[x.key] ?? 0)], h: h);
}

String topEmo(Map<String, int> e) => e.entries.reduce((a, b) => b.value > a.value ? b : a).key;
int sumOf(Map<Object, int> m) => m.values.fold(0, (a, b) => a + b);

/// "Feeling Angry 41% · 320 voices" with its bar.
class FeelLine extends StatelessWidget {
  const FeelLine(this.e, {super.key});
  final Map<String, int> e;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final t = sumOf(e);
    if (t == 0) return Text('No voices yet', style: body(Fs.meta, c: p.muted));
    final top = topEmo(e);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EmoBar(e),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Feeling '),
              TextSpan(
                text: '$top ${t == 0 ? 0 : (e[top]! / t * 100).round()}%',
                style: TextStyle(color: emotionTone(top).ink(p.dark), fontWeight: FontWeight.w800),
              ),
              TextSpan(text: ' · $t voices'),
            ],
          ),
          style: body(Fs.meta, c: p.muted),
        ),
      ],
    );
  }
}

/// Against and Support claims as one bar.
class SidesLine extends StatelessWidget {
  const SidesLine(this.sc, {super.key, this.what = 'claims'});
  final SideCount sc;
  final String what;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (sc.all == 0) return Text('No $what yet', style: body(Fs.meta, c: p.muted));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShareBar([(Side.against.color, sc.against), (Side.support.color, sc.support)]),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${sc.against} against',
                style: TextStyle(color: Side.against.color, fontWeight: FontWeight.w800),
              ),
              const TextSpan(text: ' · '),
              TextSpan(
                text: '${sc.support} support',
                style: TextStyle(color: Side.support.color, fontWeight: FontWeight.w800),
              ),
              TextSpan(text: ' $what'),
            ],
          ),
          style: body(Fs.meta, c: p.muted),
        ),
      ],
    );
  }
}

const _partCol = [Color(0xFF0F8B8D), Color(0xFF6F8FB8), Color(0xFFA8DADC), Color(0xFF8D99A6)];

/// Where the people on a headline are from, to expose campaigns and foreign influence.
class WhoJoined extends StatelessWidget {
  const WhoJoined(this.parts, {super.key, this.unknown = 0});
  final List<(String, double)> parts;
  final int unknown;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final top = parts.take(3).toList();
    if (top.isEmpty) {
      return Wrap(
        spacing: 8,
        children: [
          Text(
            'Who joined',
            style: body(Fs.meta, w: FontWeight.w800, c: p.muted),
          ),
          Text(unknown > 0 ? 'Country not shared: $unknown' : 'No participants yet', style: body(Fs.meta, c: p.muted)),
        ],
      );
    }
    final rest = parts.skip(3).fold<double>(0, (a, x) => a + x.$2);
    String pc(double v) => v < 0.01 ? '<1%' : '${(v * 100).round()}%';
    final seg = [for (var i = 0; i < top.length; i++) (_partCol[i], (top[i].$2 * 1000).round()), if (rest > 0) (_partCol[3], (rest * 1000).round())];
    return Semantics(
      label:
          'Who joined: ${[for (final x in top) '${countryName(x.$1)} ${pc(x.$2)}'].join(', ')}${unknown > 0 ? '. Country not shared: $unknown' : ''}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShareBar(seg, h: 5),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Who joined',
                  style: body(Fs.meta, w: FontWeight.w800, c: p.muted),
                ),
                for (var i = 0; i < top.length; i++) _dot(_partCol[i], '${countryName(top[i].$1)} ${pc(top[i].$2)}', p),
                if (rest > 0) _dot(_partCol[3], 'Others ${pc(rest)}', p),
                if (unknown > 0) Text('Country not shared: $unknown', style: body(Fs.meta, c: p.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c, String t, Pal p) => Text.rich(
    TextSpan(
      children: [
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: Dot(c, size: 7)),
        TextSpan(text: ' $t'),
      ],
    ),
    style: body(Fs.meta, w: FontWeight.w700),
  );
}

/// The top status as a coloured chip: "Trust 62%", or "No votes yet".
class StatusChip extends StatelessWidget {
  const StatusChip(this.n, {super.key, this.small = false});
  final LinkNode n;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = n.top;
    final dark = context.p.dark;
    final on = n.tone.on(dark);
    return Container(
      height: small ? 17 : 20,
      padding: EdgeInsets.symmetric(horizontal: small ? 5 : 6),
      decoration: BoxDecoration(color: n.tone.fill(dark), borderRadius: BorderRadius.circular(9)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t != null) ...[StatusIcon(t, s: small ? 9 : 11, color: on), const SizedBox(width: 3)],
          Flexible(
            child: Text(
              t == null ? 'No votes yet' : '${small ? t.short : t.word} ${n.topPct}%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body(Fs.meta, w: FontWeight.w800, c: on),
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------- thumbnail ---------------- */

/// A claim's thumbnail: a crop of the story photo or a colour wash, its big text and
/// platform mark, and a play button on videos.
class ClaimThumb extends StatelessWidget {
  const ClaimThumb({super.key, required this.n, required this.s, required this.h, this.big = false, this.onPlay});
  final LinkNode n;
  final Story s;
  final double h;
  final bool big;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final r = visualRandom('${n.id}th');
    final hue = n.side == Side.support ? 200 + r() * 60 : (r() * 40 + (r() < 0.5 ? 0 : 330)) % 360;
    final h2 = (hue + 30 + r() * 40) % 360;
    final bg = BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(r() * 2 - 1, -1),
        radius: 1.2,
        colors: [HSLColor.fromAHSL(0.9, hue, 0.7, 0.52).toColor(), Colors.transparent],
      ),
    );
    final base = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [HSLColor.fromAHSL(1, h2, 0.55, 0.30).toColor(), HSLColor.fromAHSL(1, (hue + 180) % 360, 0.35, 0.14).toColor()],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(big ? 12 : 8),
      child: SizedBox(
        height: h,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(decoration: base),
            DecoratedBox(decoration: bg),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x0D000000), Color(0xA6000000)]),
              ),
            ),
            Positioned(
              left: big ? 8 : 5,
              top: big ? 8 : 5,
              child: PlatIcon(n.kind, s: big ? 20 : 15),
            ),
            Positioned(
              left: big ? 10 : 6,
              right: big ? 10 : 6,
              bottom: big ? 8 : 5,
              child: Text(
                n.thumbText.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: display(
                  big ? Fs.title : Fs.meta,
                  w: FontWeight.w800,
                  c: onFillLight,
                  h: 1.05,
                ).copyWith(shadows: const [Shadow(color: Color(0xB3000000), blurRadius: 6)]),
              ),
            ),
            if (n.kind.video)
              Center(
                child: Semantics(
                  button: onPlay != null,
                  label: 'Watch on ${n.kind.word}',
                  child: GestureDetector(
                    onTap: onPlay,
                    child: Container(
                      width: big ? 44 : 22,
                      height: big ? 44 : 22,
                      decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                      child: Center(
                        child: Icn(Ic.play, s: big ? 18 : 10, color: onFillLight),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- a claim on the map ---------------- */

/// A claim pinned on the map, shown like a link preview.
class ClaimPreview extends StatelessWidget {
  const ClaimPreview({super.key, required this.n, required this.s, required this.voices, required this.w});
  final LinkNode n;
  final Story s;
  final int voices;
  final double w;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return SizedBox(
      width: w,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClaimThumb(n: n, s: s, h: 46),
          const SizedBox(height: 4),
          Row(
            children: [
              if (n.from.isNotEmpty) CcPill(n.from),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  n.outlet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
                ),
              ),
              SideTag(
                n.side,
                style: body(Fs.meta, w: FontWeight.w800, c: n.side.tone.ink(p.dark)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            n.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: body(Fs.meta, w: FontWeight.w700, h: 1.2),
          ),
          const SizedBox(height: 4),
          VoteBar(n, h: 3),
          const SizedBox(height: 4),
          Row(
            children: [
              AvTally(n),
              const SizedBox(width: 3),
              Flexible(child: StatusChip(n, small: true)),
              const SizedBox(width: 4),
              if (n.kids.isNotEmpty) ...[
                Icn(Ic.branch, s: 10, w: 2.2, color: p.muted),
                const SizedBox(width: 1),
                Text(
                  '${n.kids.length}',
                  style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
                ),
                const SizedBox(width: 4),
              ],
              Icn(Ic.mic, s: 10, w: 2.2, color: p.muted),
              const SizedBox(width: 1),
              Text(
                '$voices',
                style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ---------------- an open claim ---------------- */

/// A tapped claim, grown over the map.
class ClaimCard extends StatelessWidget {
  const ClaimCard({super.key, required this.n, required this.s});
  final LinkNode n;
  final Story s;

  void _open() => launchUrl(Uri.parse(n.url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final recording = app.rec.recording || app.rec.asking;
    final Widget content;
    if (recording) {
      content = const _Recording();
    } else if (app.recPick) {
      content = _RecPick(n: n);
    } else if (app.attaching) {
      content = AttachForm(to: n);
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Tabs(n: n),
          // v4: folded until a panel is tapped; tapping it again folds it.
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: app.otab == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: switch (app.otab!) {
                      ClaimTab.vote => _VoteTab(n: n),
                      ClaimTab.post => _PostTab(n: n, s: s, onOpen: _open),
                      ClaimTab.voices => _VoicesTab(n: n),
                    },
                  ),
          ),
          const SizedBox(height: 8),
          _Foot(n: n),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            PlatIcon(n.kind, s: 18),
            const SizedBox(width: 5),
            if (n.from.isNotEmpty) CcPill(n.from),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                n.outlet,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: p.soft2, borderRadius: BorderRadius.circular(4)),
              child: Text(
                n.media.toUpperCase(),
                style: mono(Fs.meta, w: FontWeight.w700, c: p.muted, ls: 0.04),
              ),
            ),
            const SizedBox(width: 5),
            SideTag(
              n.side,
              style: body(Fs.meta, w: FontWeight.w800, c: n.side.tone.ink(p.dark)),
            ),
            IconBtn(Ic.x, onTap: app.closeCard, label: 'Close', size: 44, iconSize: 16),
          ],
        ),
        const SizedBox(height: 4),
        ClaimThumb(n: n, s: s, h: n.kind.video ? 112 : 64, big: true, onPlay: n.url.isEmpty ? null : _open),
        const SizedBox(height: 6),
        Text(
          n.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: body(Fs.body, w: FontWeight.w800, h: 1.28),
        ),
        // its top mark, always visible while the panels are folded
        const SizedBox(height: 6),
        Row(
          children: [
            AvTally(n),
            const SizedBox(width: 4),
            Flexible(child: StatusChip(n, small: true)),
          ],
        ),
        const SizedBox(height: 8),
        content,
      ],
    );
  }
}

/// The open claim folded down to a pill on the map.
class ClaimPill extends StatelessWidget {
  const ClaimPill({super.key, required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    return Glass(
      radius: 20,
      child: Tap(
        onTap: () => app.setLmin(false),
        radius: 20,
        label: 'Open ${n.outlet} again',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlatIcon(n.kind, s: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  n.outlet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(Fs.meta, w: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 6),
              StatusChip(n, small: true),
              const SizedBox(width: 6),
              Icn(Ic.mic, s: 12, w: 2.2, color: p.muted),
              Text(
                '${app.filteredVoices(n).length}',
                style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
              ),
              const SizedBox(width: 6),
              Icn(Ic.expand, s: 13, w: 2.2, color: p.fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final live = app.clipsOn(n).where((c) => c.state == ClipState.live).length;
    final tabs = [(ClaimTab.vote, 'Vote · ${n.total}'), (ClaimTab.post, 'About'), (ClaimTab.voices, 'Voices · $live')];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          for (final (t, l) in tabs)
            Expanded(
              child: Semantics(
                selected: app.otab == t,
                child: Container(
                  height: 30,
                  decoration: BoxDecoration(color: app.otab == t ? p.chipOn : null, borderRadius: BorderRadius.circular(15)),
                  child: Tap(
                    onTap: () => app.setOtab(t),
                    radius: 15,
                    child: Center(
                      child: Text(
                        l,
                        maxLines: 1,
                        style: body(Fs.meta, w: FontWeight.w700, c: app.otab == t ? p.chipOnFg : p.muted),
                      ),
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

class _VoteTab extends StatelessWidget {
  const _VoteTab({required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final tot = n.total == 0 ? 1 : n.total;
    final fx = app.vfx;
    final fxOn = fx != null && fx.id == n.id && DateTime.now().millisecondsSinceEpoch - fx.t < 900;
    Widget btn(Mark m) {
      final on = n.my == m;
      final v = n.votes(m);
      final fill = m.tone.fill(p.dark);
      final onFill = m.tone.on(p.dark);
      final ink = m.tone.ink(p.dark);
      final b = Semantics(
        button: true,
        selected: on,
        label: '${m.word}: $v votes',
        child: GestureDetector(
          key: ValueKey('vote-${m.name}'),
          onTap: () => app.vote(n.id, m),
          child: Container(
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: on ? fill : m.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: on ? fill : m.color.withValues(alpha: 0.55), width: 1.5),
            ),
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.bottomLeft,
                  child: FractionallySizedBox(
                    widthFactor: v / tot,
                    child: Container(height: 3, color: on ? onFill.withValues(alpha: 0.6) : m.color),
                  ),
                ),
                Center(
                  child: ExcludeSemantics(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Icon beside the count so the label gets the full width.
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusIcon(m, s: 11, color: on ? onFill : ink),
                            const SizedBox(width: 3),
                            Text(
                              '$v',
                              style: body(Fs.body, w: FontWeight.w800, c: on ? onFill : p.fg, h: 1.1),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            m.short,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(Fs.meta, w: FontWeight.w800, c: on ? onFill : ink, h: 1.2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (fxOn && fx.m == m)
                  Positioned.fill(
                    child: _AvFx(up: m.up, color: m.color, glyph: onFill, key: ValueKey(fx.t)),
                  ),
              ],
            ),
          ),
        ),
      );
      return Expanded(child: b);
    }

    // Not related sits under the two rows as a small pill: it is neither verdict.
    Widget unrel() {
      const m = Mark.unrel;
      final on = n.my == m;
      return Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          button: true,
          selected: on,
          label: '${m.word}: ${n.votes(m)} votes',
          child: GestureDetector(
            key: const ValueKey('vote-unrel'),
            onTap: () => app.vote(n.id, m),
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: on ? p.soft2 : null,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.line),
              ),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusIcon(m, s: 10, color: on ? p.fg : p.muted),
                    const SizedBox(width: 4),
                    Text(
                      '${m.word} · ${n.votes(m)}',
                      style: body(Fs.meta, w: FontWeight.w700, c: on ? p.fg : p.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // v3.1: a Λ row (holds up) and a V row (falls), each led by its own tally.
    Widget row(bool up) {
      final ks = up ? Mark.ups : Mark.downs;
      final sum = up ? n.upVotes : n.downVotes;
      return Row(
        children: [
          Semantics(
            label: '$sum ${up ? 'say it holds up' : 'say it falls'}',
            child: ExcludeSemantics(
              child: Container(
                width: 40,
                height: 44,
                decoration: BoxDecoration(color: up ? holdsUpColor : fallsColor, borderRadius: BorderRadius.circular(9)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AvGlyph(up, s: 15, w: 3.2, color: onFillLight),
                    const SizedBox(height: 1),
                    Text(
                      '$sum',
                      style: body(Fs.meta, w: FontWeight.w800, c: onFillLight, h: 1.1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (final m in ks) ...[const SizedBox(width: 4), btn(m)],
        ],
      );
    }

    final rank = n.ranked.take(3).where((m) => n.votes(m) > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rank.isNotEmpty)
          Semantics(
            label: 'Status ranking: ${[for (final m in rank) '${m.word} ${n.pct(m)}%'].join(', ')}',
            child: ExcludeSemantics(
              child: Column(
                children: [
                  for (final m in rank)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 84,
                            child: Row(
                              children: [
                                StatusIcon(m, s: 11),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    m.word,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: body(Fs.meta, w: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(value: n.pct(m) / 100, minHeight: 6, color: m.color, backgroundColor: p.soft2),
                            ),
                          ),
                          SizedBox(
                            width: 36,
                            child: Text(
                              '${n.pct(m)}%',
                              textAlign: TextAlign.right,
                              style: body(Fs.meta, w: FontWeight.w800, c: m.tone.ink(p.dark)),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (n.reports > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 2),
            child: Row(
              children: [
                Icn(Ic.alert, s: 11, w: 2.2, color: n.reports >= claimReportLimit ? neg : p.muted),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${n.reports} report${n.reports == 1 ? '' : 's'}${n.reports >= claimReportLimit ? ' · moved below other claims, not deleted' : ' · stays up until $claimReportLimit'}',
                    style: body(Fs.meta, c: n.reports >= claimReportLimit ? neg : p.muted),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text.rich(
                n.my != null
                    ? TextSpan(
                        children: [
                          const TextSpan(text: 'You voted '),
                          TextSpan(
                            text: n.my!.word,
                            style: TextStyle(color: n.my!.color, fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(text: ' · tap again to undo'),
                        ],
                      )
                    : TextSpan(
                        children: [
                          TextSpan(
                            text: 'Tap to vote',
                            style: TextStyle(color: p.fg, fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(text: ' · pick one'),
                        ],
                      ),
                style: body(Fs.meta, c: p.muted),
              ),
            ),
            Text('${n.total} votes', style: body(Fs.meta, c: p.muted)),
          ],
        ),
        const SizedBox(height: 6),
        row(true),
        const SizedBox(height: 4),
        row(false),
        const SizedBox(height: 4),
        unrel(),
        if (app.lieAsk == n.id) ...[const SizedBox(height: 8), _LieSource(n: n)],
      ],
    );
  }
}

/// A Lie mark is saved with the source that shows the claim is false.
class _LieSource extends StatefulWidget {
  const _LieSource({required this.n});
  final LinkNode n;

  @override
  State<_LieSource> createState() => _LieSourceState();
}

class _LieSourceState extends State<_LieSource> {
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _go(AppState app) {
    final url = cleanUrl(_url.text);
    if (url == null) {
      app.toast("That doesn't look like a link. Paste a full web address.", Ic.alert);
      return;
    }
    app.vote(widget.n.id, Mark.lie, lieUrl: url);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: p.line),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Which source shows it is a lie?', style: body(Fs.body, w: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('lie-source'),
          controller: _url,
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _go(app),
          onChanged: (_) => setState(() {}),
          style: body(Fs.body),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Paste the link',
            hintStyle: body(Fs.body, c: p.muted),
            filled: true,
            fillColor: p.soft,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: border,
            enabledBorder: border,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Flexible(
              child: Btn('Cancel', onTap: app.lieCancel, kind: BtnKind.ghost, height: 36),
            ),
            const SizedBox(width: 8),
            Flexible(child: Btn('Mark as Lie', onTap: _url.text.trim().isEmpty ? null : () => _go(app), height: 36)),
          ],
        ),
      ],
    );
  }
}

/// A vote sends a Λ up or a V down through its button, with a short glow.
class _AvFx extends StatelessWidget {
  const _AvFx({super.key, required this.up, required this.color, required this.glyph});
  final bool up;
  final Color color, glyph;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 850),
      curve: Curves.easeOut,
      builder: (context, t, _) {
        final o = t < 0.25 ? t / 0.25 : 1 - (t - 0.25) / 0.75;
        final dy = (up ? 1 : -1) * (10 - 26 * t);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: color.withValues(alpha: 0.35 * (1 - t)), width: 3),
          ),
          child: Center(
            child: Opacity(
              opacity: o.clamp(0, 1),
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(
                  scale: 0.5 + 0.9 * t,
                  child: AvGlyph(up, s: 22, w: 3.2, color: glyph),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _PostTab extends StatelessWidget {
  const _PostTab({required this.n, required this.s, required this.onOpen});
  final LinkNode n;
  final Story s;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final from = countryName(n.from);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${n.title}.', style: body(Fs.body, h: 1.45)),
        const SizedBox(height: 6),
        Text(
          '${n.media} from ${n.outlet}${n.from.isEmpty ? '' : ', published in $from'}. ${n.side == Side.support ? 'It supports' : 'It disputes'} the headline “${s.title}”.',
          style: body(Fs.meta, c: p.muted, h: 1.45),
        ),
        if (n.url.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn('Open on ${n.kind.word}', onTap: onOpen, icon: Ic.ext, iconRight: true, kind: BtnKind.ghost, height: 34),
          ),
        ],
      ],
    );
  }
}

class _VoicesTab extends StatelessWidget {
  const _VoicesTab({required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final L = app.filteredVoices(n);
    final mine = app.clipsOn(n).where((c) => c.mine && c.state != ClipState.live).toList();
    final e = app.emoOf(n);
    final live = app.clipsOn(n).where((c) => c.state == ClipState.live).length;
    Widget chip(Widget icon, bool on, Tone c, String label, VoidCallback onTap) => Semantics(
      button: true,
      selected: on,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 26,
          height: 26,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(
            color: on ? c.fill(p.dark) : c.base.withValues(alpha: 0.1),
            shape: BoxShape.circle,
            border: Border.all(color: on ? c.fill(p.dark) : c.base.withValues(alpha: 0.4)),
          ),
          child: Center(child: icon),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FeelLine(e),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Feel ',
                  style: body(Fs.meta, w: FontWeight.w800, c: p.muted),
                ),
                for (final x in emotionTones.entries)
                  chip(
                    EmoIcon(x.key, s: 13, color: app.vfE == x.key ? x.value.on(p.dark) : x.value.ink(p.dark)),
                    app.vfE == x.key,
                    x.value,
                    'Only ${x.key} voices',
                    () => app.setVfE(x.key),
                  ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Mark ',
                  style: body(Fs.meta, w: FontWeight.w800, c: p.muted),
                ),
                for (final m in Mark.values)
                  chip(
                    StatusIcon(m, s: 12, color: app.vfS == m ? m.tone.on(p.dark) : m.tone.ink(p.dark)),
                    app.vfS == m,
                    m.tone,
                    'Only voices marked ${m.word}',
                    () => app.setVfS(m),
                  ),
              ],
            ),
            if (app.vfE != null || app.vfS != null)
              GestureDetector(
                onTap: () {
                  app.setVfE(null);
                  app.setVfS(null);
                },
                child: Text(
                  'Clear',
                  style: body(Fs.meta, w: FontWeight.w800, c: p.acc),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final c in mine)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: VoiceRow(c: c),
          ),
        if (L.isEmpty)
          Text('No live voices${app.vfE != null || app.vfS != null ? ' match this filter' : ' right now'}.', style: body(Fs.meta, c: p.muted))
        else
          for (final c in L)
            if (!mine.contains(c))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: VoiceRow(c: c),
              ),
        Text(
          '$live live · ${sumOf(e)} recorded. Voices delete after 30 min; their feeling and mark stay counted.',
          style: body(Fs.meta, c: p.muted, h: 1.35),
        ),
      ],
    );
  }
}

/// One voice: play it, see its feeling, the mark its speaker gave and where they are, report it.
class VoiceRow extends StatelessWidget {
  const VoiceRow({super.key, required this.c});
  final LinkVoice c;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final st = c.state;
    final playing = app.playing == c.id;
    final String right = switch (st) {
      ClipState.uploading => '${(c.prog * 100).round()}%',
      ClipState.failed => 'FAILED',
      ClipState.expired => 'EXPIRED',
      ClipState.live => '0:${pad2(c.dur)}',
    };
    final sub = c.cap.isNotEmpty
        ? '“${c.cap}”'
        : switch (st) {
            ClipState.uploading => 'Uploading…',
            ClipState.failed => 'Upload failed. Saved on this phone.',
            ClipState.expired => 'Deleted after 30 minutes. Its feeling still counts.',
            ClipState.live => 'Voice reaction',
          };
    return Opacity(
      opacity: st == ClipState.expired || c.sunk ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
        decoration: BoxDecoration(color: st == ClipState.failed ? neg.withValues(alpha: 0.1) : p.soft, borderRadius: BorderRadius.circular(11)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: st == ClipState.live ? c.tone.fill(p.dark) : p.soft2, shape: BoxShape.circle),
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
                              color: st == ClipState.live ? c.tone.on(p.dark) : p.muted,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 3,
                        children: [
                          EmoIcon(c.emo, s: 12),
                          Text(
                            c.emo,
                            style: body(Fs.meta, w: FontWeight.w800, c: c.tone.ink(p.dark)),
                          ),
                          if (c.st != null) ...[
                            Text('·', style: body(Fs.meta, c: p.muted)),
                            StatusIcon(c.st!, s: 11),
                            Text(
                              c.st!.word,
                              style: body(Fs.meta, w: FontWeight.w800, c: c.st!.tone.ink(p.dark)),
                            ),
                          ],
                          Text('· ${c.mine ? 'You, ' : ''}${countryName(c.cc)}', style: body(Fs.meta, w: FontWeight.w700)),
                        ],
                      ),
                      Text(
                        sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: body(Fs.meta, c: p.muted),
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
                const SizedBox(width: 4),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(right, style: mono(Fs.meta, c: st == ClipState.failed ? neg : p.muted, ls: 0.02)),
                    if (!c.mine && st == ClipState.live)
                      Semantics(
                        button: true,
                        label: c.myRep ? 'Undo report' : 'Report this voice',
                        child: GestureDetector(
                          onTap: () => app.reportVoice(c),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4, left: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icn(Ic.alert, s: 11, w: 2.2, color: c.myRep ? neg : p.muted),
                                if (c.reports > 0)
                                  Text(
                                    ' ${c.reports}',
                                    style: body(Fs.meta, w: FontWeight.w700, c: c.myRep ? neg : p.muted),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (st == ClipState.failed) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Spacer(),
                  Btn('Retry', onTap: () => app.retry(c), icon: Ic.refresh, height: 30),
                  const SizedBox(width: 6),
                  Btn('Delete', onTap: () => app.drop(c), kind: BtnKind.ghost, height: 30),
                ],
              ),
            ],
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

class _Foot extends StatelessWidget {
  const _Foot({required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final left = app.voicesLeft(n);
    Widget ghost(Widget child, VoidCallback? onTap, String label, {bool on = false, Color? bg}) => Container(
      height: 34,
      decoration: BoxDecoration(
        color: bg ?? (on ? neg.withValues(alpha: 0.12) : p.soft),
        borderRadius: BorderRadius.circular(17),
        border: bg != null ? null : Border.all(color: on ? neg.withValues(alpha: 0.5) : p.line),
      ),
      child: Tap(
        onTap: onTap,
        radius: 17,
        label: label,
        // Shrink-wraps its content, so a long label can ellipsize instead of overflowing.
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Align(widthFactor: 1, child: child),
        ),
      ),
    );
    return Row(
      children: [
        ghost(Icn(Ic.down, s: 14, w: 2.4, color: p.fg), () => app.setLmin(true), 'Minimize'),
        const SizedBox(width: 6),
        if (!n.mine)
          ghost(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icn(Ic.alert, s: 13, w: 2.2, color: n.myRep ? neg : p.fg),
                if (n.reports > 0)
                  Text(
                    ' ${n.reports}',
                    style: body(Fs.meta, w: FontWeight.w700, c: n.myRep ? neg : p.muted),
                  ),
              ],
            ),
            () => app.reportClaim(n.id),
            n.myRep ? 'Undo report' : 'Report this claim',
            on: n.myRep,
          ),
        const SizedBox(width: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ghost(
              Row(
                mainAxisSize: MainAxisSize.min,
                children: left > 0
                    ? [
                        Icn(Ic.mic, s: 13, w: 2.4, color: p.fg),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Record',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(Fs.meta, w: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$left/$voiceLimit',
                          style: mono(Fs.meta, w: FontWeight.w700, c: p.muted, ls: 0),
                        ),
                      ]
                    : [
                        Icn(Ic.clock, s: 13, w: 2.4, color: p.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Next in ${mmss(app.nextVoiceIn(n))}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: body(Fs.meta, w: FontWeight.w700, c: p.muted),
                          ),
                        ),
                      ],
              ),
              left > 0 ? app.recPickOpen : null,
              left > 0 ? 'Record a 20-second voice, $left of $voiceLimit left' : 'Voice limit reached on this claim',
            ),
          ),
        ),
        const SizedBox(width: 6),
        ghost(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icn(Ic.plus, s: 14, w: 2.4, color: p.onAcc),
              const SizedBox(width: 4),
              Text(
                'Claim',
                style: body(Fs.body, w: FontWeight.w800, c: p.onAcc),
              ),
            ],
          ),
          () => app.attachOpen(),
          'Add a claim that backs or disputes this one',
          bg: p.acc,
        ),
      ],
    );
  }
}

class _RecPick extends StatelessWidget {
  const _RecPick({required this.n});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    Widget opt(Mark m) {
      final on = app.recSt == m;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            onTap: () => app.setRecSt(m),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: on ? m.tone.fill(p.dark) : m.color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: on ? m.tone.fill(p.dark) : m.color.withValues(alpha: 0.5), width: 1.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  StatusIcon(m, s: 12, color: on ? m.tone.on(p.dark) : m.tone.ink(p.dark)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      m.word,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: body(Fs.meta, w: FontWeight.w800, c: on ? m.tone.on(p.dark) : m.tone.ink(p.dark)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final used = voiceLimit - app.voicesLeft(n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('How would you mark this claim?', style: body(Fs.body, w: FontWeight.w800)),
        const SizedBox(height: 6),
        Row(children: [opt(Mark.trust), const SizedBox(width: 4), opt(Mark.accurate), const SizedBox(width: 4), opt(Mark.rec)]),
        const SizedBox(height: 4),
        Row(children: [opt(Mark.misinfo), const SizedBox(width: 4), opt(Mark.bias), const SizedBox(width: 4), opt(Mark.lie)]),
        const SizedBox(height: 8),
        Text('$used of $voiceLimit voices used on this claim in the last 30 min.', style: body(Fs.meta, c: p.muted)),
        Text('Then speak for up to 20 seconds. It posts with no name and is deleted after 30 minutes.', style: body(Fs.meta, c: p.muted, h: 1.35)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Btn('Cancel', onTap: app.up, kind: BtnKind.ghost, height: 36),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Btn('Record 20 s', onTap: app.recSt == null ? null : app.recStart, icon: Ic.mic, height: 36),
            ),
          ],
        ),
      ],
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
        final st = app.recSt;
        return Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(color: neg, shape: BoxShape.circle),
              child: Tap(
                onTap: r.recording ? app.recStop : null,
                label: 'Stop recording',
                child: Center(child: Icn(Ic.stop, s: 20, color: onFillLight)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: r.asking ? 'Allow the microphone…' : 'Recording…'),
                        if (st != null && !r.asking)
                          TextSpan(
                            text: ' ${st.word}',
                            style: TextStyle(color: st.tone.ink(p.dark)),
                          ),
                      ],
                    ),
                    style: body(Fs.body, w: FontWeight.w800),
                  ),
                  Text('Tap to stop. Gone in 30 min.', style: body(Fs.meta, c: p.muted)),
                ],
              ),
            ),
            Text('0:${pad2((r.left / 1000).ceil())}', style: mono(Fs.title, w: FontWeight.w700, ls: 0)),
          ],
        );
      },
    );
  }
}

/// Adds a claim (a link) for or against [to], or the headline when [to] is its root.
class AttachForm extends StatefulWidget {
  const AttachForm({super.key, required this.to});
  final LinkNode to;

  @override
  State<AttachForm> createState() => _AttachFormState();
}

class _AttachFormState extends State<AttachForm> {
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
    final to = widget.to;
    final raw = _url.text.trim();
    final k = raw.isEmpty ? null : kindOf(raw);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Add a claim to '),
              TextSpan(
                text: to.root ? 'this headline' : to.outlet,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: body(Fs.body),
        ),
        const SizedBox(height: 6),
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
                      height: 32,
                      decoration: BoxDecoration(
                        color: app.side == sd ? p.surface : null,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: app.side == sd ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 4, offset: Offset(0, 1))] : null,
                      ),
                      child: Tap(
                        onTap: () => app.setSide(sd),
                        radius: 16,
                        child: Center(
                          child: Text(
                            sd.word,
                            style: body(Fs.meta, w: FontWeight.w700, c: app.side == sd ? sd.color : p.muted),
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
        TextField(
          controller: _url,
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _go(app),
          onChanged: (_) => setState(() {}),
          style: body(Fs.body),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Paste a news, YouTube, TikTok, Facebook or X link',
            hintStyle: body(Fs.body, c: p.muted),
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
        const SizedBox(height: 6),
        Row(
          children: [
            if (k != null) ...[
              PlatIcon(k, s: 16),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '${k.word} · ${hostOf(cleanUrl(raw) ?? raw)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(Fs.meta, w: FontWeight.w700),
                ),
              ),
            ] else
              Expanded(
                child: Text('Already on the map? It counts as +1 there instead of a copy.', style: body(Fs.meta, c: p.muted)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Btn('Cancel', onTap: app.attachClose, kind: BtnKind.ghost, height: 36),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Btn('Add claim', onTap: raw.isEmpty ? null : () => _go(app), icon: Ic.plus, height: 36),
            ),
          ],
        ),
      ],
    );
  }
}

/* ---------------- the headline ---------------- */

/// The tapped headline: who posted it, its cycle, how people feel and which side claims take.
class HeadlineCard extends StatelessWidget {
  const HeadlineCard({super.key, required this.s, required this.root});
  final Story s;
  final LinkNode root;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'HEADLINE · ${s.city.toUpperCase()}',
                style: mono(Fs.meta, w: FontWeight.w700, c: p.acc),
              ),
            ),
            IconBtn(Ic.x, onTap: app.closeCard, label: 'Close', size: 44, iconSize: 16),
          ],
        ),
        if (s.imageUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 92,
              child: Image.network(s.imageUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Text(s.title, style: body(Fs.body, w: FontWeight.w800, h: 1.28)),
        if (s.summary.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            s.summary,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: body(Fs.meta, c: p.muted, h: 1.45),
          ),
        ],
        const SizedBox(height: 8),
        AiBlock(s: s),
        const SizedBox(height: 10),
        _HeadlineActivity(storyId: s.id),
        const SizedBox(height: 10),
        if (app.attaching)
          AttachForm(to: root)
        else
          Row(
            children: [
              Expanded(
                child: Text('Headlines take no votes. Add a claim that backs or disputes it.', style: body(Fs.meta, c: p.muted, h: 1.35)),
              ),
              const SizedBox(width: 8),
              Btn('Claim', onTap: () => app.attachOpen(), icon: Ic.plus, height: 44),
            ],
          ),
      ],
    );
  }
}

class _HeadlineActivity extends StatelessWidget {
  const _HeadlineActivity({required this.storyId});
  final String storyId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final metrics = app.headlineMetrics[storyId];
    final failed = app.headlineErrors.contains(storyId);
    if (failed || metrics == null) {
      return Row(
        children: [
          Expanded(
            child: Text(failed ? 'Activity unavailable. Try again.' : 'Loading activity…', style: body(Fs.meta, c: context.p.muted)),
          ),
          if (failed) Btn('Retry', onTap: () => app.loadHeadlineMetrics(storyId), height: 44),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeelLine(metrics.feelings),
        const SizedBox(height: 8),
        SidesLine(metrics.claims),
        const SizedBox(height: 8),
        WhoJoined(metrics.parts, unknown: metrics.unknown),
      ],
    );
  }
}

/// Grok posted the headline, which started its 12-hour cycle: what's left, and what happens next.
class AiBlock extends StatelessWidget {
  const AiBlock({super.key, required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final ci = cycleInfo(app.cycle, app.now);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: p.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(color: p.fg, borderRadius: BorderRadius.circular(4)),
                child: Text(
                  'AI',
                  style: mono(Fs.meta, w: FontWeight.w800, c: p.bgSolid, ls: 0),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Headline by Grok · posted ${minsAgo(s.postedAt, app.now)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(Fs.meta, w: FontWeight.w800),
                ),
              ),
            ],
          ),
          if (ci != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: 1 - ci.pct / 100, minHeight: 5, color: p.acc, backgroundColor: p.soft2),
            ),
            const SizedBox(height: 5),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${ci.reset} left',
                    style: TextStyle(color: p.fg, fontWeight: FontWeight.w800),
                  ),
                  const TextSpan(
                    text:
                        ' in this 12-hour cycle. When it ends, claims and voices reset. If the story is still big, Grok posts it again and only the numbers carry over.',
                  ),
                ],
              ),
              style: body(Fs.meta, c: p.muted, h: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}
