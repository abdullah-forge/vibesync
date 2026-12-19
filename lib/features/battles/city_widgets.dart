import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/cities.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../ui/bits.dart';
import '../../ui/city_picker.dart';

/// Weekly votes per city, with a line on where your city stands.
class CityWarCard extends ConsumerWidget {
  const CityWarCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final war = ref.watch(cityWarProvider);
    final mine = ref.watch(myCityProvider);

    return war.when(
      loading: () => const SizedBox(height: 140),
      error: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        child: Text('Could not load the City War.', style: T.body(15, color: C.muted)),
      ),
      data: (all) {
        // "Other" is not a city, so it never competes.
        final rows = [for (final r in all) if (r.city != 'Other') r];
        if (rows.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: Text(
              'No city has reached 3 votes this week. Vote, and bring friends from your city.',
              style: T.body(15, color: C.muted),
            ),
          );
        }
        final shown = rows.take(5).toList();
        final top = shown.first.votes;
        final myIndex = rows.indexWhere((r) => r.city == mine);

        final String footer;
        if (mine == null || mine == 'Other') {
          footer = 'Pick your city in your profile to put your votes in the race.';
        } else if (myIndex == -1) {
          footer = '$mine has not reached 3 votes yet. Vote, and bring friends from $mine.';
        } else if (myIndex == 0) {
          footer = '$mine is in the lead. Keep voting to hold it.';
        } else {
          final above = rows[myIndex - 1];
          footer = '$mine is #${myIndex + 1}. ${above.votes - rows[myIndex].votes + 1} more votes to pass ${above.city}.';
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < shown.length; i++)
                _CityRow(rank: i + 1, row: shown[i], top: top, mine: shown[i].city == mine),
              const SizedBox(height: 14),
              Text(footer, style: T.body(14, color: C.muted)),
            ],
          ),
        );
      },
    );
  }
}

class _CityRow extends StatelessWidget {
  const _CityRow({required this.rank, required this.row, required this.top, required this.mine});
  final int rank;
  final CityWar row;
  final int top;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Text('$rank', style: T.display(20, color: rank == 1 ? C.ink : C.muted)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(color: cityColor(row.city), shape: BoxShape.circle),
                    ),
                    Text(row.city, style: T.body(16, w: mine ? FontWeight.w800 : FontWeight.w600)),
                    if (mine) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(999)),
                        child: Text('You', style: T.body(11, color: C.onAccent, w: FontWeight.w800, h: 1.1)),
                      ),
                    ],
                    const Spacer(),
                    Text('${thousands(row.votes)} votes', style: T.body(13, color: C.muted)),
                  ],
                ),
                const SizedBox(height: 7),
                // Bars grow in when the card appears, each in its city's colour.
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: top == 0 ? 0 : row.votes / top),
                  duration: Duration(milliseconds: 500 + rank * 90),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: v,
                      minHeight: 9,
                      backgroundColor: C.line,
                      valueColor: AlwaysStoppedAnimation(cityColor(row.city).withValues(alpha: mine ? 1 : 0.75)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How each city voted in one battle. The database hides a city until it has 3 votes there.
class CitySplitSection extends ConsumerWidget {
  const CitySplitSection({super.key, required this.battle});
  final Battle battle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myCity = ref.watch(myCityProvider);
    final mayLook = battle.voted || !battle.canVote(myCity);
    final split = mayLook ? ref.watch(battleCitySplitProvider(battle.id)) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHead('By city'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad),
          child: !mayLook
              ? Text('Vote to see how each city voted.', style: T.body(15, color: C.muted))
              : split!.when(
                  loading: () => const SizedBox(height: 60),
                  error: (_, _) => Text('Could not load the city split.', style: T.body(15, color: C.muted)),
                  data: (rows) => rows.isEmpty
                      ? Text('Cities show up once 3 people from a city have voted.',
                          style: T.body(15, color: C.muted))
                      : Column(
                          children: [
                            for (final r in rows) _SplitRow(battle: battle, row: r, mine: r.city == myCity),
                          ],
                        ),
                ),
        ),
      ],
    );
  }
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({required this.battle, required this.row, required this.mine});
  final Battle battle;
  final CitySplit row;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final total = row.votesA + row.votesB;
    final a = total == 0 ? 50 : (row.votesA / total * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        children: [
          Row(
            children: [
              Text(row.city, style: T.body(16, w: mine ? FontWeight.w800 : FontWeight.w600)),
              const SizedBox(width: 8),
              Text(votesLabel(total), style: T.body(13, color: C.muted)),
              const Spacer(),
              Text('$a%', style: T.body(14, color: C.ember, w: FontWeight.w700)),
              Text('  ·  ', style: T.body(14, color: C.faint)),
              Text('${100 - a}%', style: T.body(14, color: C.cobalt, w: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          VoteBar(fracA: total == 0 ? 0.5 : row.votesA / total, revealed: true, height: 6),
        ],
      ),
    );
  }
}

/// "Lahore · Change" under your name. Opens the city list.
class CityLine extends ConsumerWidget {
  const CityLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final city = ref.watch(myCityProvider);
    return Pressable(
      dim: true,
      onTap: () async {
        final picked = await pickCity(context, current: city);
        if (picked == null || picked == city) return;
        final problem = await ref.read(myCityProvider.notifier).change(picked);
        if (problem != null && context.mounted) toast(context, problem);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(city ?? 'Pick your city', style: T.body(14, w: FontWeight.w700)),
            Text('  ·  Change', style: T.body(14, color: C.muted)),
          ],
        ),
      ),
    );
  }
}
