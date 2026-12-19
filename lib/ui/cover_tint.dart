import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cover_art.dart';

/// Ink colours that sit on a flooded screen: near-black and warm cream.
const kDarkInk = Color(0xFF14100C);
const kLightInk = Color(0xFFFFF7EA);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance() + 0.05;
  final lb = b.computeLuminance() + 0.05;
  return la > lb ? la / lb : lb / la;
}

/// Whichever of the two inks reads better on [bg].
Color inkOn(Color bg) => _contrast(bg, kDarkInk) >= _contrast(bg, kLightInk) ? kDarkInk : kLightInk;

/// How loud a colour is: saturated and neither dark nor washed out.
double vividness(Color c) {
  final h = HSLColor.fromColor(c);
  return h.saturation * (1 - (2 * h.lightness - 1).abs());
}

/// Pulls a colour into the range that works as a whole-screen ground:
/// saturated, mid-bright, never muddy and never neon.
Color flood(Color c) {
  final h = HSLColor.fromColor(c);
  return h
      .withSaturation(h.saturation.clamp(0.64, 0.95))
      .withLightness(h.lightness.clamp(0.47, 0.62))
      .toColor();
}

/// The loudest colour of the generated poster, used until (or instead of) the real cover.
Color fallbackTint(ArtSpec art) {
  final p = kPalettes[art.pal % kPalettes.length];
  var best = p[1];
  for (final c in p) {
    if (vividness(c) > vividness(best)) best = c;
  }
  return flood(best);
}

/// The colour a real cover is known by. Works on raw RGBA bytes so it can be tested.
///
/// Grey, black and white pixels are ignored; the rest vote by how vivid they are.
/// A cover with almost nothing vivid (cream, black and white) returns a calm
/// neutral instead of a made-up hue.
@visibleForTesting
Color dominantColor(Uint8List rgba, int w, int h) {
  const buckets = 12;
  final weight = List<double>.filled(buckets, 0);
  final rs = List<double>.filled(buckets, 0);
  final gs = List<double>.filled(buckets, 0);
  final bs = List<double>.filled(buckets, 0);
  var ar = 0.0, ag = 0.0, ab = 0.0, an = 0;
  var n = 0;
  final count = w * h;
  final step = math.max(1, count ~/ 12000);
  for (var i = 0; i < count; i += step) {
    if (rgba[i * 4 + 3] < 128) continue;
    final r = rgba[i * 4] / 255, g = rgba[i * 4 + 1] / 255, b = rgba[i * 4 + 2] / 255;
    final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
    final v = mx, s = mx == 0 ? 0.0 : (mx - mn) / mx;
    n++;
    if (v > 0.18) {
      ar += r;
      ag += g;
      ab += b;
      an++;
    }
    if (s < 0.28 || v < 0.22) continue;
    final d = mx - mn;
    double hue;
    if (mx == r) {
      hue = ((g - b) / d) % 6;
    } else if (mx == g) {
      hue = (b - r) / d + 2;
    } else {
      hue = (r - g) / d + 4;
    }
    final k = ((hue * 2).floor()) % buckets; // 12 buckets of 30 degrees
    final wgt = s * s * (0.4 + v);
    weight[k] += wgt;
    rs[k] += r * wgt;
    gs[k] += g * wgt;
    bs[k] += b * wgt;
  }
  var best = 0;
  for (var k = 1; k < buckets; k++) {
    if (weight[k] > weight[best]) best = k;
  }
  if (n > 0 && weight[best] / n >= 0.03) {
    final c = Color.from(
        alpha: 1, red: rs[best] / weight[best], green: gs[best] / weight[best], blue: bs[best] / weight[best]);
    return flood(c);
  }
  // Nothing vivid: a calm neutral from the overall average.
  if (an == 0) return const Color(0xFF5A564D);
  final avg = Color.from(alpha: 1, red: ar / an, green: ag / an, blue: ab / an);
  final hsl = HSLColor.fromColor(avg);
  return hsl
      .withSaturation(hsl.saturation.clamp(0.0, 0.32))
      .withLightness(hsl.lightness.clamp(0.36, 0.8))
      .toColor();
}

/// Dominant colour of a real cover, by its image URL (Cover Art Archive or Apple).
/// Null when the image cannot be fetched or decoded.
final coverTintProvider = FutureProvider.family<Color?, String>((ref, url) async {
  final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
  final done = Completer<ui.Image?>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!done.isCompleted) done.complete(info.image);
    },
    onError: (_, _) {
      if (!done.isCompleted) done.complete(null);
    },
  );
  stream.addListener(listener);
  try {
    final img = await done.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
    if (img == null) return null;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    return dominantColor(data.buffer.asUint8List(), img.width, img.height);
  } catch (_) {
    return null;
  } finally {
    stream.removeListener(listener);
  }
});

/// The colour for a cover: its real one when known, the poster's loudest colour until then.
Color tintOf(WidgetRef ref, ArtSpec art) {
  final fallback = fallbackTint(art);
  final url = art.imageAt(200);
  if (url == null) return fallback;
  return ref.watch(coverTintProvider(url)).value ?? fallback;
}
