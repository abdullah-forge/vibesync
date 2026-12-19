import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/habit.dart';
import '../../data/mock.dart';
import '../../data/providers.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/cover_tint.dart';
import '../../ui/responsive.dart';
import '../donate/donate.dart';
import 'battle_widgets.dart';
import 'city_widgets.dart';
import 'create_battle_sheet.dart';
import 'swipe_deck.dart';

int _weekOfYear(DateTime d) {
  final doy = d.difference(DateTime(d.year, 1, 1)).inDays + 1;
  return ((doy - d.weekday + 10) ~/ 7).clamp(1, 53);
}

class BattlesScreen extends ConsumerStatefulWidget {
  const BattlesScreen({super.key});
  @override
  ConsumerState<BattlesScreen> createState() => _BattlesScreenState();
}

class _BattlesScreenState extends ConsumerState<BattlesScreen> {
  int _tab = 0;

  /// Title row and tabs. [ink] is set when they sit on a flooded Swipe screen.
  Widget _header(Color? ink) {
    final flood = ink != null;
    final streak = ref.watch(habitProvider).on(DateTime.now()).streak;
    final soft = ink?.withValues(alpha: 0.8) ?? C.muted;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Week ${_weekOfYear(DateTime.now())}', style: T.body(13, color: soft)),
                        if (streak > 0) ...[
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: (ink ?? C.accent).withValues(alpha: 0.7)),
                            ),
                            child: Text(
                              '$streak day streak',
                              style: T.body(12, color: ink ?? C.accent, w: FontWeight.w700, h: 1.1),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Battles', style: T.display(33, color: ink ?? C.ink)),
                  ],
                ),
              ),
              CoffeeCupButton(color: ink),
              Btn(
                'New battle',
                small: true,
                color: flood ? ink : null,
                onColor: flood ? (ink == kDarkInk ? kLightInk : kDarkInk) : null,
                onTap: () => showCreateBattle(context),
              ),
            ],
          ),
        ),
        Tabs(
          labels: const ['Swipe', 'All', 'My votes', 'Leaders'],
          index: _tab,
          ink: ink,
          onChanged: (i) => setState(() => _tab = i),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = _tab == 0
        ? SwipeDeck(key: const ValueKey('swipe'), header: _header, onSeeAll: () => setState(() => _tab = 1))
        : SafeArea(
            key: const ValueKey('rest'),
            bottom: false,
            child: ContentWidth(
              maxWidth: kPageMax,
              child: Column(
                children: [
                  _header(null),
                  Expanded(
                    child: switch (_tab) {
                      1 => const _Live(key: ValueKey('live')),
                      2 => _MyVotes(key: const ValueKey('mine'), onBrowse: () => setState(() => _tab = 0)),
                      _ => const _Leaderboard(key: ValueKey('top')),
                    },
                  ),
                ],
              ),
            ),
          );
    return AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: body);
  }
}

// ------------------------------------------------------------------ live

class _Live extends ConsumerWidget {
  const _Live({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battles = ref.watch(battlesProvider);
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        if (!Config.live)
          Padding(
            padding: const EdgeInsets.all(S.pad),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  CoverArt(spec: album('blonde').art, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Last week\'s winner', style: T.body(13, color: C.paperMuted)),
                        const SizedBox(height: 5),
                        Text(
                          'Blonde beat IGOR, 58 to 42',
                          style: T.display(18, color: C.paperInk, w: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (Config.live && battles.isEmpty) const BattlesEmpty(),
        CardGrid(children: [for (final b in battles) BattleTile(id: b.id)]),
        const SizedBox(height: 20),
        const CoffeeFooter(),
      ],
    );
  }
}

// ------------------------------------------------------------------ my votes

class _MyVotes extends ConsumerWidget {
  const _MyVotes({super.key, required this.onBrowse});
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(battlesProvider).where((b) => b.voted).toList();
    if (mine.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Nothing yet.', style: T.display(28)),
              const SizedBox(height: 12),
              Text(
                'Pick a side in any live battle and it shows up here.',
                textAlign: TextAlign.center,
                style: T.body(15, color: C.muted),
              ),
              const SizedBox(height: 24),
              Btn('Vote on a battle', onTap: onBrowse),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        CardGrid(children: [for (final b in mine) BattleTile(id: b.id)]),
        const SizedBox(height: 20),
        const CoffeeFooter(),
      ],
    );
  }
}

