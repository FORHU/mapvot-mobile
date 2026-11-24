// Line icons from the Mapvot phone prototype (24px grid, drawn in the given colour).

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum Ic {
  globe('<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>'),
  pulse('<path d="M3 12h4l3-8 4 16 3-8h4"/>'),
  mic('<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>'),
  wave('<path d="M3 10v4M7 7v10M11 4v16M15 8v8M19 10v4"/>'),
  branch(
    '<circle cx="6" cy="6" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="12" cy="19" r="2.5"/><path d="M6 8.5c0 5 6 4 6 8M18 8.5c0 5-6 4-6 8"/>',
  ),
  search('<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>'),
  grid(
    '<circle cx="7" cy="7" r="3" fill="#000"/><circle cx="17" cy="7" r="3" fill="#000"/><circle cx="7" cy="17" r="3" fill="#000"/><circle cx="17" cy="17" r="3" fill="#000"/>',
  ),
  x('<path d="M6 6l12 12M18 6 6 18"/>'),
  arrow('<path d="M5 12h14M13 6l6 6-6 6"/>'),
  back('<path d="M19 12H5M11 6l-6 6 6 6"/>'),
  chev('<path d="m9 6 6 6-6 6"/>'),
  down('<path d="m6 9 6 6 6-6"/>'),
  up('<path d="m6 15 6-6 6 6"/>'),
  ext('<path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/>'),
  nav('<path d="M3 11 21 3l-8 18-2-8-8-2Z"/>'),
  home('<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.5" fill="#000"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>'),
  alert('<path d="M12 3 2 20h20L12 3Z"/><path d="M12 10v4M12 17h.01"/>'),
  clock('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
  check('<path d="m5 12 5 5 9-10"/>'),
  plus('<path d="M12 5v14M5 12h14"/>'),
  stop('<rect x="7" y="7" width="10" height="10" rx="2"/>'),
  play('<path d="M8 5v14l11-7L8 5Z" fill="#000"/>'),
  pause('<rect x="7" y="5" width="3.5" height="14" rx="1" fill="#000"/><rect x="13.5" y="5" width="3.5" height="14" rx="1" fill="#000"/>'),
  shield('<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6l-8-3Z"/>'),
  star('<path d="m12 3 2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9L12 3Z"/>'),
  scale('<path d="M12 4v16M5 20h14M4 8h16M7 8l-3 6a3 3 0 0 0 6 0L7 8ZM17 8l-3 6a3 3 0 0 0 6 0l-3-6Z"/>'),
  pin('<path d="M12 21s-7-6.2-7-11a7 7 0 0 1 14 0c0 4.8-7 11-7 11Z"/><circle cx="12" cy="10" r="2.5"/>'),
  flame('<path d="M12 3c1 4 5 5 5 10a5 5 0 0 1-10 0c0-2.5 1.5-3.5 2-5 1 1.5 2 2 3 2-1-2-1-5 0-7Z"/>'),
  arcs('<path d="M4 18c2-8 14-8 16 0"/><circle cx="4" cy="18" r="1.5"/><circle cx="20" cy="18" r="1.5"/><path d="M8 18c1-4 7-4 8 0"/>'),
  eye('<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>'),
  gauge('<path d="M4 17a8 8 0 1 1 16 0"/><path d="m12 17 4-5"/>'),
  sun('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5 19 19M5 19l1.5-1.5M17.5 6.5 19 5"/>'),
  moon('<path d="M20 14A8 8 0 1 1 10 4a6 6 0 0 0 10 10Z"/>'),
  auto('<circle cx="12" cy="12" r="9"/><path d="M12 3a9 9 0 0 1 0 18Z" fill="#000"/>'),
  link(
    '<path d="M10 14a4.5 4.5 0 0 0 6.4 0l3-3a4.5 4.5 0 0 0-6.4-6.4l-1.2 1.2"/><path d="M14 10a4.5 4.5 0 0 0-6.4 0l-3 3a4.5 4.5 0 0 0 6.4 6.4l1.2-1.2"/>',
  ),
  refresh('<path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 4v7h-7"/>'),
  wifi('<path d="M2 9a15 15 0 0 1 20 0M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0"/><circle cx="12" cy="19.5" r="1" fill="#000"/>'),
  expand('<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>'),
  replay('<path d="M4 12a8 8 0 1 0 3-6.2"/><path d="M4 4v5h5"/><path d="m11 9 4 3-4 3V9Z" fill="#000"/>');

  const Ic(this.paths);
  final String paths;
}

class Icn extends StatelessWidget {
  const Icn(this.n, {super.key, this.s = 20, this.w = 1.9, this.color});

  final Ic n;
  final double s;
  final double w;

  /// Defaults to the surrounding text colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" '
      'stroke-width="$w" stroke-linecap="round" stroke-linejoin="round">${n.paths}</svg>',
      width: s,
      height: s,
      colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
    );
  }
}
