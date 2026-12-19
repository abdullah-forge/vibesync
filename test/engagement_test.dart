import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vibesync/data/habit.dart';
import 'package:vibesync/data/models.dart';
import 'package:vibesync/ui/cover_art.dart';
import 'package:vibesync/ui/cover_tint.dart';

Uint8List _solid(int w, int h, int r, int g, int b) {
  final out = Uint8List(w * h * 4);
  for (var i = 0; i < w * h; i++) {
    out[i * 4] = r;
    out[i * 4 + 1] = g;
    out[i * 4 + 2] = b;
    out[i * 4 + 3] = 255;
  }
  return out;
}

Battle _battle(int a, int b, int? mine) => Battle(
      id: 'x',
      kind: BattleKind.album,
      a: const Side('A', '', ArtSpec(0, 0)),
      b: const Side('B', '', ArtSpec(0, 1)),
      votesA: a,
      votesB: b,
      endsAt: DateTime(2030),
      myVote: mine,
    );

void main() {
  group('dominantColor', () {
    test('an orange cover floods orange, mid-bright', () {
      final c = dominantColor(_solid(40, 40, 230, 90, 30), 40, 40);
      final h = HSLColor.fromColor(c);
      expect(h.hue, inInclusiveRange(10, 30));
      expect(h.saturation, greaterThanOrEqualTo(0.64));
      expect(h.lightness, inInclusiveRange(0.47, 0.62));
    });

    test('a cream cover stays a calm neutral instead of inventing a hue', () {
      final c = dominantColor(_solid(40, 40, 240, 235, 215), 40, 40);
      final h = HSLColor.fromColor(c);
      expect(h.saturation, lessThanOrEqualTo(0.33));
      expect(h.lightness, greaterThan(0.5));
    });

    test('a black cover does not crash and is not near-black', () {
      final c = dominantColor(_solid(40, 40, 8, 8, 8), 40, 40);
      expect(c.computeLuminance(), greaterThan(0.01));
    });

    test('ink always has readable contrast on a flood', () {
      for (final c in [const Color(0xFFFF5A2E), const Color(0xFF2BB3A3), const Color(0xFF4C7CFF), const Color(0xFFE9B42E)]) {
        final f = flood(c);
        final ink = inkOn(f);
        final l1 = f.computeLuminance() + 0.05, l2 = ink.computeLuminance() + 0.05;
        expect((l1 > l2 ? l1 / l2 : l2 / l1), greaterThan(3.0), reason: '$c');
      }
    });
  });

  group('habit', () {
    final mon = DateTime(2027, 1, 4, 10), tue = DateTime(2027, 1, 5, 9), thu = DateTime(2027, 1, 7, 9);

    test('first vote starts a streak of 1', () {
      final h = const Habit().afterVote(mon);
      expect((h.streak, h.today, h.total), (1, 1, 1));
    });

    test('a second vote the same day keeps the streak and counts today', () {
      final h = const Habit().afterVote(mon).afterVote(mon);
      expect((h.streak, h.today, h.total), (1, 2, 2));
    });

    test('voting the next day extends the streak and resets today', () {
      final h = const Habit().afterVote(mon).afterVote(mon).afterVote(tue);
      expect((h.streak, h.today, h.best), (2, 1, 2));
    });

    test('missing a day ends the streak but keeps the best', () {
      final h = const Habit().afterVote(mon).afterVote(tue).afterVote(thu);
      expect((h.streak, h.best), (1, 2));
    });

    test('a streak is at risk until you vote today, and gone after a skipped day', () {
      final h = const Habit().afterVote(mon);
      expect(h.atRisk(tue), isTrue);
      expect(h.atRisk(mon), isFalse);
      expect(h.on(thu).streak, 0);
    });

    test('survives a save and load', () {
      final h = const Habit().afterVote(mon).afterVote(tue);
      final back = Habit.fromJson(h.toJson());
      expect((back.streak, back.best, back.total, back.lastDay), (h.streak, h.best, h.total, h.lastDay));
    });
  });

  group('crowdRecord', () {
    test('needs three battles with enough votes before it says anything', () {
      expect(crowdRecord([_battle(10, 2, 0), _battle(1, 1, 0)]), isNull);
    });

    test('counts picks that ended with the majority', () {
      final r = crowdRecord([_battle(10, 2, 0), _battle(3, 9, 0), _battle(4, 8, 1), _battle(5, 5, null)]);
      expect((r!.agree, r.of), (2, 3));
    });
  });
}
