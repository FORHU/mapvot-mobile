// Search, Voices, record → rate → sent, Pulse, Today in 60 seconds, Evidence map.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../icons.dart';
import '../models.dart';
import '../recorder.dart';
import '../sample.dart';
import '../theme.dart';
import '../widgets/parts.dart';
import 'home.dart' show openUrl;

/// Solid background for full screens (the globe stays visible, blurred, behind voice screens).
class _Solid extends StatelessWidget {
  const _Solid({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(gradient: context.p.bg),
    child: child,
  );
}

Widget _empty(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
  child: Text(
    text,
    textAlign: TextAlign.center,
    style: body(13, c: context.p.muted),
  ),
);

/* ---------------- search ---------------- */

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _ctl = TextEditingController(text: AppScope.of(context).q);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final q = app.q.trim().toLowerCase();
    final rows = app.stories
        .where(
          (x) =>
              (app.cat == 'All' || x.cat == app.cat) &&
              (q.isEmpty || '${x.title} ${x.city} ${countryName(x.cc)} ${x.summary}'.toLowerCase().contains(q)),
        )
        .toList();
    return _Solid(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FHead('Search', back: true),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Glass(
              radius: 26,
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    const SizedBox(width: 18),
                    Icn(Ic.search, s: 18, color: p.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _ctl,
                        autofocus: true,
                        onChanged: app.setQ,
                        textInputAction: TextInputAction.search,
                        style: body(15, c: p.fg),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Search stories, cities, countries',
                          hintStyle: body(15, c: p.muted),
                          isCollapsed: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final k in ['All', ...categories]) ...[Pick(k, on: app.cat == k, onTap: () => app.setCat(k)), const SizedBox(width: 6)],
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.paddingOf(context).bottom + 24),
              children: [
                Label('Stories in this cycle · ${rows.length}'),
                if (rows.isEmpty)
                  _empty(context, app.q.isNotEmpty ? 'No stories match “${app.q}”. Try a city or a country.' : 'No stories in this category yet.')
                else
                  for (final x in rows) ...[
                    StoryRow(s: x, sub: '${x.city} · ${x.cat} · ${moodWord(x.sent)}', onOpen: () => app.selectStory(x.id, expand: true)),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------- voices ---------------- */

class VoicesScreen extends StatelessWidget {
  const VoicesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final all = app.voices;
    final list = all.where((v) => app.vf == 'all' || v.storyId == app.vf).toList();
    final counts = [for (final k in emo.keys) (k, list.where((v) => v.emo == k).length)].where((x) => x.$2 > 0).toList();
    final chips = <Story>[
      for (final id in {for (final v in all) v.storyId}) ?app.byId[id],
    ].take(5).toList();
    if (app.vf != 'all' && !chips.any((s) => s.id == app.vf)) {
      final cur = app.byId[app.vf];
      if (cur != null) chips.insert(0, cur);
    }
    // Several stories often share a city; add the start of the headline so the chips differ.
    final cityCount = <String, int>{};
    for (final s in chips) {
      cityCount[s.city] = (cityCount[s.city] ?? 0) + 1;
    }
    String chipLabel(Story s) => (cityCount[s.city] ?? 0) > 1 ? '${s.city} · ${s.title.split(' ').take(3).join(' ')}…' : s.city;

    return _Solid(
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FHead(
                'Voices',
                trailing: [
                  Text('${list.length} LIVE NOW', style: mono(10.5, c: p.muted)),
                  if (app.voicesAreSample) const SampleTag(),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Pick('All stories', on: app.vf == 'all', onTap: () => app.setVf('all')),
                    for (final s in chips) ...[const SizedBox(width: 6), Pick(chipLabel(s), on: app.vf == s.id, onTap: () => app.setVf(s.id))],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, tabClearance(context)),
                  children: [
                    if (list.isNotEmpty) ...[
                      Card2(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Label('How people sound${app.vf != 'all' ? ' about this story' : ''}'),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: SizedBox(
                                height: 10,
                                child: Row(
                                  children: [
                                    for (final (i, (k, n)) in counts.indexed) ...[
                                      if (i > 0) const SizedBox(width: 2),
                                      Expanded(
                                        flex: n,
                                        child: Container(color: emo[k]),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                for (final (k, _) in counts)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Dot(emo[k]!),
                                      const SizedBox(width: 5),
                                      Text(k, style: body(11.5, c: p.muted)),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icn(Ic.clock, s: 16, color: p.acc),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Each clip deletes itself 30 minutes after it's posted. No names, no replies, no likes. Until voice upload is live, "
                            "other people's clips are samples and your own stay on this device.",
                            style: body(12, c: p.muted, h: 1.45),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (list.isEmpty)
                      _empty(context, 'No voices for this story yet. Tap the mic to be the first.')
                    else
                      for (final v in list) ...[
                        VoiceClip(
                          v: v,
                          story: app.byId[v.storyId],
                          onOpenStory: app.vf == 'all' && app.byId[v.storyId] != null ? () => app.selectStory(v.storyId, expand: true) : null,
                        ),
                        const SizedBox(height: 14),
                      ],
                  ],
                ),
              ),
            ],
          ),
          const Tabs(active: TabId.voices),
        ],
      ),
    );
  }
}

/* ---------------- record → rate → sent ---------------- */

enum _Phase { idle, pick, done }

bool _isUrl(String s) {
  final u = Uri.tryParse(s.trim());
  return u != null && (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty;
}

bool _canSubmit(List<String> picks, String lieUrl) => picks.length == 2 && (!picks.contains('lie') || _isUrl(lieUrl));

String _emotionFor(List<String> picks) {
  final n = picks.where((p) => indNeg.any((x) => x.k == p)).length;
  return n == 2 ? 'Frustrated' : (n == 0 ? 'Hopeful' : 'Worried');
}

class VoiceFlow extends StatefulWidget {
  const VoiceFlow({super.key});

  @override
  State<VoiceFlow> createState() => _VoiceFlowState();
}

class _VoiceFlowState extends State<VoiceFlow> {
  var _phase = _Phase.idle;
  var _picks = <String>[];
  final _lie = TextEditingController();
  final _lieFocus = FocusNode();
  bool _sending = false;

  /// Whether the clip went public (false: kept on this device only).
  bool _shared = false;
  Recording? _clip;
  DateTime _ttlEnd = DateTime.now();
  late final Recorder _rec = Recorder((r) {
    if (!mounted) return;
    setState(() {
      _clip = r;
      _picks = [];
      _lie.clear();
      _phase = _Phase.pick;
    });
  })..addListener(_onRec);
  bool _warned = false;

  void _onRec() {
    if (!mounted) return;
    if (_rec.simulated && _rec.recording && !_warned) {
      _warned = true;
      AppScope.of(context).toast('Microphone unavailable. Recording is simulated.', Ic.alert);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _rec.dispose();
    _lie.dispose();
    _lieFocus.dispose();
    super.dispose();
  }

  void _toggle(String k) {
    setState(() {
      final next = _picks.contains(k) ? _picks.where((x) => x != k).toList() : [..._picks, k];
      _picks = next.length > 2 ? next.sublist(next.length - 2) : next;
    });
    if (k == 'lie' && _picks.contains('lie')) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lieFocus.requestFocus());
    }
  }

  Future<void> _submit(AppState app, Story st) async {
    if (_sending || !_canSubmit(_picks, _lie.text)) return;
    setState(() => _sending = true);
    final saved = await app.rate(st.id, _picks, _lie.text.trim());
    if (!mounted) return;
    // Not saved: stay on the picks so the reader can retry (rate() already showed why).
    if (!saved) {
      setState(() => _sending = false);
      return;
    }
    final emotion = _emotionFor(_picks);
    final clip = _clip;
    // Real recordings go public; a simulated one (no mic) has nothing to share.
    final published = clip?.path != null ? await app.publishVoice(st.id, clip!.path!, clip.ms, emotion, _picks) : null;
    if (!mounted) return;
    final end = published?.exp ?? DateTime.now().add(const Duration(minutes: 30));
    app.addVoice(
      Voice(
        id: published?.id ?? 'me-${DateTime.now().millisecondsSinceEpoch}',
        storyId: st.id,
        cc: app.home,
        emo: emotion,
        dur: math.max(1, ((clip?.ms ?? maxMs) / 1000).round()),
        exp: end,
        cap: clip?.path == null
            ? 'Simulated clip: no microphone was available.'
            : published != null
            ? ''
            : "Only you can hear this clip: it couldn't be shared.",
        picks: _picks,
        // Play our own copy from the device rather than re-downloading it.
        path: clip?.path,
        url: published?.url,
        mine: true,
      ),
    );
    setState(() {
      _sending = false;
      _shared = published != null;
      _ttlEnd = end;
      _phase = _Phase.done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final st = app.story;
    final pad = MediaQuery.paddingOf(context);

    Widget shell(String title, List<Widget> children) => ColoredBox(
      color: p.veil,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [FHead(title, back: true, glassBack: true), ...children]),
    );
    Widget foot(List<Widget> children) => Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, pad.bottom + 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 8), c],
        ],
      ),
    );

    if (st == null) {
      return shell('React', [
        Expanded(
          child: Center(
            child: Text('Stories are still loading. Try again in a moment.', style: body(14, c: p.muted)),
          ),
        ),
      ]);
    }

    switch (_phase) {
      case _Phase.idle:
        final prog = _rec.recording ? 1 - _rec.left / maxMs : 0.0;
        return shell('React', [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Glass(
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${st.cc} · ${st.city} · ${st.cat}'.toUpperCase(), style: mono(10, c: p.muted)),
                  const SizedBox(height: 2),
                  Text(st.title, style: body(14, w: FontWeight.w700, h: 1.3)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              // Scales the orb down on short screens instead of overflowing.
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 200,
                        height: 200,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            IgnorePointer(
                              child: CustomPaint(size: const Size(200, 200), painter: _Ring(prog, p.fg)),
                            ),
                            _Orb(recording: _rec.recording, onTap: () => _rec.recording ? _rec.stop() : _rec.start()),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(_rec.recording ? '0:${pad2((_rec.left / 1000).ceil())}' : '0:20', style: mono(40, w: FontWeight.w700, ls: 0)),
                      const SizedBox(height: 18),
                      if (_rec.recording)
                        _LiveWave(levels: _rec.levels, color: p.acc)
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(
                            _rec.asking
                                ? 'Allow microphone access to start.'
                                : 'Tap the orb and say how this story makes you feel. Your first reaction is the one we want.',
                            textAlign: TextAlign.center,
                            style: body(14, c: p.muted),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          foot([
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (ic, t) in [(Ic.clock, '20 seconds max'), (Ic.x, 'Deleted after 30 min'), (Ic.shield, 'No name attached')])
                  Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: p.glass,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.glassLine),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icn(ic, s: 14, color: p.fg),
                        const SizedBox(width: 6),
                        Text(t, style: body(12, w: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
          ]),
        ]);

      case _Phase.pick:
        final lie = _picks.contains('lie');
        Widget grp(String label, List<Indicator> arr) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Label(label, bottom: 7),
            for (final x in arr) ...[_PickRow(x: x, on: _picks.contains(x.k), onTap: () => _toggle(x.k)), const SizedBox(height: 7)],
          ],
        );
        return shell('Rate it', [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              children: [
                Text('Pick exactly 2 that describe this story', style: display(24, h: 1.1)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text("Your picks move the story on everyone's globe.", style: body(12.5, c: p.muted)),
                    ),
                    Text(
                      '${_picks.length}/2',
                      style: mono(13, w: FontWeight.w700, c: p.acc, ls: 0),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                grp('Problems', indNeg),
                if (lie) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: p.warnBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: p.warnLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icn(Ic.alert, s: 16, w: 2.2, color: p.warnFg),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'A Lie rating needs proof',
                                style: body(13.5, w: FontWeight.w700, c: p.warnFg),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Attach the source that shows it's false. Lie ratings are checked against the evidence map before they can quarantine a story.",
                          style: body(12.5, c: p.warnFg),
                        ),
                        const SizedBox(height: 8),
                        _Input(controller: _lie, focus: _lieFocus, hint: 'Paste a source link (https://…)', onChanged: (_) => setState(() {})),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                grp('Strengths', indPos),
              ],
            ),
          ),
          foot([
            Btn(
              _sending ? 'Sending…' : (lie && !_isUrl(_lie.text) ? 'Add proof to send' : 'Send reaction'),
              onTap: _sending || !_canSubmit(_picks, _lie.text) ? null : () => _submit(app, st),
            ),
          ]),
        ]);

      case _Phase.done:
        final chosen = allInd.where((x) => _picks.contains(x.k));
        final e = _emotionFor(_picks);
        return shell('Sent', [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
                    child: Center(child: Icn(Ic.check, s: 32, w: 2.4, color: p.onAcc)),
                  ),
                  const SizedBox(height: 16),
                  Text(_shared ? 'Your voice is on the globe' : 'Your rating is in', style: display(30, h: 1.08)),
                  const SizedBox(height: 16),
                  Wrap(spacing: 6, runSpacing: 6, children: [TagChip(e, emo[e]!), for (final x in chosen) TagChip(x.t, x.c)]),
                  const SizedBox(height: 16),
                  Glass(
                    radius: 22,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Clip deletes itself in', style: body(14, w: FontWeight.w600)),
                        ),
                        Text(
                          mmss(_ttlEnd.difference(app.now).inMilliseconds),
                          style: mono(28, w: FontWeight.w700, c: p.acc, ls: 0),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final t in [
                    _shared
                        ? 'Anyone can hear it in Voices for the next 30 minutes, with no name attached.'
                        : "Your clip stays on this device only: it wasn't shared with others.",
                    "${st.city}'s ratings now include your two picks.",
                    'Have a better source? Attach it on the evidence map.',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(padding: const EdgeInsets.only(top: 7), child: Dot(p.acc, size: 6)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(t, style: body(13))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          foot([
            Btn(
              'Hear other voices',
              icon: Ic.wave,
              onTap: () {
                app.setVf(st.id);
                app.go(Screen.voices);
              },
            ),
            Btn('Back to globe', kind: BtnKind.ghost, onTap: () => app.go(Screen.globe)),
          ]),
        ]);
    }
  }
}

class _Orb extends StatefulWidget {
  const _Orb({required this.recording, required this.onTap});
  final bool recording;
  final VoidCallback onTap;

  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  @override
  void didUpdateWidget(_Orb old) {
    super.didUpdateWidget(old);
    if (widget.recording && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.recording) _c.animateTo(0, duration: const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final t = Curves.easeInOut.transform(_c.value);
      return Transform.scale(
        scale: 1 + 0.06 * t,
        child: Container(
          width: 136,
          height: 136,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              center: Alignment(-0.3, -0.4),
              colors: [Color(0xFFE4FFEA), Color(0xFF80ED99), Color(0xFF45DFB1), Color(0xFF14919B)],
              stops: [0, 0.35, 0.65, 1],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF45DFB1).withValues(alpha: 0.7 + 0.1 * t),
                blurRadius: 60 + 30 * t,
                spreadRadius: -6 + 6 * t,
              ),
            ],
          ),
          child: child,
        ),
      );
    },
    child: Tap(
      onTap: widget.onTap,
      label: widget.recording ? 'Stop recording' : 'Start recording',
      child: Center(child: Icn(widget.recording ? Ic.stop : Ic.mic, s: 44, w: 1.8, color: const Color(0xFF06322A))),
    ),
  );
}

