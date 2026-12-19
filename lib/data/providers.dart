import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'cities.dart';
import 'habit.dart';
import 'local_store.dart';
import 'mock.dart';
import 'models.dart';
import 'session.dart';

// ---------------------------------------------------------------- battles

/// 'loading', 'ready' or 'error'. Demo mode is always 'ready'.
final battlesStatusProvider = NotifierProvider<_StatusNotifier, String>(_StatusNotifier.new);

class _StatusNotifier extends Notifier<String> {
  @override
  String build() => Config.live ? 'loading' : 'ready';
  void set(String v) => state = v;
}

final battlesProvider = NotifierProvider<BattlesNotifier, List<Battle>>(BattlesNotifier.new);

/// Demo mode: sample battles that tick up on a timer.
/// Live mode: rows from Supabase, fetched again on return to the app, on opening Home or
/// Battles (at most once a minute) and after your own vote. No Realtime here: pushing every
/// vote to every open phone would use up the free plan's live connections and messages.
class BattlesNotifier extends Notifier<List<Battle>> {
  final _rnd = Random();
  DateTime _fetchedAt = DateTime(0);

  @override
  List<Battle> build() {
    if (!Config.live) return _buildDemo();

    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    if (uid == null) return const [];
    final life = AppLifecycleListener(onResume: reload);
    ref.onDispose(life.dispose);
    Future.microtask(_loadLive);
    return const [];
  }

  // ---- demo

  List<Battle> _buildDemo() {
    final t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (state.isEmpty) return;
      final i = _rnd.nextInt(state.length);
      final b = state[i];
      final toA = _rnd.nextDouble() < b.fracA;
      final bump = 1 + _rnd.nextInt(3);
      state = [
        for (var j = 0; j < state.length; j++)
          if (j == i)
            b.copyWith(votesA: b.votesA + (toA ? bump : 0), votesB: b.votesB + (toA ? 0 : bump))
          else
            state[j],
      ];
    });
    ref.onDispose(t.cancel);
    return seedBattles();
  }

  // ---- live

  /// Battles still open, plus those that ended in the last week (so you can see how they went).
  /// Never the whole history: the list would grow forever and eat the free plan's bandwidth.
  Future<List<Battle>> _fetch() async {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 7)).toIso8601String();
    final rows = await sb
        .from('battles')
        .select('id, kind, a, b, votes_a, votes_b, ends_at, created_by, city, created_at')
        .gte('ends_at', cutoff)
        .order('created_at', ascending: false)
        .limit(100);
    final ids = [for (final r in rows) r['id'] as String];
    // Row level security returns only my own votes here.
    final mine = ids.isEmpty
        ? const <Map<String, dynamic>>[]
        : await sb.from('votes').select('battle_id, side').inFilter('battle_id', ids);
    final votes = {for (final v in mine) v['battle_id'] as String: (v['side'] as num).toInt()};
    _fetchedAt = DateTime.now();
    return [for (final r in rows) ?Battle.tryFromRow(r, myVote: votes[r['id']])];
  }

  /// Fetches again but keeps what is on screen until the new list arrives.
  Future<void> reload() async {
    if (!Config.live) return;
    try {
      state = await _fetch();
      ref.read(battlesStatusProvider.notifier).set('ready');
    } catch (_) {
      if (state.isEmpty) ref.read(battlesStatusProvider.notifier).set('error');
    }
  }

  /// Opening Home or Battles: fetch again unless the list is under a minute old.
  void refreshIfStale() {
    if (Config.live && DateTime.now().difference(_fetchedAt) > const Duration(minutes: 1)) {
      unawaited(reload());
    }
  }

  Future<void> _loadLive() async {
    final status = ref.read(battlesStatusProvider.notifier);
    status.set('loading');
    try {
      state = await _fetch();
      status.set('ready');
    } catch (_) {
      status.set('error');
    }
  }

  /// After your vote, the totals as the server has them, other people's votes included.
  Future<void> _freshCounts(String id) async {
    try {
      final r = await sb.from('battles').select('votes_a, votes_b').eq('id', id).single();
      state = [
        for (final b in state)
          if (b.id == id)
            b.copyWith(votesA: (r['votes_a'] as num).toInt(), votesB: (r['votes_b'] as num).toInt())
          else
            b,
      ];
    } catch (_) {
      // The count shown already includes your vote; the next refresh brings the rest.
    }
  }

  // ---- actions

  final _sending = <String>{};

  /// Counts the vote on screen at once, then tells the server. Returns false when the vote
  /// did not count: already voted, battle over, not your city, a second tap, or no connection.
  /// Only a vote the server accepted adds to your streak.
  Future<bool> vote(String id, int side) async {
    final before = state.where((b) => b.id == id).firstOrNull;
    if (before == null || !before.votableBy(ref.read(myCityProvider)) || !_sending.add(id)) return false;
    state = [
      for (final b in state)
        if (b.id == id)
          b.copyWith(myVote: side, votesA: b.votesA + (side == 0 ? 1 : 0), votesB: b.votesB + (side == 1 ? 1 : 0))
        else
          b,
    ];
    try {
      if (Config.live) {
        await sb.from('votes').insert({'battle_id': id, 'side': side});
        unawaited(_freshCounts(id));
        ref.invalidate(cityWarProvider);
      }
      ref.read(habitProvider.notifier).recordVote();
      return true;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        // Already counted, from another phone. Show the server's version.
        unawaited(reload());
        return true;
      }
      _restore(before);
      return false;
    } catch (_) {
      _restore(before);
      return false;
    } finally {
      _sending.remove(id);
    }
  }

  void _restore(Battle b) => state = [
    for (final x in state)
      if (x.id == b.id) b else x,
  ];

  /// Drops a battle from the list (you removed it, or it was hidden for breaking the rules).
  void forget(String id) => state = [
    for (final b in state)
      if (b.id != id) b,
  ];

  /// Throws if the server refuses (not signed in, bad length).
  Future<void> add(Battle b) async {
    if (!Config.live) {
      state = [b, ...state];
      return;
    }
    final row = await sb
        .from('battles')
        .insert({
          'kind': b.kind.name,
          'a': b.a.toJson(),
          'b': b.b.toJson(),
          'ends_at': b.endsAt.toUtc().toIso8601String(),
          if (b.city != null) 'city': b.city,
        })
        .select()
        .single();
    final created = Battle.fromRow(row);
    if (!state.any((x) => x.id == created.id)) state = [created, ...state];
  }
}

