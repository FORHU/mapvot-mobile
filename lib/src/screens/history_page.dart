// History as its own page. The globe behind it shows each country blending its votes (or
// claims, or feelings) for the picked 12-hour cycle; this page carries the headline at the
// top and the cycle scrubber, or the country's month of headlines, at the bottom.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../glyphs.dart';
import '../history.dart';
import '../icons.dart';
import '../links.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/claim_card.dart';
import '../widgets/parts.dart';

String fmtK(num n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '${n.round()}';

/// The top card on the history page.
class HistoryTop extends StatelessWidget {
  const HistoryTop({super.key, required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final root = app.tree(s.id);
    return Glass(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconBtn(Ic.back, onTap: () => app.setLens(Lens.map), label: 'Back to the mind map', size: 36, iconSize: 16, bg: p.soft),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HISTORY · ${s.city.toUpperCase()}, ${s.cc}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mono(9.5, w: FontWeight.w700, c: p.muted),
                    ),
                    Text(
                      s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: body(13, w: FontWeight.w800, h: 1.25),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (root != null) ...[
            const SizedBox(height: 8),
            Padding(padding: const EdgeInsets.only(left: 6), child: WhoJoined(partsOf(s, root.all.expand(app.clipsOn)))),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Segmented<HistView>(
              value: app.hview,
              onPick: app.setHview,
              items: [(HistView.story, 'This headline'), (HistView.month, '${countryName(s.cc)} · 30 days')],
            ),
          ),
        ],
      ),
    );
  }
}