class _Ring extends CustomPainter {
  _Ring(this.prog, this.fg);
  final double prog;
  final Color fg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 * 0.94;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = fg.withValues(alpha: 0.14),
    );
    if (prog > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        2 * math.pi * prog,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = teal,
      );
    }
  }

  @override
  bool shouldRepaint(_Ring o) => o.prog != prog || o.fg != fg;
}

/// Live mic level bars, or an idle wave when there's no mic.
class _LiveWave extends StatefulWidget {
  const _LiveWave({required this.levels, required this.color});
  final List<double>? levels;
  final Color color;

  @override
  State<_LiveWave> createState() => _LiveWaveState();
}

class _LiveWaveState extends State<_LiveWave> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 26; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              width: 4,
              height:
                  44 *
                  (widget.levels?[i] ??
                      0.3 + 0.7 * (0.5 + 0.5 * math.sin(2 * math.pi * (_c.value * (1 + (i * 53 % 50) / 100) + (i * 137 % 900) / 900)))),
              decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
            ),
          ],
        ],
      ),
    ),
  );
}

class _PickRow extends StatelessWidget {
  const _PickRow({required this.x, required this.on, required this.onTap});
  final Indicator x;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? x.c : p.line, width: 1.5),
      ),
      child: Semantics(
        selected: on,
        child: Tap(
          onTap: onTap,
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: x.c, borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Icn(x.i, s: 18, w: 2.2, color: Colors.white)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(x.t, style: body(14, w: FontWeight.w800, h: 1.25)),
                      Text(x.d, style: body(12, c: p.muted, h: 1.25)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? x.c : null,
                    border: Border.all(color: on ? x.c : p.soft2, width: 1.5),
                  ),
                  child: on ? const Center(child: Icn(Ic.check, s: 14, w: 3, color: Colors.white)) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Input extends StatelessWidget {
  const _Input({required this.controller, required this.hint, this.focus, this.onChanged, this.onSubmitted});
  final TextEditingController controller;
  final String hint;
  final FocusNode? focus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.line),
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: controller,
        focusNode: focus,
        keyboardType: TextInputType.url,
        autocorrect: false,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: body(13, c: p.fg),
        decoration: InputDecoration(
          border: InputBorder.none,
          isCollapsed: true,
          hintText: hint,
          hintStyle: body(13, c: p.muted),
        ),
      ),
    );
  }
}

