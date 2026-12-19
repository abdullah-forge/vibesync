import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/habit.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../data/my_profile.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';
import '../../ui/responsive.dart';
import '../../ui/cover_art.dart';
import '../../ui/hour_chart.dart';
import '../../ui/install_hint.dart';
import '../../ui/share.dart';
import '../donate/donate.dart';
import '../battles/battle_widgets.dart';
import '../battles/city_widgets.dart';
import '../friends/compat_screen.dart';
import '../library/library_ui.dart' show JumpBackIn;
import '../library/pick_artists.dart' show StartWithArtists;
import '../you/share_card_screen.dart';

String greeting(int hour) => hour < 5
    ? 'Still up?'
    : hour < 12
    ? 'Good morning'
    : hour < 18
    ? 'Good afternoon'
    : 'Good evening';

/// Hour of day (0-23) with the most plays.
int peakHour() => myHours.indexOf(myHours.reduce((a, b) => a > b ? a : b));

String hourLabel(int h) => h == 0
    ? '12 am'
    : h < 12
    ? '$h am'
    : h == 12
    ? '12 pm'
    : '${h - 12} pm';

/// Share of plays between 22:00 and 03:59, from the hourly histogram.
int nightShare() {
  final total = myHours.fold<int>(0, (a, b) => a + b);
  var night = 0;
  for (final h in [22, 23, 0, 1, 2, 3]) {
    night += myHours[h];
  }
  return (night / total * 100).round();
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onGo});
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (Config.live) return _LiveHome(onGo: onGo);
    final top = matches.first;

    return SafeArea(
      bottom: false,
      child: SplitPage(
        top: [
          _Header(onGo: onGo),
          const StartWithArtists(),
          const InstallHint(),
        ],
        sections: [
          SplitSection([
            // ---- friends
            SectionHead('Friends are playing', action: 'See all', onAction: () => onGo(3)),
            SizedBox(
              height: 246,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: S.pad),
                itemCount: friendsListening.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, i) => _ListeningTile(l: friendsListening[i]),
              ),
            ),
          ]),
          const SplitSection([JumpBackIn()]),
          SplitSection([
            SectionHead('Battle of the day', action: 'See all', onAction: () => onGo(2)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: S.pad),
              child: BattleCard(id: 'b1'),
            ),
          ]),
          SplitSection([
            const SectionHead('Waiting for your vote'),
            _VoteCarousel(battles: ref.watch(battlesProvider).where((b) => b.id != 'b1').take(8).toList()),
          ], right: true),
          SplitSection([
            // ---- city war
            const SectionHead('City war', meta: 'This week'),
            const CityWarCard(),
          ], right: true),
          SplitSection([
            const SizedBox(height: 26),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: _SoundprintPoster(onShare: () => Navigator.of(context).push(modalRoute(const ShareCardScreen()))),
            ),
          ]),
          SplitSection([
            // ---- match
            const SectionHead('Best match this week'),
            const Rule(),
            Pressable(
              dim: true,
              onTap: () => Navigator.of(context).push(pushRoute(CompatScreen(match: top))),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('You and ${top.who.name}', style: T.display(24, w: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Text(
                            '${top.artists} artists, ${top.genres} genres and ${top.albums} albums in common.',
                            style: T.body(14, color: C.muted),
                          ),
                          const SizedBox(height: 12),
                          Text('See the breakdown ›', style: T.body(14, w: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Ring(
                      value: top.score / 100,
                      size: 84,
                      stroke: 6,
                      child: Text('${top.score}', style: T.display(28)),
                    ),
                  ],
                ),
              ),
            ),
            const Rule(),
          ]),
          SplitSection([
            // ---- week
            const SectionHead('Your week', meta: 'Since Monday'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: S.pad),
              child: _WeekStrip(),
            ),
          ], right: true),
          SplitSection([const CoffeeFooter()], right: true),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ soundprint poster

class _SoundprintPoster extends StatelessWidget {
  const _SoundprintPoster({required this.onShare});
  final VoidCallback onShare;

