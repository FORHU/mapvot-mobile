// Where the mind map sits on the globe. Positions are worked out in reference pixels at
// [refZoom] around the headline's city and turned into latitude/longitude, so every card
// is a place on the map: it grows and shrinks with the map and turns into a dot when the
// map is zoomed out. v4 ring: 2 Against links on the left, 2 Support links on the right, with
// page dots for the rest. Each deeper level is 75% the size of the one above; opening a link
// zooms in by 1/[sub] so its own links read at full size.

import 'dart:math' as math;

import 'links.dart';
import 'models.dart';

/// Zoom at which the headline's ring of links shows at full size.
const refZoom = 7.0;

/// Each level of links is this much smaller than the one above.
const sub = 0.75;

/// Zoom levels between one level of links and the next (zooming in by 1/[sub]).
final double levelZoom = math.log(1 / sub) / math.ln2;

/// Card width at full size.
const cardW = 124.0;

/// Card heights at full size: a claim, and the headline.
const cardH = 140.0, rootH = 200.0;

enum GeoKind { card, label, empty, pager, voices }

class GeoItem {
  GeoItem(
    this.kind,
    this.n,
    this.x,
    this.y,
    this.u, {
    this.side,
    this.parent,
    this.depth = 0,
    this.count = 0,
    this.page = 0,
    this.pages = 1,
    this.more = false,
  });

  final GeoKind kind;
  final LinkNode n;

  /// Reference pixels from the headline's city: x east, y south.
  final double x, y;

  /// Size relative to a full-size card.
  final double u;
  final Side? side;
  final GeoItem? parent;
  final int depth;

  /// Links on this side (labels), or voices on this link.
  final int count;
  final int page, pages;

  /// An empty slot on a page after the first.
  final bool more;

  double lat = 0, lng = 0;

  String get key => switch (kind) {
    GeoKind.card => 'c:${n.id}',
    GeoKind.label => 'l:${n.id}:${side!.name}',
    GeoKind.empty => 'e:${n.id}:${side!.name}',
    GeoKind.pager => 'p:${n.id}',
    GeoKind.voices => 'v:${n.id}',
  };
}

class Geo {
  Geo(this.items, this.focus, this.focusItem);
  final List<GeoItem> items;

  /// The link (or the headline) whose links are showing.
  final LinkNode focus;
  final GeoItem focusItem;

  /// Zoom where [focusItem]'s own links read at full size.
  double get zoom => refZoom + focusItem.depth * levelZoom;
}

/// Lays out the headline, the open link's path down from it, and the open link's links.
/// [page] holds the page each link is on; [voices] counts the voices on a link.
Geo buildGeo(Story s, LinkNode root, LinkNode focus, Map<String, int> page, int Function(LinkNode) voices) {
  final path = {for (final n in focus.path) n.id};
  final items = <GeoItem>[];
  // Mercator at the reference zoom: 512 px tiles, so the world is 512·2^z px wide.
  final pxDeg = 512 * math.pow(2, refZoom) / 360;
  final cosLat = math.cos(s.lat * math.pi / 180);
  GeoItem add(GeoItem it) {
    it.lng = s.lng + it.x / pxDeg;
    it.lat = (s.lat - it.y * cosLat / pxDeg).clamp(-85.0, 85.0);
    items.add(it);
    return it;
  }

  final rootIt = add(GeoItem(GeoKind.card, root, 0, -90, 1));
  GeoItem? focusIt;

  void ring(GeoItem par) {
    final n = par.n;
    if (n.id == focus.id) focusIt = par;
    final u = par.depth == 0 ? 1.0 : par.u * sub;
    final ph = (n.root ? rootH : cardH) * par.u, pw = cardW * par.u, ch = cardH * u;
    // two slots per side, beside the parent: one above its middle, one below
    final sx = pw / 2 + cardW * u / 2 + 28 * u, sy = ch / 2 + 8 * u;
    final slots = [(sx, -sy), (sx, sy)];
    final open = n.id == focus.id;
    final pages = pagesOf(n);
    final pg = (page[n.id] ?? 0).clamp(0, pages - 1);
    var bottom = par.y + ph / 2;
    for (final side in Side.values) {
      final P = sidePage(n, side, pg);
      final sg = side == Side.against ? -1 : 1;
      if (open) {
        add(
          GeoItem(GeoKind.label, n, par.x + sg * slots[0].$1, par.y + slots[0].$2 - ch / 2 - 22 * u, u, side: side, parent: par, count: P.all.length),
        );
        if (P.items.isEmpty) {
          add(GeoItem(GeoKind.empty, n, par.x + sg * slots[0].$1, par.y, u, side: side, parent: par, more: P.all.isNotEmpty));
        }
      }
      for (var i = 0; i < P.items.length; i++) {
        final c = P.items[i];
        final (sx, sy) = slots[i];
        final it = add(GeoItem(GeoKind.card, c, par.x + sg * sx, par.y + sy, u, side: side, parent: par, depth: par.depth + 1));
        bottom = math.max(bottom, par.y + sy + ch / 2);
        if (path.contains(c.id)) ring(it);
      }
    }
    if (open && pages > 1) add(GeoItem(GeoKind.pager, n, par.x, bottom + 24 * u, u, parent: par, page: pg, pages: pages));
    final v = n.root ? 0 : voices(n);
    if (open && v > 0) add(GeoItem(GeoKind.voices, n, par.x, bottom + (pages > 1 ? 58 : 24) * u, par.u, parent: par, count: v));
  }

  ring(rootIt);
  return Geo(items, focus, focusIt ?? rootIt);
}
