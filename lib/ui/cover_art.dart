import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/links.dart';

/// Curated palettes: [ground, a, b, c]. No violet anywhere.
const List<List<Color>> kPalettes = [
  [Color(0xFFB3261E), Color(0xFFF2E8D5), Color(0xFF141210), Color(0xFFFF8A3D)],
  [Color(0xFF1F3FBF), Color(0xFFF2E8D5), Color(0xFFFFD23F), Color(0xFFFF5A4D)],
  [Color(0xFF17402B), Color(0xFFD7FF3A), Color(0xFFF2E8D5), Color(0xFFFF7A3D)],
  [Color(0xFFE9B42E), Color(0xFF141210), Color(0xFFF2E8D5), Color(0xFFC8321E)],
  [Color(0xFF121110), Color(0xFFF2E8D5), Color(0xFFFF5A2E), Color(0xFF2BB3A3)],
  [Color(0xFFA9D3E8), Color(0xFF12274A), Color(0xFFF2E8D5), Color(0xFFF26A2E)],
  [Color(0xFFF2A7B8), Color(0xFFC21F3A), Color(0xFFF2E8D5), Color(0xFF141210)],
  [Color(0xFF0F5D5A), Color(0xFFF2E8D5), Color(0xFFE9B42E), Color(0xFFFF5A2E)],
  [Color(0xFFEDE6D6), Color(0xFF141210), Color(0xFFC8321E), Color(0xFF1F3FBF)],
  [Color(0xFFF26A2E), Color(0xFF141210), Color(0xFFF2E8D5), Color(0xFFFFD23F)],
];

/// Which artwork a tile shows.
///
/// If [mbid] (a MusicBrainz release-group id) is set, the real cover is loaded
/// from the Cover Art Archive. The generated poster below it is what you see
/// while that loads, when you are offline, and when an album has no cover.
@immutable
class ArtSpec {
  const ArtSpec(this.style, this.pal, [this.seed = 1, this.mbid, this.url]);

  factory ArtSpec.fromId(String id) {
    var h = 17;
    for (final c in id.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return ArtSpec(h % 8, (h ~/ 8) % kPalettes.length, h);
  }

  factory ArtSpec.fromJson(Map<String, dynamic> j) => ArtSpec(
        (j['style'] as num?)?.toInt() ?? 0,
        (j['pal'] as num?)?.toInt() ?? 0,
        (j['seed'] as num?)?.toInt() ?? 1,
        j['mbid'] is String ? j['mbid'] as String : null,
        coverArtOrNull(j['art']),
      );

  Map<String, dynamic> toJson() => {
        'style': style,
        'pal': pal,
        'seed': seed,
        if (mbid != null) 'mbid': mbid,
        if (url != null) 'art': url,
      };

  final int style;
  final int pal;
  final int seed;
  final String? mbid;

  /// Artwork URL (Apple, Audius or Jamendo), for songs and albums found through search.
  final String? url;

  /// Where the real cover lives at about [px] pixels, or null when there is none.
  String? imageAt(int px) {
    if (url != null) return coverAt(url!, px);
    if (mbid != null) return 'https://coverartarchive.org/release-group/$mbid/front-${px > 250 ? 500 : 250}';
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is ArtSpec &&
      other.style == style &&
      other.pal == pal &&
      other.seed == seed &&
      other.mbid == mbid &&
      other.url == url;

  @override
  int get hashCode => Object.hash(style, pal, seed, mbid, url);
}

class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.spec,
    this.size,
    this.radius = S.coverRadius,
    this.circle = false,
  });

  final ArtSpec spec;
  final double? size;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    Widget art = AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _CoverPainter(spec),
              size: Size.infinite,
            ),
          ),
          if (spec.url != null || spec.mbid != null) _CoverImage(spec: spec),
        ],
      ),
    );
    art = circle
        ? ClipOval(child: art)
        : ClipRRect(borderRadius: BorderRadius.circular(radius), child: art);
    return size == null ? art : SizedBox(width: size, height: size, child: art);
  }
}