// ------------------------------------------------------------------ leaderboard

class _Leaderboard extends ConsumerWidget {
  const _Leaderboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leaders = ref.watch(leadersProvider);
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        TwoColumns(
          left: const [
            SectionHead('City war', meta: 'This week'),
            CityWarCard(),
          ],
          right: [
            const SectionHead('Most active voters', meta: 'This week'),
            leaders.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(horizontal: S.pad, vertical: 20),
                child: Text('Loading.'),
              ),
              error: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad),
                child: Text('Could not load the leaderboard.', style: T.body(15, color: C.muted)),
              ),
              data: (voters) => _voters(voters),
            ),
          ],
        ),
        if (!Config.live) ...[
          const SectionHead('Most voted albums', meta: 'This week'),
          for (var i = 0; i < 5; i++) ...[
            _AlbumRank(rank: i + 1, id: kTrending[i], votes: 2400 - i * 310),
            if (i < 4) const Rule(indent: S.pad),
          ],
        ],
        const SizedBox(height: 20),
        const CoffeeFooter(),
      ],
    );
  }

  Widget _voters(List<Voter> voters) {
    if (voters.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        child: Text('No votes this week yet. Be the first.', style: T.body(15, color: C.muted)),
      );
    }
    // Podium needs three people; with fewer, a plain list reads better.
    final podium = voters.length >= 3;
    final rest = podium ? voters.skip(3).toList() : voters;
    return Column(
      children: [
        if (podium) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Podium order: 2nd, 1st, 3rd.
                for (final v in [voters[1], voters[0], voters[2]]) Expanded(child: _PodiumStep(v: v)),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        for (final v in rest)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 12),
            color: v.me ? C.ink.withValues(alpha: 0.07) : null,
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text('${v.rank}', style: T.display(20, color: C.muted)),
                ),
                Avatar(v.name, size: 36, tone: v.tone),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(v.me ? '${v.name} (you)' : v.name, style: T.body(16, w: FontWeight.w600)),
                ),
                Text(votesLabel(v.votes), style: T.body(13, color: C.muted)),
              ],
            ),
          ),
      ],
    );
  }
}

class _PodiumStep extends StatelessWidget {
  const _PodiumStep({required this.v});
  final Voter v;

  @override
  Widget build(BuildContext context) {
    final first = v.rank == 1;
    final h = first ? 84.0 : (v.rank == 2 ? 62.0 : 48.0);
    return Column(
      children: [
        Avatar(v.name, size: first ? 68 : 54, tone: v.tone),
        const SizedBox(height: 10),
        Text(
          v.me ? '${v.name} (you)' : v.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.body(14, w: FontWeight.w700),
        ),
        const SizedBox(height: 3),
        Text(votesLabel(v.votes), style: T.body(12, color: C.muted)),
        const SizedBox(height: 10),
        Container(
          height: h,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: first ? C.accent : C.surface2,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          ),
          child: Text('${v.rank}', style: T.display(first ? 44 : 32, color: first ? C.onAccent : C.ink)),
        ),
      ],
    );
  }
}

class _AlbumRank extends StatelessWidget {
  const _AlbumRank({required this.rank, required this.id, required this.votes});
  final int rank;
  final String id;
  final int votes;

  @override
  Widget build(BuildContext context) {
    final a = album(id);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('$rank', style: T.display(20, color: rank == 1 ? C.ink : C.muted)),
          ),
          CoverArt(spec: a.art, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(16, w: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(a.artist, style: T.body(13, color: C.muted)),
              ],
            ),
          ),
          Text(thousands(votes), style: T.mono(12, color: C.ink)),
        ],
      ),
    );
  }
}