  static const _a = Color(0xFF233E8B);
  static const _b = Color(0xFF6A2C91);
  static const _soft = Color(0xCCFFFFFF);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_a, _b]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'YOUR SOUNDPRINT',
            style: T.body(12, color: _soft, w: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text('The Night Listener', style: T.display(28, color: Colors.white)),
          const SizedBox(height: 8),
          Text(
            '${nightShare()}% of your plays land between 10 pm and 4 am. Your peak hour is ${hourLabel(peakHour())}.',
            style: T.body(14, color: _soft),
          ),
          const SizedBox(height: 20),
          HourChart(hours: myHours, ink: Colors.white.withValues(alpha: 0.55), hot: Colors.white, labelColor: _soft),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                CoverArt(spec: artist(myTopArtists[i]).art, size: 32, circle: true),
              ],
              const Spacer(),
              Btn('Share', small: true, color: Colors.white, onColor: _a, onTap: onShare),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ listening tile

class _ListeningTile extends StatelessWidget {
  const _ListeningTile({required this.l});
  final Listening l;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 148,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              CoverArt(spec: l.album.art, radius: 10),
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: C.bg.withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: l.live
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const EqBars(height: 10),
                            const SizedBox(width: 6),
                            Text(
                              'Live',
                              style: T.body(12, color: C.accent, w: FontWeight.w700, h: 1.1),
                            ),
                          ],
                        )
                      : Text('${l.ago} ago', style: T.body(12, color: C.muted, h: 1.1)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            l.track,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.body(14, w: FontWeight.w500),
          ),
          const SizedBox(height: 3),
          Text(
            l.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.body(13, color: C.muted),
          ),
          const Spacer(),
          Row(
            children: [
              Avatar(l.who.name, size: 22, tone: l.who.tone),
              const SizedBox(width: 8),
              Text(l.who.name, style: T.body(13, w: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ week

class _WeekStrip extends StatelessWidget {
  const _WeekStrip();

  @override
  Widget build(BuildContext context) {
    Widget cell(String value, String label, {bool first = false, bool last = false}) => Expanded(
      child: Container(
        padding: EdgeInsets.only(left: first ? 0 : 16),
        decoration: BoxDecoration(
          border: last ? null : Border(right: BorderSide(color: C.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: T.display(34)),
            const SizedBox(height: 6),
            Caption(label),
          ],
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        children: [
          cell('96', 'Votes cast', first: true),
          cell('14', 'New albums'),
          cell('6', 'Day streak', last: true),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ live home

/// Home for real accounts: only things that are real. Battles, your votes,
/// and an invite. No sample friends, no sample listening stats.
class _LiveHome extends ConsumerWidget {
  const _LiveHome({required this.onGo});
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final featured = ref.watch(featuredBattleProvider);
    final myCity = ref.watch(myCityProvider);
    // Only battles you can vote in. City-only battles for other cities live under All.
    final more = ref
        .watch(battlesProvider)
        .where((b) => b.id != featured?.id && b.endsAt.isAfter(now) && b.canVote(myCity))
        .take(8)
        .toList();

    return SafeArea(
      bottom: false,
      child: SplitPage(
        top: [
          _Header(onGo: onGo),
          _WaitingStrip(onGo: onGo),
          const StartWithArtists(),
          const InstallHint(),
        ],
        sections: [
          SplitSection([
            SectionHead('Battle of the day', action: 'See all', onAction: () => onGo(2)),
            if (featured != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad),
                child: BattleCard(id: featured.id),
              )
            else
              const BattlesEmpty(),
            if (more.isNotEmpty) ...[const SectionHead('Waiting for your vote'), _VoteCarousel(battles: more)],
          ]),
          const SplitSection([JumpBackIn()]),
          SplitSection([
            const SectionHead('City war', meta: 'This week'),
            const CityWarCard(),
            const SectionHead('Bring your friends'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(8)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('A battle is better\nwith people in it.', style: T.display(26, color: C.onAccent)),
                    const SizedBox(height: 8),
                    Text(
                      'Send the link. They sign up in a minute, vote on the same battles, and you see your taste match.',
                      style: T.body(14, color: C.onAccent.withValues(alpha: 0.75)),
                    ),
                    const SizedBox(height: 16),
                    Btn(
                      'Copy invite link',
                      haptic: true,
                      color: C.onAccent,
                      onColor: C.accent,
                      onTap: () => copyInvite(context),
                    ),
                  ],
                ),
              ),
            ),
            const CoffeeFooter(),
          ], right: true),
        ],
      ),
    );
  }
}

/// "3 battles waiting": the next step, one tap away. Says what is true: how many are open and
/// what your streak is doing. Hidden when nothing is waiting.
class _WaitingStrip extends ConsumerWidget {
  const _WaitingStrip({required this.onGo});
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myCity = ref.watch(myCityProvider);
    final now = DateTime.now();
    final left = ref.watch(battlesProvider).where((b) => !b.voted && b.endsAt.isAfter(now) && b.canVote(myCity)).length;
    if (left == 0) return const SizedBox.shrink();
    final h = ref.watch(habitProvider);
    final v = h.on(now);
    final sub = v.total == 0
        ? 'Pick a side, then see who agrees.'
        : h.atRisk(now)
        ? 'Vote to keep your ${v.streak} day streak.'
        : v.today > 0
        ? 'You have voted ${v.today} today.'
        : 'Start today\'s streak.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 0),
      child: Pressable(
        dim: true,
        onTap: () => onGo(2),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: C.surface2,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: C.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      left == 1 ? '1 battle waiting' : '$left battles waiting',
                      style: T.display(17, w: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(sub, style: T.body(13, color: C.muted)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  'Vote',
                  style: T.body(14, color: C.onAccent, w: FontWeight.w800, h: 1.1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ header and carousel

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _monthNamesLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The date, a large title, and your picture on the right: the top of an Apple Music page.
class _Header extends ConsumerWidget {
  const _Header({required this.onGo});
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider);
    final mine = ref.watch(myProfileProvider);
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_weekdays[now.weekday - 1]} ${now.day} ${_monthNamesLong[now.month - 1]}'.toUpperCase(),
                  style: T.body(13, color: C.muted, w: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text('Listen Now', style: T.display(33)),
              ],
            ),
          ),
          const CoffeeCupButton(),
          Pressable(
            dim: true,
            onTap: () => onGo(4),
            child: Avatar(person.name, size: 36, tone: person.tone, photo: mine.avatar, ring: mine.supporter),
          ),
        ],
      ),
    );
  }
}

/// Open battles in a sideways row: both covers in one rounded square, the two names under it,
/// and a red dot while your vote is still missing. One tap opens the battle.
class _VoteCarousel extends StatelessWidget {
  const _VoteCarousel({required this.battles});
  final List<Battle> battles;

  @override
  Widget build(BuildContext context) {
    if (battles.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 218,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        itemCount: battles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => _VoteCard(b: battles[i]),
      ),
    );
  }
}

class _VoteCard extends StatelessWidget {
  const _VoteCard({required this.b});
  final Battle b;

  @override
  Widget build(BuildContext context) {
    const size = 150.0;
    Widget half(Side s) => Expanded(
      child: ClipRect(
        child: OverflowBox(
          maxWidth: size,
          child: CoverArt(spec: s.art, size: size, radius: 0),
        ),
      ),
    );
    return Pressable(
      dim: true,
      onTap: () => openBattle(context, b.id),
      child: SizedBox(
        width: size,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: size,
                height: size,
                child: Row(children: [half(b.a), half(b.b)]),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              '${b.a.name} vs ${b.b.name}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: T.body(14, w: FontWeight.w500, h: 1.25),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                if (!b.voted) ...[
                  const SizedBox(
                    width: 7,
                    height: 7,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: C.accent, shape: BoxShape.circle),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    b.tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(13, color: C.muted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