/// The real cover, fading in over the generated one. Any failure leaves the
/// generated art showing.
class _CoverImage extends StatelessWidget {
  const _CoverImage({required this.spec});
  final ArtSpec spec;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth.isFinite ? c.maxWidth : 200.0;
      final px = (w * MediaQuery.devicePixelRatioOf(context)).round();
      final url = spec.imageAt(px);
      if (url == null) return const SizedBox.shrink();
      return Image.network(
        url,
        fit: BoxFit.cover,
        cacheWidth: px > 250 ? 500 : 250,
        gaplessPlayback: true,
        frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: sync ? Duration.zero : const Duration(milliseconds: 250),
          child: child,
        ),
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    });
  }
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.spec);
  final ArtSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = kPalettes[spec.pal % kPalettes.length];
    final rnd = math.Random(spec.seed);
    Paint fill(Color c) => Paint()..color = c;

    canvas.drawRect(Offset.zero & size, fill(p[0]));

    switch (spec.style % 8) {
      case 0: // offset rings
        final c = Offset(s * (0.5 + rnd.nextDouble() * 0.2),
            s * (0.35 + rnd.nextDouble() * 0.2));
        for (var i = 6; i >= 1; i--) {
          canvas.drawCircle(c, s * 0.095 * i, fill(i.isEven ? p[1] : p[2]));
        }
        canvas.drawCircle(c, s * 0.05, fill(p[3]));
        break;

      case 1: // sun over stripes
        canvas.drawCircle(Offset(s * 0.5, s * 0.46), s * 0.3, fill(p[1]));
        for (var i = 0; i < 7; i++) {
          final y = s * 0.56 + i * s * 0.065;
          canvas.drawRect(
              Rect.fromLTWH(0, y, s, s * 0.036 + i * s * 0.004), fill(p[0]));
        }
        canvas.drawRect(Rect.fromLTWH(0, s * 0.9, s, s * 0.1), fill(p[2]));
        break;

      case 2: // dot grid and one big circle
        const n = 9;
        final gap = s / n;
        for (var y = 0; y < n; y++) {
          for (var x = 0; x < n; x++) {
            canvas.drawCircle(Offset(gap * (x + .5), gap * (y + .5)), gap * 0.14,
                fill(p[1].withValues(alpha: 0.55)));
          }
        }
        canvas.drawCircle(Offset(s * 0.58, s * 0.58), s * 0.27, fill(p[3]));
        canvas.drawCircle(Offset(s * 0.58, s * 0.58), s * 0.12, fill(p[2]));
        break;

      case 3: // diagonal bands
        final cols = [p[1], p[2], p[3], p[1]];
        for (var i = 0; i < 4; i++) {
          final x = s * (0.1 + i * 0.22);
          final path = Path()
            ..moveTo(x, 0)
            ..lineTo(x + s * 0.14, 0)
            ..lineTo(x + s * 0.14 - s * 0.5, s)
            ..lineTo(x - s * 0.5, s)
            ..close();
          canvas.drawPath(path, fill(cols[i]));
        }
        break;

      case 4: // quarter-circle tiles
        const n = 3;
        final t = s / n;
        final cols = [p[1], p[2], p[3]];
        for (var j = 0; j < n; j++) {
          for (var i = 0; i < n; i++) {
            final k = rnd.nextInt(4);
            final x = i * t, y = j * t;
            final corner = [
              Offset(x, y),
              Offset(x + t, y),
              Offset(x + t, y + t),
              Offset(x, y + t),
            ][k];
            canvas.drawArc(Rect.fromCircle(center: corner, radius: t),
                k * math.pi / 2, math.pi / 2, true, fill(cols[(i + j) % 3]));
          }
        }
        break;

      case 5: // rising arcs
        final c = Offset(s * 0.5, s * 0.95);
        for (var i = 5; i >= 1; i--) {
          canvas.drawCircle(c, s * 0.17 * i, fill([p[1], p[3], p[2], p[1], p[3]][i - 1]));
        }
        canvas.drawRect(Rect.fromLTWH(0, s * 0.95, s, s * 0.05), fill(p[0]));
        break;

      case 6: // circle, square, rule
        canvas.drawRect(
            Rect.fromLTWH(s * 0.12, s * 0.12, s * 0.38, s * 0.38), fill(p[2]));
        canvas.drawCircle(Offset(s * 0.62, s * 0.52), s * 0.3, fill(p[1]));
        canvas.drawRect(Rect.fromLTWH(s * 0.12, s * 0.86, s * 0.76, s * 0.025),
            fill(p[3]));
        break;

      default: // vertical bars
        const n = 8;
        final w = s / n;
        for (var i = 0; i < n; i++) {
          final h = s * (0.25 + rnd.nextDouble() * 0.6);
          canvas.drawRect(Rect.fromLTWH(i * w + w * 0.14, s - h, w * 0.72, h),
              fill(i.isEven ? p[1] : p[3]));
        }
        canvas.drawCircle(Offset(s * 0.78, s * 0.2), s * 0.09, fill(p[2]));
    }

    // Print texture, so covers read as printed sleeves and not as vector patterns:
    // fine speckle, a faint fold near the spine, and a hairline edge.
    final dark = <Offset>[], light = <Offset>[];
    final n = (s * s / 90).clamp(80, 700).toInt();
    for (var i = 0; i < n; i++) {
      final o = Offset(rnd.nextDouble() * s, rnd.nextDouble() * s);
      (rnd.nextBool() ? dark : light).add(o);
    }
    final dot = math.max(1.0, s * 0.007);
    canvas.drawPoints(ui.PointMode.points, dark,
        Paint()..color = const Color(0x1A000000)..strokeWidth = dot..strokeCap = StrokeCap.round);
    canvas.drawPoints(ui.PointMode.points, light,
        Paint()..color = const Color(0x16FFFFFF)..strokeWidth = dot..strokeCap = StrokeCap.round);
    canvas.drawRect(Rect.fromLTWH(s * 0.045, 0, s * 0.012, s), fill(const Color(0x14FFFFFF)));
    canvas.drawRect(Rect.fromLTWH(s * 0.057, 0, s * 0.02, s), fill(const Color(0x0F000000)));
    canvas.drawRect(Offset.zero & size,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x24000000));
  }

  @override
  bool shouldRepaint(_CoverPainter old) => old.spec != spec;
}
