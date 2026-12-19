import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/preview_button.dart';
import 'battle_widgets.dart';
import 'city_widgets.dart';
import 'send_to_friend.dart';

class BattleDetail extends ConsumerWidget {
  const BattleDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(battleProvider(id));
    final myCity = ref.watch(myCityProvider);
    final locked = !b.canVote(myCity); // a city-only battle for another city

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 6, S.pad, 0),
              child: Row(
                children: [
                  Pressable(
                    dim: true,
                    onTap: () => Navigator.of(context).pop(),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(0, 10, 18, 10),
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        size: 20,
                        color: C.ink,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!b.ended) ...[const LiveDot(), const SizedBox(width: 4)],
                  Countdown(b.endsAt, color: C.muted, size: 12),
                  const SizedBox(width: 6),
                  BattleMoreButton(id: id, onRemoved: () => Navigator.of(context).maybePop()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 0),
              child: Caption(b.tag, size: 14),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 10, S.pad, 0),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: b.a.name,
                      style: T.display(38, color: C.ember),
                    ),
                    TextSpan(
                      text: '  vs  ',
                      style: T.display(26, color: C.muted, w: FontWeight.w600),
                    ),
                    TextSpan(
                      text: b.b.name,
                      style: T.display(38, color: C.cobalt),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: Row(
                children: [
                  Expanded(
                    child: _Sleeve(
                      side: b.a,
                      color: C.ember,
                      dim: b.voted && b.myVote != 0,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Sleeve(
                      side: b.b,
                      color: C.cobalt,
                      dim: b.voted && b.myVote != 1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              switchInCurve: Curves.easeOutCubic,
              child: b.voted || b.ended
                  ? _Results(key: const ValueKey('res'), b: b)
                  : locked
                  ? Padding(
                      key: const ValueKey('locked'),
                      padding: const EdgeInsets.symmetric(horizontal: S.pad),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: C.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: C.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${b.city} votes in this one.',
                              style: T.display(22, w: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'It is a ${b.city}-only battle. You can watch the result as it moves'
                              '${myCity == null || myCity == 'Other' ? '' : ' (you are in $myCity)'}.',
                              style: T.body(14, color: C.muted),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Padding(
                      key: const ValueKey('vote'),
                      padding: const EdgeInsets.symmetric(horizontal: S.pad),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Btn(
                            'Vote ${b.a.name}',
                            haptic: true,
                            color: C.ember,
                            onColor: Colors.white,
                            expand: true,
                            onTap: () => castVote(context, ref, id, 0),
                          ),
                          const SizedBox(height: 10),
                          Btn(
                            'Vote ${b.b.name}',
                            haptic: true,
                            color: C.cobalt,
                            onColor: Colors.white,
                            expand: true,
                            onTap: () => castVote(context, ref, id, 1),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'One vote per battle. The split shows up as soon as you pick.',
                            style: T.body(13, color: C.muted),
                          ),
                        ],
                      ),
                    ),
            ),
            CitySplitSection(battle: b),
            if (!Config.live) ...[
              const SectionHead('Friends in this one'),
              for (final v in _friendVotes(b)) _FriendVote(v: v),
            ] else
              const SizedBox(height: 28),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: Btn(
                'Send this battle to a friend',
                primary: false,
                expand: true,
                onTap: () => sendBattleToFriend(context, ref, b),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<({Person who, int side, String ago})> _friendVotes(Battle b) => [
    (who: ammad, side: 0, ago: '2m'),
    (who: mahnoor, side: b.id == 'b1' ? 0 : 1, ago: '9m'),
    (who: hira, side: 1, ago: '31m'),
    (who: zain, side: b.id == 'b1' ? 1 : 0, ago: '1h'),
  ];
}

class _Sleeve extends StatelessWidget {
  const _Sleeve({required this.side, required this.color, required this.dim});
  final Side side;
  final Color color;
  final bool dim;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 300),
    opacity: dim ? 0.4 : 1,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            CoverArt(spec: side.art, radius: 6),
            Positioned(left: 8, bottom: 8, child: SidePlayButton(side: side, size: 40)),
          ],
        ),
        const SizedBox(height: 10),
        Container(height: 3, width: 28, color: color),
        const SizedBox(height: 8),
        Text(
          side.sub,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.body(14, color: C.muted),
        ),
      ],
    ),
  );
}

class _Results extends StatelessWidget {
  const _Results({super.key, required this.b});
  final Battle b;

  @override
  Widget build(BuildContext context) {
    final a = pctA(b);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CountUp(
                a,
                suffix: '%',
                style: T.display(64, color: C.ember),
              ),
              const Spacer(),
              CountUp(
                100 - a,
                suffix: '%',
                style: T.display(64, color: C.cobalt),
              ),
            ],
          ),
          const SizedBox(height: 12),
          VoteBar(fracA: b.fracA, revealed: true, height: 10),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                votesLabel(b.votesA),
                style: T.body(13, color: C.ember, w: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                votesLabel(b.votesB),
                style: T.body(13, color: C.cobalt, w: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const LiveDot(),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'You picked ${b.myVote == 0 ? b.a.name : b.b.name}. Numbers keep moving until the clock runs out.',
                  style: T.body(13, color: C.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FriendVote extends StatelessWidget {
  const _FriendVote({required this.v});
  final ({Person who, int side, String ago}) v;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 10),
      child: Row(
        children: [
          Avatar(v.who.name, size: 36, tone: v.who.tone),
          const SizedBox(width: 12),
          Expanded(
            child: Text(v.who.name, style: T.body(16, w: FontWeight.w600)),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: sideColor(v.side),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text('${v.ago} ago', style: T.body(13, color: C.muted)),
        ],
      ),
    );
  }
}