/// The last version of each battle seen, so a screen that is open while the list
/// refreshes never loses its battle for a frame.
final _lastSeen = <String, Battle>{};

final battleProvider = Provider.family<Battle, String>((ref, id) {
  final b = ref.watch(battlesProvider).where((b) => b.id == id).firstOrNull;
  if (b != null) return _lastSeen[id] = b;
  final last = _lastSeen[id];
  if (last != null) return last;
  throw StateError('Battle $id is not loaded');
});

/// The battle to put in front of you: demo mode uses b1; live mode uses the newest
/// open battle (it stays put after you vote, so you see the result land).
final featuredBattleProvider = Provider<Battle?>((ref) {
  final all = ref.watch(battlesProvider);
  if (!Config.live) return all.where((b) => b.id == 'b1').firstOrNull;
  if (all.isEmpty) return null;
  final myCity = ref.watch(myCityProvider);
  final open = all.where((b) => b.endsAt.isAfter(DateTime.now())).toList();
  final mine = open.where((b) => b.canVote(myCity));
  return mine.firstOrNull ?? open.firstOrNull ?? all.first;
});

// ---------------------------------------------------------------- leaders

final leadersProvider = FutureProvider<List<Voter>>((ref) async {
  if (!Config.live) return weeklyVoters;
  final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
  final rows = await sb.from('weekly_voters').select();
  var rank = 0;
  return [
    for (final r in rows)
      (
        rank: ++rank,
        name: r['name'] as String,
        votes: (r['votes'] as num).toInt(),
        tone: (r['name'] as String).codeUnits.fold<int>(0, (a, c) => a + c) % 6,
        me: r['user_id'] == uid,
      ),
  ];
});