/// Two or three options in a pill; the picked one is filled.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.value, required this.onPick, required this.items});
  final T value;
  final void Function(T) onPick;
  final List<(T, String)> items;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          for (final (v, l) in items)
            Expanded(
              child: Semantics(
                selected: v == value,
                child: Container(
                  height: 30,
                  decoration: BoxDecoration(color: v == value ? p.chipOn : null, borderRadius: BorderRadius.circular(15)),
                  child: Tap(
                    onTap: () => onPick(v),
                    radius: 15,
                    child: Center(
                      child: Text(
                        l,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(11.5, w: FontWeight.w700, c: v == value ? p.chipOnFg : p.muted),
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

/// The bottom of the history page: a tapped country, then this headline's cycles or the month.
class HistorySheet extends StatelessWidget {
  const HistorySheet({super.key, required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final root = app.tree(s.id);
    if (root == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (app.hcc != null && app.hview == HistView.story) ...[_CountryInfo(s: s, root: root, cc: app.hcc!), const SizedBox(height: 8)],
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.bottomCenter,
          child: app.hview == HistView.story ? _Cycles(s: s, root: root) : _Month(s: s),
        ),
      ],
    );
  }
}

class _Cycles extends StatelessWidget {
  const _Cycles({required this.s, required this.root});
  final Story s;
  final LinkNode root;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final c = app.cycleOf(root, app.hcyc);
    final acts = [for (var i = 0; i < cycles; i++) layerActivity(app.cycleOf(root, i), app.hlayer)];
    final mx = math.max(1, acts.reduce(math.max));

    Widget row(String label, HLayer l) {
      final on = app.hlayer == l;
      final mix = layerMix(c, l);
      final t = math.max(1, sumOf(mix));
      final top = mix.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return GestureDetector(
        onTap: () => app.setHlayer(l),
        behavior: HitTestBehavior.opaque,
        child: Opacity(
          opacity: on ? 1 : 0.6,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    label,
                    style: body(10.5, w: FontWeight.w800, c: p.muted),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (on) ...[
                        ShareBar([for (final e in mix.entries) (layerColor(e.key), e.value)]),
                        const SizedBox(height: 3),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          for (final e in top.where((e) => e.value > 0).take(on ? 4 : 3))
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Dot(layerColor(e.key), size: 7),
                                const SizedBox(width: 3),
                                Text('${layerName(e.key)} ', style: body(10.5)),
                                Text('${(e.value / t * 100).round()}%', style: body(10.5, w: FontWeight.w800)),
                              ],
                            ),
                        ],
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

    return Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(cycleLabel(app, app.hcyc), style: body(13.5, w: FontWeight.w800)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${c.nodes.length} claims · ${fmtK(c.voteTotal)} votes · ${fmtK(c.emoTotal)} voices',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(11, c: p.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Segmented<HLayer>(
            value: app.hlayer,
            onPick: app.setHlayer,
            items: const [(HLayer.votes, 'Votes'), (HLayer.claims, 'Claims'), (HLayer.voices, 'Voices')],
          ),
          const SizedBox(height: 8),
          row('Statuses', HLayer.votes),
          row('Claims', HLayer.claims),
          row('Voices', HLayer.voices),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < cycles; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == app.hcyc,
                    label: cycleLabel(app, i),
                    child: GestureDetector(
                      onTap: () => app.setHcyc(i),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        padding: const EdgeInsets.only(top: 4, bottom: 3),
                        decoration: BoxDecoration(color: i == app.hcyc ? p.soft2 : null, borderRadius: BorderRadius.circular(6)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _StackCol(mix: layerMix(app.cycleOf(root, i), app.hlayer), h: 8 + acts[i] / mx * 30),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                cycleShort(app, i),
                                maxLines: 1,
                                style: body(8.5, w: i == app.hcyc ? FontWeight.w800 : FontWeight.w600, c: p.muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Each country on the globe blends its ${switch (app.hlayer) {
                    HLayer.votes => 'statuses',
                    HLayer.claims => 'sides',
                    HLayer.voices => 'feelings',
                  }} by share. Tap one for its numbers.',
                  style: body(10.5, c: p.muted, h: 1.35),
                ),
              ),
              const SizedBox(width: 6),
              const SampleTag(),
            ],
          ),
        ],
      ),
    );
  }
}

/// One cycle as a stacked column, coloured by category.
class _StackCol extends StatelessWidget {
  const _StackCol({required this.mix, required this.h});
  final Map<Object, int> mix;
  final double h;

  @override
  Widget build(BuildContext context) {
    final t = sumOf(mix);
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        width: 12,
        height: h,
        child: t == 0
            ? ColoredBox(color: context.p.soft2)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final e in mix.entries)
                    if (e.value > 0)
                      Expanded(
                        flex: e.value,
                        child: ColoredBox(color: layerColor(e.key)),
                      ),
                ],
              ),
      ),
    );
  }
}