/* ---------------- pulse ---------------- */

class PulseScreen extends StatelessWidget {
  const PulseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final c = cycleInfo(app.cycle, app.now);
    final t = app.stories.where((x) => x.sent < -0.15).length;
    final h = app.stories.where((x) => x.sent > 0.15).length;
    final m = app.stories.length - t - h;
    final mature = c != null && !c.shock;
    return _Solid(
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FHead(
                'Pulse',
                trailing: [if (app.cycle != null) Text('CYCLE · ${dayMonth(app.cycle!.startsAt).toUpperCase()}', style: mono(10.5, c: p.muted))],
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, tabClearance(context)),
                  children: [
                    Card2(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                height: 28,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: mature ? const Color(0x290AD1C8) : const Color(0x24E8553A),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    c == null ? 'Loading cycle' : (c.shock ? 'Shock layer' : 'Maturity layer'),
                                    style: body(12, w: FontWeight.w800, c: mature ? p.matureFg : p.shockFg),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      const TextSpan(text: 'Resets in '),
                                      TextSpan(
                                        text: c?.reset ?? '–',
                                        style: mono(12, w: FontWeight.w700, c: p.fg, ls: 0),
                                      ),
                                    ],
                                  ),
                                  textAlign: TextAlign.right,
                                  style: body(12, c: p.muted),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          LayoutBuilder(
                            builder: (_, b) {
                              return SizedBox(
                                height: 14,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(7),
                                              gradient: const LinearGradient(colors: [Color(0xFFE8553A), Color(0xFFE9792F)]),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Expanded(
                                          child: Opacity(
                                            opacity: 0.5,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(7),
                                                gradient: const LinearGradient(colors: accGrad),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (c != null)
                                      Positioned(
                                        left: b.maxWidth * c.pct / 100 - 2,
                                        top: -6,
                                        child: Container(
                                          width: 4,
                                          height: 26,
                                          decoration: BoxDecoration(color: p.fg, borderRadius: BorderRadius.circular(2)),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _CyLab('0–6h Shock', 'Raw reactions, voting open')),
                              const SizedBox(width: 8),
                              Expanded(child: _CyLab('6–12h Maturity', 'Evidence cools the debate')),
                              const SizedBox(width: 8),
                              _CyLab('12h', 'Reset', end: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Opacity(
                      opacity: app.stories.isEmpty ? 0.5 : 1,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: const LinearGradient(colors: [Color(0xEB06111B), Color(0xBF0B6477)]),
                        ),
                        child: Tap(
                          onTap: app.stories.isEmpty ? null : () => app.go(Screen.replay),
                          radius: 22,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Today in 60 seconds', style: display(19, c: Colors.white)),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Replay how the world felt this cycle, before the globe wipes clean.',
                                        style: body(12, c: Colors.white.withValues(alpha: 0.85)),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: const BoxDecoration(color: Color(0xFF80ED99), shape: BoxShape.circle),
                                  child: const Center(child: Icn(Ic.play, s: 20, color: Color(0xFF06322A))),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card2(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Label('World mood now'),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              height: 12,
                              child: Row(
                                children: [
                                  if (t > 0)
                                    Expanded(
                                      flex: t,
                                      child: Container(color: neg),
                                    ),
                                  if (t > 0 && m + h > 0) const SizedBox(width: 2),
                                  if (m > 0)
                                    Expanded(
                                      flex: m,
                                      child: Container(color: mid),
                                    ),
                                  if (m > 0 && h > 0) const SizedBox(width: 2),
                                  if (h > 0)
                                    Expanded(
                                      flex: h,
                                      child: Container(color: pos),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (final (n, w) in [(t, 'tense'), (m, 'mixed'), (h, 'hopeful')])
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '$n',
                                        style: mono(11.5, w: FontWeight.w700, c: p.fg, ls: 0),
                                      ),
                                      TextSpan(text: ' $w'),
                                    ],
                                  ),
                                  style: body(11.5, c: p.muted),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Label('Hottest stories'),
                    for (final x in app.deck) ...[
                      StoryRow(
                        s: x,
                        sub: '${x.city} · ${x.n} article${x.n == 1 ? '' : 's'} · ${moodWord(x.sent)}',
                        onOpen: () => app.selectStory(x.id, expand: true),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const Tabs(active: TabId.pulse),
        ],
      ),
    );
  }
}

class _CyLab extends StatelessWidget {
  const _CyLab(this.t, this.d, {this.end = false});
  final String t, d;
  final bool end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(t, style: body(12, w: FontWeight.w700)),
      Text(d, style: body(11, c: context.p.muted)),
    ],
  );
}

/* ---------------- today in 60 seconds ---------------- */

const _segMs = 10000;

class ReplayScreen extends StatefulWidget {
  const ReplayScreen({super.key});

  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  late AppState _app;
  List<Story> _tl = const [];
  int _i = 0;
  bool _paused = false, _done = false, _moved = false;
  final _sw = Stopwatch();
  Timer? _iv, _moveT;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The six hottest stories, in the order they broke.
      _tl = _app.deck.take(6).toList()..sort((a, b) => a.firstAt.compareTo(b.firstAt));
      if (_tl.isEmpty) return setState(() {});
      _goTo(0);
      _iv = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (_paused || _done) return;
        if (_sw.elapsedMilliseconds >= _segMs) {
          _goTo(_i + 1);
        } else {
          setState(() {});
        }
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.of(context);
  }

  @override
  void dispose() {
    _iv?.cancel();
    _moveT?.cancel();
    final app = _app;
    // Clearing the replay story notifies listeners; don't do that mid-unmount.
    Future.microtask(() => app.replayStory = null);
    super.dispose();
  }

  void _goTo(int n) {
    _moveT?.cancel();
    if (n >= _tl.length) {
      setState(() => _done = true);
      _sw.stop();
      _app.setReplayStory(null);
      _app.flyOverview();
      return;
    }
    setState(() {
      _done = false;
      _i = n;
      _moved = false;
    });
    _sw
      ..reset()
      ..start();
    if (_paused) _sw.stop();
    // Fly to each story as it comes up, then slide its mood dot from first report to now.
    _app.setReplayStory(_tl[n].id);
    _app.focusStory(_tl[n]);
    _moveT = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _moved = true);
    });
  }

  void _togglePause() {
    if (_done) return;
    setState(() => _paused = !_paused);
    _paused ? _sw.stop() : _sw.start();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final pad = MediaQuery.paddingOf(context);

    Widget head() => Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'TODAY IN 60 SECONDS',
              style: mono(10.5, c: p.fg).copyWith(shadows: [Shadow(color: p.fadeSolid, blurRadius: 8)]),
            ),
          ),
          if (_tl.isNotEmpty) ...[
            IconBtn(_paused ? Ic.play : Ic.pause, onTap: _togglePause, label: _paused ? 'Play' : 'Pause', glass: true, size: 44, iconSize: 18),
            const SizedBox(width: 8),
          ],
          IconBtn(Ic.x, onTap: () => app.go(Screen.pulse), label: 'Close replay', glass: true, size: 44, iconSize: 18),
        ],
      ),
    );

    if (_tl.isEmpty) {
      return Column(
        children: [
          SizedBox(height: pad.top + 12),
          head(),
        ],
      );
    }

    final st = _tl[math.min(_i, _tl.length - 1)];
    double prog(int n) => n < _i || _done ? 1 : (n > _i ? 0 : math.min(1, _sw.elapsedMilliseconds / _segMs));
    final voice = app.voices.where((v) => v.storyId == st.id && v.mine).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, 0),
          child: Row(
            children: [
              for (var n = 0; n < _tl.length; n++) ...[if (n > 0) const SizedBox(width: 4), Expanded(child: Bar(prog(n) * 100, p.fg, height: 3))],
            ],
          ),
        ),
        head(),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _done ? _goTo(_tl.length - 1) : _goTo(math.max(0, _i - 1)),
                  child: Semantics(button: true, label: 'Previous story', child: const SizedBox.expand()),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _done ? null : _goTo(_i + 1),
                  child: Semantics(button: true, label: 'Next story', child: const SizedBox.expand()),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, pad.bottom + 24),
          child: Glass(
            radius: 26,
            padding: const EdgeInsets.all(16),
            child: _done
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        (app.cycle != null ? 'Cycle closes in ${cycleInfo(app.cycle, app.now)?.reset ?? '–'}' : 'This cycle').toUpperCase(),
                        style: mono(10.5, c: p.muted),
                      ),
                      const SizedBox(height: 10),
                      Text('That was today. The globe wipes clean at the end of the cycle.', style: display(21)),
                      const SizedBox(height: 10),
                      Text('Nothing from this cycle is archived: stories, voices and ratings all reset.', style: body(13, c: p.muted)),
                      const SizedBox(height: 10),
                      Btn('Back to globe', onTap: () => app.go(Screen.globe)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${clock(st.firstAt)} · ${st.cc} · ${st.city}'.toUpperCase(), style: mono(10.5, c: p.muted)),
                      const SizedBox(height: 10),
                      Text(st.title, style: display(21)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text('${moodWord(st.sentStart)} ${fmtS(st.sentStart)}', style: body(12, w: FontWeight.w700)),
                          ),
                          Icn(Ic.arrow, s: 14, color: p.muted),
                          Expanded(
                            child: Text(
                              '${moodWord(st.sent)} ${fmtS(st.sent)}',
                              textAlign: TextAlign.right,
                              style: body(12, w: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _Shift(from: st.sentStart, to: st.sent, moved: _moved),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icn(Ic.wave, s: 16, color: p.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              voice != null && voice.cap.isNotEmpty
                                  ? '“${voice.cap}”'
                                  : '${st.n} article${st.n == 1 ? '' : 's'} from ${st.outlets} outlet${st.outlets == 1 ? '' : 's'}',
                              style: body(13, c: p.muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _Shift extends StatelessWidget {
  const _Shift({required this.from, required this.to, required this.moved});
  final double from, to;
  final bool moved;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final v = moved ? to : from;
      return SizedBox(
        height: 16,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 4,
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(colors: [neg, mid, pos]),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 1500),
              curve: Curves.ease,
              left: b.maxWidth * (v + 1) / 2 - 8,
              top: 0,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: sentColor(to),
                  shape: BoxShape.circle,
                  border: Border.all(color: context.p.surface, width: 3),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/* ---------------- evidence map ---------------- */

const _ev = {EvType.refute: ('Refute', refute), EvType.modify: ('Modify', modify), EvType.support: ('Support', support)};

String _host(String url) => (Uri.tryParse(url)?.host ?? url).replaceFirst(RegExp(r'^www\.'), '');

class EvidenceScreen extends StatefulWidget {
  const EvidenceScreen({super.key, required this.s});
  final Story s;

  @override
  State<EvidenceScreen> createState() => _EvidenceScreenState();
}

class _EvidenceScreenState extends State<EvidenceScreen> {
  var _type = EvType.support;
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _attach(AppState app) {
    if (!_isUrl(_url.text)) {
      app.toast('Paste a full link (https://…) first', Ic.alert);
      return;
    }
    app.addEvidence(widget.s.id, Evidence(_type, _url.text.trim()));
    _url.clear();
    app.toast('Attached as a ${_type.name} cable');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final s = widget.s;
    final added = app.evidence[s.id] ?? const [];
    final primary = s.articles.isEmpty ? null : s.articles.last;

    return _Solid(
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FHead('Evidence map', back: true),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, tabClearance(context)),
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in _ev.values)
                          Container(
                            height: 28,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 16,
                                  height: 3,
                                  decoration: BoxDecoration(color: e.$2, borderRadius: BorderRadius.circular(2)),
                                ),
                                const SizedBox(width: 6),
                                Text(e.$1, style: body(11.5, w: FontWeight.w700)),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _EvMap(s: s, added: added, primary: primary),
                    const SizedBox(height: 14),
                    Card2(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Label('Answer with evidence', bottom: 10),
                          Text(
                            'No comment box here. Attach a source and choose how it relates to the story. Sources stay on this device until evidence upload is live.',
                            style: body(12, c: p.muted),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (final (i, e) in _ev.entries.indexed) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: Container(
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: p.soft,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: _type == e.key ? e.value.$2 : p.line, width: 1.5),
                                    ),
                                    child: Tap(
                                      onTap: () => setState(() => _type = e.key),
                                      radius: 14,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Dot(e.value.$2, size: 10),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              e.value.$1,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: body(12.5, w: FontWeight.w700),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _Input(controller: _url, hint: 'Paste a source link', onSubmitted: (_) => _attach(app)),
                              ),
                              const SizedBox(width: 6),
                              Btn('Attach', icon: Ic.plus, height: 46, onTap: () => _attach(app)),
                            ],
                          ),
                          for (final a in added) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
                              child: Row(
                                children: [
                                  Container(
                                    width: 14,
                                    height: 3,
                                    decoration: BoxDecoration(color: _ev[a.type]!.$2, borderRadius: BorderRadius.circular(2)),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(_ev[a.type]!.$1, style: body(12.5, w: FontWeight.w700)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(a.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(12.5)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Tabs(active: TabId.none),
        ],
      ),
    );
  }
}

class _EvMap extends StatelessWidget {
  const _EvMap({required this.s, required this.added, required this.primary});
  final Story s;
  final List<Evidence> added;
  final Article? primary;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Container(
      height: 380,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (_, b) {
          final w = b.maxWidth;
          final nodeW = math.min(160.0, w / 2 - 20);
          // Node corners: left/right, top/bottom.
          const corners = [(false, false), (true, false), (false, true), (true, true)];
          return Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _EvPainter(added, p.soft, p.fg))),
              for (final (n, (right, bottom)) in corners.indexed)
                Positioned(
                  left: right ? null : 8,
                  right: right ? 8 : null,
                  top: bottom ? null : 14,
                  bottom: bottom ? 14 : null,
                  width: nodeW,
                  child: n < added.length ? _EvNode(e: added[n]) : _SlotNode(),
                ),
              Center(
                child: Container(
                  width: 176,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.fg, width: 1.5),
                    boxShadow: [BoxShadow(color: p.fg.withValues(alpha: 0.3), blurRadius: 18, spreadRadius: -8)],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFF5C85B), borderRadius: BorderRadius.circular(6)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icn(Ic.star, s: 10, w: 2.5, color: Color(0xFF3A2A00)),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'PRIMARY REPORT',
                                overflow: TextOverflow.ellipsis,
                                style: mono(9, w: FontWeight.w700, c: const Color(0xFF3A2A00), ls: 0.05),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: body(12.5, w: FontWeight.w700, h: 1.3),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        primary?.publisher ?? s.city,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(10, c: p.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SlotNode extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return CustomPaint(
      painter: _DashBox(p.soft2),
      child: Container(
        constraints: const BoxConstraints(minHeight: 70),
        alignment: Alignment.center,
        child: Text(
          'Attach a source',
          textAlign: TextAlign.center,
          style: body(11, w: FontWeight.w600, c: p.muted),
        ),
      ),
    );
  }
}

class _EvNode extends StatelessWidget {
  const _EvNode({required this.e});
  final Evidence e;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final (label, k) = _ev[e.type]!;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: k, width: 1.5),
        boxShadow: [BoxShadow(color: k.withValues(alpha: 0.4), blurRadius: 18, spreadRadius: -8)],
      ),
      child: Tap(
        onTap: () => openUrl(e.url),
        radius: 14,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Dot(k),
                  const SizedBox(width: 5),
                  Text(
                    label.toUpperCase(),
                    style: mono(9, w: FontWeight.w700, c: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                _host(e.url),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: body(11.5, w: FontWeight.w700, h: 1.3),
              ),
              const SizedBox(height: 3),
              Text('Added by you', style: body(10, c: p.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashBox extends CustomPainter {
  _DashBox(this.c);
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    final paint = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashBox o) => o.c != c;
}

/// Grid background plus a cable from the primary report to each corner node.
class _EvPainter extends CustomPainter {
  _EvPainter(this.added, this.grid, this.fg);
  final List<Evidence> added;
  final Color grid, fg;

  @override
  void paint(Canvas canvas, Size size) {
    final g = Paint()..color = grid;
    for (var y = 0.0; y < size.height; y += 24) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), g);
    }
    for (var x = 0.0; x < size.width; x += 24) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), g);
    }
    // Same geometry as the web drawing (358×380), scaled to this box.
    final sx = size.width / 358, sy = size.height / 380;
    const ends = [Offset(82, 52), Offset(276, 52), Offset(82, 328), Offset(276, 328)];
    for (var n = 0; n < 4; n++) {
      final e = n < added.length ? added[n] : null;
      final end = ends[n];
      final midY = (190 + end.dy) / 2;
      final path = Path()
        ..moveTo(179 * sx, 190 * sy)
        ..cubicTo(179 * sx, midY * sy, end.dx * sx, midY * sy, end.dx * sx, end.dy * sy);
      if (e == null) {
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = fg.withValues(alpha: 0.12);
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 9) {
            canvas.drawPath(m.extractPath(d, d + 4), paint);
          }
        }
      } else {
        final c = _ev[e.type]!.$2;
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9
            ..color = c.withValues(alpha: 0.18),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..color = c,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_EvPainter o) => o.added != added || o.grid != grid || o.fg != fg;
}