// ---------------------------------------------------------------- cities

/// The city you live in. Demo mode pretends it is Lahore.
final myCityProvider = NotifierProvider<CityNotifier, String?>(CityNotifier.new);

class CityNotifier extends Notifier<String?> {
  @override
  String? build() {
    if (!Config.live) return 'Lahore';
    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    if (uid == null) return null;
    Future.microtask(() => _load(uid));
    return sb.auth.currentUser?.userMetadata?['city'] as String?;
  }

  Future<void> _load(String uid) async {
    try {
      final row = await sb.from('profiles').select('city').eq('id', uid).single();
      state = row['city'] as String?;
    } catch (_) {
      // Keep the city from sign-up.
    }
  }

  /// Returns null when it worked, or a short reason to show the person.
  /// The database allows one change every 30 days, so nobody can hop between cities to vote.
  Future<String?> change(String city) async {
    if (Config.live) {
      final uid = sb.auth.currentUser?.id;
      if (uid == null) return 'Sign in first.';
      try {
        await sb.from('profiles').update({'city': city}).eq('id', uid);
      } on PostgrestException catch (e) {
        return e.code == 'P0001' ? e.message : 'Could not change your city. Try again.';
      } catch (_) {
        return 'Could not change your city. Check your connection.';
      }
    }
    state = city;
    return null;
  }
}

/// How each city voted in one battle. Cities with fewer than 3 votes are hidden by the database.
/// Reloads when the battle's total changes.
final battleCitySplitProvider = FutureProvider.autoDispose.family<List<CitySplit>, String>((ref, id) async {
  final total = ref.watch(battleProvider(id).select((b) => b.total));
  if (!Config.live) return demoCitySplit(id, total);
  final rows = await sb.from('battle_city_split').select().eq('battle_id', id);
  return [
    for (final r in rows)
      (city: r['city'] as String, votesA: (r['votes_a'] as num).toInt(), votesB: (r['votes_b'] as num).toInt()),
  ]..sort((x, y) => (y.votesA + y.votesB).compareTo(x.votesA + x.votesB));
});

/// Votes per city over the last 7 days.
final cityWarProvider = FutureProvider<List<CityWar>>((ref) async {
  if (!Config.live) return demoCityWar;
  final rows = await sb.from('city_war').select();
  return [
    for (final r in rows)
      (city: r['city'] as String, votes: (r['votes'] as num).toInt(), voters: (r['voters'] as num).toInt()),
  ]..sort((x, y) => y.votes.compareTo(x.votes));
});

// ---------------------------------------------------------------- library

final savedProvider = NotifierProvider<SavedNotifier, Set<String>>(SavedNotifier.new);

/// Albums you saved. Kept on the phone, per account, so they survive a restart.
class SavedNotifier extends Notifier<Set<String>> {
  String _key = 'saved.demo';

  @override
  Set<String> build() {
    final uid = Config.live ? ref.watch(sessionProvider.select((s) => s?.user.id)) : null;
    _key = 'saved.${uid ?? 'demo'}';
    final stored = ref.watch(prefsProvider).getStringList(_key);
    if (stored != null) return stored.toSet();
    return Config.live ? <String>{} : {'currents', 'blonde', 'mustt-mustt', 'in-rainbows'};
  }

  void toggle(String id) {
    state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};
    ref.read(prefsProvider).setStringList(_key, state.toList());
  }
}

// ---------------------------------------------------------------- feed

final feedProvider = NotifierProvider<FeedNotifier, List<Post>>(FeedNotifier.new);

class FeedNotifier extends Notifier<List<Post>> {
  @override
  List<Post> build() => seedFeed();

  void react(String postId, String label) => state = [for (final p in state) p.id == postId ? p.toggle(label) : p];

  void shareNowPlaying() {
    final np = myNowPlaying;
    state = [
      Post(
        id: 'mine-${state.length}',
        author: me,
        kind: PostKind.nowPlaying,
        album: np.album,
        track: np.track,
        text: '',
        ago: 'now',
        live: true,
      ),
      ...state,
    ];
  }
}