class _CountryInfo extends StatelessWidget {
  const _CountryInfo({required this.s, required this.root, required this.cc});
  final Story s;
  final LinkNode root;
  final String cc;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final o = countryAgg(app, s, root, app.hcyc, app.hlayer)[cc] ?? const {};
    final t = o.values.fold<double>(0, (a, b) => a + b);
    final ks = o.keys.toList()..sort((a, b) => o[b]!.compareTo(o[a]!));
    final trend = [
      for (var i = 0; i < cycles; i++) (countryAgg(app, s, root, i, app.hlayer)[cc] ?? const {}).values.fold<double>(0, (a, b) => a + b),
    ];
    final tm = math.max(1.0, trend.reduce(math.max));
    final what = switch (app.hlayer) {
      HLayer.votes => 'votes from here',
      HLayer.claims => 'claims published here',
      HLayer.voices => 'voices from here',
    };
    return Glass(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CcPill(cc),
              const SizedBox(width: 6),
              Expanded(
                child: Text(countryName(cc), style: body(13.5, w: FontWeight.w800)),
              ),
              IconBtn(Ic.x, onTap: () => app.pickHcc(null), label: 'Close', size: 30, iconSize: 13),
            ],
          ),
          Text('${fmtK(t)} $what · ${cycleLabel(app, app.hcyc)}', style: body(11, c: p.muted)),
          const SizedBox(height: 6),
          if (t == 0)
            Text('Nothing from here in this cycle.', style: body(11.5, c: p.muted))
          else ...[
            ShareBar([for (final k in ks) (layerColor(k), (o[k]! * 100).round())]),
            const SizedBox(height: 5),
            Wrap(
              spacing: 10,
              runSpacing: 3,
              children: [
                for (final k in ks)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      switch (k) {
                        Mark m => StatusIcon(m, s: 12),
                        String e => EmoIcon(e, s: 12),
                        _ => Dot(layerColor(k), size: 8),
                      },
                      const SizedBox(width: 3),
                      Text('${layerName(k)} ', style: body(11)),
                      Text('${(o[k]! / t * 100).round()}%', style: body(11, w: FontWeight.w800)),
                    ],
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Activity · last 7 days',
            style: body(10, w: FontWeight.w800, c: p.muted),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 28,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < cycles; i++)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      height: math.max(2, trend[i] / tm * 26),
                      decoration: BoxDecoration(color: i == app.hcyc ? p.acc : p.soft2, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Month extends StatelessWidget {
  const _Month({required this.s});
  final Story s;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final L = monthOf(app, s.cc);
    final days = daysInMonth(app.now);
    final today = app.now.day;
    final joined = L.fold<int>(0, (a, x) => a + x.joined);
    final longest = L.isEmpty ? null : L.reduce((a, b) => b.len > a.len ? b : a);
    double pos(int d) => (d - 1) / days;

    Widget track(MonthRow x) => LayoutBuilder(
      builder: (_, box) {
        final w = box.maxWidth;
        final t = x.votes.values.fold<int>(0, (a, b) => a + b);
        final ks = x.votes.keys.where((k) => x.votes[k]! > 0).toList()..sort((a, b) => x.votes[b]!.compareTo(x.votes[a]!));
        return SizedBox(
          height: 10,
          child: Stack(
            children: [
              Positioned.fill(
                child: Container(margin: const EdgeInsets.symmetric(vertical: 4), color: p.soft2),
              ),
              Positioned(
                left: pos(today) * w + w / days / 2 - 0.5,
                top: 0,
                bottom: 0,
                child: Container(width: 1, color: p.acc),
              ),
              Positioned(
                left: pos(x.start) * w,
                width: math.max(4, x.len / days * w),
                top: 1,
                bottom: 1,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: ks.length >= 2 ? null : (t == 0 ? p.muted : ks.first.color),
                    gradient: ks.length >= 2 ? LinearGradient(colors: [for (final k in ks) k.color]) : null,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    return Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('${countryName(s.cc)} · ${monthNames[app.now.month - 1]}', style: body(13.5, w: FontWeight.w800)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${L.length} headlines · ${fmtK(joined)} joined',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(11, c: p.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final x in L)
                  Semantics(
                    button: x.live,
                    selected: x.id == s.id,
                    child: GestureDetector(
                      onTap: x.live && x.id != s.id ? () => app.openHistoryOf(x.id) : null,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                        decoration: BoxDecoration(color: x.id == s.id ? p.soft2 : null, borderRadius: BorderRadius.circular(9)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              x.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: body(11.5, w: FontWeight.w800),
                            ),
                            Text(
                              '${x.live ? 'Live · ' : ''}${x.len} day${x.len == 1 ? '' : 's'} · ${fmtK(x.joined)} joined',
                              style: body(10, c: x.live ? p.acc : p.muted),
                            ),
                            const SizedBox(height: 3),
                            track(x),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  longest == null
                      ? 'No headlines here this month yet.'
                      : 'Longest: ${longest.title}, ${longest.len} day${longest.len == 1 ? '' : 's'}. Bars blend each headline\'s votes. Tap a live headline for its history.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: body(10.5, c: p.muted, h: 1.35),
                ),
              ),
              const SizedBox(width: 6),
              const SampleTag(),
            ],
          ),
        ],
      ),
    );
  }
}
