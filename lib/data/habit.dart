import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_store.dart';
import 'models.dart';
import 'session.dart';

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// What the phone remembers about how you use the app: a daily streak and today's count.
/// Kept on the phone only. Nothing here is sent anywhere, and nothing is invented.
@immutable
class Habit {
  const Habit({this.streak = 0, this.best = 0, this.today = 0, this.total = 0, this.lastDay});

  final int streak, best, today, total;
  final String? lastDay; // local date of the last vote, yyyy-mm-dd

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        streak: (j['streak'] as num?)?.toInt() ?? 0,
        best: (j['best'] as num?)?.toInt() ?? 0,
        today: (j['today'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
        lastDay: j['lastDay'] as String?,
      );

  Map<String, dynamic> toJson() =>
      {'streak': streak, 'best': best, 'today': today, 'total': total, 'lastDay': lastDay};

  /// This record as it reads on [now]: today's count resets at midnight and a streak
  /// that skipped a whole day is over.
  Habit on(DateTime now) {
    final t = dayKey(now), y = dayKey(DateTime(now.year, now.month, now.day - 1));
    if (lastDay == t) return this;
    if (lastDay == y) return Habit(streak: streak, best: best, total: total, lastDay: lastDay);
    return Habit(best: best, total: total, lastDay: lastDay);
  }

  /// True when the streak is alive but today has no vote yet.
  bool atRisk(DateTime now) {
    final v = on(now);
    return v.streak > 0 && v.today == 0;
  }

  /// The record after one more vote on [now].
  Habit afterVote(DateTime now) {
    final v = on(now);
    final t = dayKey(now);
    final streakNow = v.today > 0 ? v.streak : v.streak + 1;
    return Habit(
      streak: streakNow,
      best: streakNow > best ? streakNow : best,
      today: v.today + 1,
      total: total + 1,
      lastDay: t,
    );
  }
}

final habitProvider = NotifierProvider<HabitNotifier, Habit>(HabitNotifier.new);

class HabitNotifier extends Notifier<Habit> {
  String _key = 'habit.demo';

  @override
  Habit build() {
    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    _key = 'habit.${uid ?? 'demo'}';
    final raw = ref.watch(prefsProvider).getString(_key);
    if (raw == null) return const Habit();
    try {
      return Habit.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return const Habit(); // a damaged record should never crash the app
    }
  }

  void recordVote([DateTime? now]) {
    state = state.afterVote(now ?? DateTime.now());
    ref.read(prefsProvider).setString(_key, jsonEncode(state.toJson()));
  }
}

/// How often your picks ended up with the majority, over battles with at least
/// [minVotes] votes. Null until you have [minBattles] of them.
({int agree, int of})? crowdRecord(List<Battle> all, {int minVotes = 3, int minBattles = 3}) {
  var agree = 0, of = 0;
  for (final b in all) {
    final mine = b.myVote;
    if (mine == null || b.total < minVotes) continue;
    of++;
    final share = mine == 0 ? b.fracA : 1 - b.fracA;
    if (share >= 0.5) agree++;
  }
  return of < minBattles ? null : (agree: agree, of: of);
}
