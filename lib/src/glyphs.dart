// Icons for the seven statuses, the six emotions and the platforms a claim comes from,
// as drawn in the MapVot v3 prototype (24px grid).

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'links.dart';

const _status = {
  Mark.trust: '<path d="M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z"/><path d="M9 12l2 2 4-4"/>',
  Mark.accurate:
      '<path d="M4 7v9"/><rect x="7.6" y="7" width="5" height="9" rx="2.5"/><rect x="15" y="7" width="5" height="9" rx="2.5"/><path d="M3.5 19.5h17M4 20.8h16" stroke-width="1.6"/>',
  Mark.rec: '<path d="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z"/>',
  Mark.misinfo: '<circle cx="12" cy="12" r="9"/><path d="M9.6 9.4a2.5 2.5 0 1 1 3.4 2.4c-.7.3-1 .8-1 1.5v.6"/><path d="M12 16.8h.01"/>',
  Mark.bias: '<path d="M12 4v15M7 19h10M5 8l14-3"/><path d="M5 8l-2.5 5h5zM19 5l-2.5 5h5z"/>',
  Mark.lie: '<circle cx="12" cy="12" r="9"/><path d="M9 9l6 6M15 9l-6 6"/>',
  Mark.unrel: '<circle cx="12" cy="12" r="9"/><path d="M5.7 5.7l12.6 12.6"/>',
};

const _emotion = {
  'Angry': '<circle cx="12" cy="12" r="9"/><path d="M7.5 8.5l3 1.5M16.5 8.5l-3 1.5M8.5 16.5c1.8-2 5.2-2 7 0"/>',
  'Sad': '<circle cx="12" cy="12" r="9"/><path d="M9 10h.01M15 10h.01M8.5 16.5c1.8-1.8 5.2-1.8 7 0"/><path d="M16.5 12.5v1.5"/>',
  'Frustrated': '<circle cx="12" cy="12" r="9"/><path d="M8 10h3M13 10h3M8 15.5l2-1 2 1 2-1 2 1"/>',
  'Overwhelmed':
      '<circle cx="12" cy="12" r="9"/><path d="M8.2 9.2a1.3 1.3 0 1 0 2.4.6M13.4 9.8a1.3 1.3 0 1 0 2.4-.6"/><circle cx="12" cy="15.6" r="1.6"/>',
  'Hopeful': '<circle cx="12" cy="12" r="9"/><path d="M9 9.5h.01M15 9.5h.01M8.8 14.2c1.6 1.4 4.8 1.4 6.4 0"/><path d="M17 5.5l1-1.5"/>',
  'Happy': '<circle cx="12" cy="12" r="9"/><path d="M8.3 10c.5-.9 1.7-.9 2.2 0M13.5 10c.5-.9 1.7-.9 2.2 0M7.8 13.5c1.2 3 7.2 3 8.4 0"/>',
};

// Platform marks keep their own colours.
const _platform = {
  Kind.yt: '<rect x="1" y="5" width="22" height="14" rx="4" fill="#FF0033"/><path d="M10 9l5 3-5 3z" fill="#fff"/>',
  Kind.fb:
      '<circle cx="12" cy="12" r="11" fill="#1877F2"/><path d="M13.2 20v-6.5h2.2l.3-2.5h-2.5V9.4c0-.7.2-1.2 1.2-1.2h1.4V6c-.2 0-1-.1-2-.1-2 0-3.3 1.2-3.3 3.4V11H8.3v2.5h2.2V20z" fill="#fff"/>',
  Kind.x:
      '<rect width="24" height="24" rx="5" fill="#111"/><path d="M6.5 6.5l11 11M17.5 6.5l-11 11" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>',
  Kind.tt:
      '<rect width="24" height="24" rx="5" fill="#111"/><path d="M13.5 5.5v9a3 3 0 1 1-3-3" fill="none" stroke="#fff" stroke-width="2"/><path d="M13.5 5.5c.5 2 2 3.2 4 3.3" fill="none" stroke="#25F4EE" stroke-width="2"/>',
  Kind.news:
      '<rect width="24" height="24" rx="5" fill="#0E1B26"/><path d="M6 8h12M6 12h12M6 16h8" stroke="#fff" stroke-width="2" stroke-linecap="round"/>',
};

Widget _line(String paths, double s, Color color) => SvgPicture.string(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" '
  'stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">$paths</svg>',
  width: s,
  height: s,
  colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
);

/// A status icon, in the status colour unless [color] is given.
class StatusIcon extends StatelessWidget {
  const StatusIcon(this.m, {super.key, this.s = 12, this.color});
  final Mark m;
  final double s;
  final Color? color;

  @override
  Widget build(BuildContext context) => _line(_status[m]!, s, color ?? m.color);
}

/// An emotion icon, in the emotion colour unless [color] is given.
class EmoIcon extends StatelessWidget {
  const EmoIcon(this.e, {super.key, this.s = 12, this.color});
  final String e;
  final double s;
  final Color? color;

  @override
  Widget build(BuildContext context) => _line(_emotion[e] ?? _emotion['Sad']!, s, color ?? emotions[e] ?? noVoteColor);
}

/// v3.1: the A and V from the logo carry the vote. Λ ([up]) holds up or supports; V falls or is against.
class AvGlyph extends StatelessWidget {
  const AvGlyph(this.up, {super.key, this.s = 12, this.w = 3, required this.color});
  final bool up;
  final double s;
  final double w;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="$w" '
    'stroke-linecap="round" stroke-linejoin="round"><path d="${up ? 'M5 19 12 5l7 14' : 'M5 5l7 14 7-14'}"/></svg>',
    width: s,
    height: s,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// The Λ/V tally every card shows: votes that say it holds up, and votes that say it falls.
class AvTally extends StatelessWidget {
  const AvTally(this.n, {super.key});
  final LinkNode n;

  @override
  Widget build(BuildContext context) {
    Widget pill(bool up, int v) => Container(
      height: 15,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(color: up ? holdsUpColor : fallsColor, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AvGlyph(up, s: 9, w: 3.4, color: const Color(0xFFFFFFFF)),
          const SizedBox(width: 2),
          Text(
            '$v',
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF), height: 1.1),
          ),
        ],
      ),
    );
    return Semantics(
      label: '${n.upVotes} hold up, ${n.downVotes} fall',
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [pill(true, n.upVotes), const SizedBox(width: 3), pill(false, n.downVotes)]),
      ),
    );
  }
}

/// "Λ Support" or "V Against", in the side's colour.
class SideTag extends StatelessWidget {
  const SideTag(this.side, {super.key, required this.style, this.upper = false});
  final Side side;
  final TextStyle style;
  final bool upper;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AvGlyph(side == Side.support, s: (style.fontSize ?? 12) * 0.85, w: 3.4, color: style.color ?? side.color),
      const SizedBox(width: 2),
      Text(upper ? side.word.toUpperCase() : side.word, style: style),
    ],
  );
}

/// YouTube, TikTok, Facebook, X or news.
class PlatIcon extends StatelessWidget {
  const PlatIcon(this.k, {super.key, this.s = 16});
  final Kind k;
  final double s;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">${_platform[k]}</svg>', width: s, height: s);
}
