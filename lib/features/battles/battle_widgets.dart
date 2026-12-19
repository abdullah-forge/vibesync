import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/safety.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/preview_button.dart';
import '../../ui/report_sheet.dart';
import 'battle_detail.dart';
import 'create_battle_sheet.dart';

void openBattle(BuildContext context, String id) =>
    Navigator.of(context).push(pushRoute(BattleDetail(id: id)));

Color sideColor(int side) => side == 0 ? C.ember : C.cobalt;

int pctA(Battle b) => (b.fracA * 100).round();

/// Votes and says so when the vote did not count. A second tap on a battle already
/// voted in is silent.
Future<void> castVote(BuildContext context, WidgetRef ref, String id, int side) async {
  final ok = await ref.read(battlesProvider.notifier).vote(id, side);
  if (ok || !context.mounted) return;
  final b = ref.read(battleProvider(id));
  if (b.voted) return;
  toast(context, b.ended ? 'Voting has closed on this one.' : 'That vote did not count. Check your connection.');
}
int pctOf(Battle b, int side) => side == 0 ? pctA(b) : 100 - pctA(b);

// ------------------------------------------------------------------ actions

/// "⋯" on a battle: report it, or remove it if it is yours and less than an hour old.
/// [onRemoved] runs after a removal (for example to close the battle's screen).
Future<void> showBattleActions(BuildContext context, WidgetRef ref, Battle b, {VoidCallback? onRemoved}) async {
  final mine = b.createdBy != null && b.createdBy == ref.read(personProvider).id;
  final fresh = b.createdAt != null && DateTime.now().difference(b.createdAt!) < const Duration(hours: 1);
  final messenger = ScaffoldMessenger.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${b.a.name} vs ${b.b.name}', maxLines: 2, overflow: TextOverflow.ellipsis, style: T.display(22)),
            const SizedBox(height: 12),
            if (mine && fresh)
              _ActionRow(
                label: 'Remove my battle',
                note: 'You can take it back in its first hour. Votes in it go too.',
                color: C.ember,
                onTap: () => Navigator.of(sheet).pop('remove'),
              ),
            if (mine && !fresh)
              _ActionRow(
                label: 'Your battle',
                note: 'It is over an hour old, so it stays until it ends.',
                onTap: () => Navigator.of(sheet).pop(),
              ),
            if (!mine)
              _ActionRow(
                label: 'Report this battle',
                note: 'Spam, hate, sexual content or something else. Three reports hide it at once.',
                color: C.ember,
                onTap: () => Navigator.of(sheet).pop('report'),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'report') {
    await showReportSheet(
      context,
      kind: ReportKind.battle,
      targetId: b.id,
      title: '${b.a.name} vs ${b.b.name}',
      evidence: '${b.a.name} (${b.a.sub}) vs ${b.b.name} (${b.b.sub})',
    );
  } else if (choice == 'remove') {
    final problem = await removeMyBattle(ref, b.id);
    toastOn(messenger, problem ?? 'Battle removed.');
    if (problem == null) onRemoved?.call();
  }
}

class _ActionRow extends StatelessWidget {
  _ActionRow({required this.label, required this.note, required this.onTap, Color? color}) : color = color ?? C.ink;
  final String label, note;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Pressable(
        dim: true,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: T.body(16, color: color, w: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(note, style: T.body(13, color: C.muted)),
            ],
          ),
        ),
      );
}

/// The small "⋯" that opens [showBattleActions].
class BattleMoreButton extends ConsumerWidget {
  BattleMoreButton({super.key, required this.id, Color? color, this.onRemoved}) : color = color ?? C.muted;
  final String id;
  final Color color;
  final VoidCallback? onRemoved;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
        button: true,
        label: 'More: report or remove',
        child: Pressable(
          dim: true,
          onTap: () => showBattleActions(context, ref, ref.read(battleProvider(id)), onRemoved: onRemoved),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Icon(Icons.more_horiz, size: 22, color: color),
          ),
        ),
      );
}

// ------------------------------------------------------------------ countdown

class Countdown extends StatefulWidget {
  Countdown(this.endsAt, {super.key, Color? color, this.size = 12}) : color = color ?? C.ink;
  final DateTime endsAt;
  final Color color;
  final double size;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var left = widget.endsAt.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    final text = left == Duration.zero
        ? 'Ended'
        : left.inHours >= 24
            ? '${left.inDays}d ${left.inHours % 24}h left'
            : '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    return Text(text, style: T.mono(widget.size, color: widget.color));
  }
}

// ------------------------------------------------------------------ big card

/// The featured battle: two sleeves, one vote, results appear after you pick.
/// The card takes the colour of its covers, like the swipe screen does.
class BattleCard extends ConsumerWidget {
  const BattleCard({super.key, required this.id, this.label = 'Voting open'});
  final String id;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(battleProvider(id));
    final myCity = ref.watch(myCityProvider);
    final locked = !b.canVote(myCity);
    // Results show once you voted, once voting is over, or when it is not your city's battle.
    final reveal = b.voted || b.ended || locked;
    final ink = C.ink;
    final soft = C.muted;

    return Pressable(
      dim: true,
      onTap: () => openBattle(context, id),
      child: Builder(
        builder: (context) {
          return Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                          b.ended
                              ? 'Final result'
                              : b.city == null
                                  ? label
                                  : '$label · ${b.city} only',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(14, color: ink, w: FontWeight.w700)),
                    ),
                    Countdown(b.endsAt, color: soft, size: 12),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(builder: (context, c) {
                  const gap = 12.0;
                  final w = (c.maxWidth - gap) / 2;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: w, child: _SideColumn(b: b, side: 0, id: id, ink: ink, reveal: reveal)),
                          const SizedBox(width: gap),
                          SizedBox(width: w, child: _SideColumn(b: b, side: 1, id: id, ink: ink, reveal: reveal)),
                        ],
                      ),
                      Positioned(
                        top: w / 2 - 21,
                        left: c.maxWidth / 2 - 21,
                        child: const _VsBadge(),
                      ),
                    ],
                  );
                }),
                const SizedBox(height: 16),
                VoteBar(fracA: b.fracA, revealed: reveal, height: 8, colorA: C.ember, colorB: C.cobalt),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      reveal ? votesLabel(b.total) : '${compact(b.total)} ${b.total == 1 ? 'vote' : 'votes'} so far',
                      style: T.body(13, color: soft, w: FontWeight.w600),
                    ),
                    const Spacer(),
                    if (!reveal) Text('Results show after you vote', style: T.body(13, color: soft)),
                    if (locked && !b.ended && !b.voted) Text('Only ${b.city} votes', style: T.body(13, color: soft)),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _VsBadge extends StatelessWidget {
  const _VsBadge();
  @override
  Widget build(BuildContext context) => Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: C.accent,
          shape: BoxShape.circle,
          border: Border.all(color: C.surface, width: 3),
        ),
        child: Text('VS', style: T.display(13, color: C.onAccent)),
      );
}

class _SideColumn extends ConsumerWidget {
  const _SideColumn({required this.b, required this.side, required this.id, required this.ink, required this.reveal});
  final Battle b;
  final int side;
  final String id;
  final Color ink;
  final bool reveal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = side == 0 ? b.a : b.b;
    final picked = b.myVote == side;
    final dim = b.voted && !picked;
    final soft = ink.withValues(alpha: 0.8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: dim ? 0.45 : 1,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutBack,
            scale: picked ? 1.04 : 1,
            child: Transform.rotate(
              angle: 0,
              child: SizedBox(
                child: Stack(
                  children: [
                    CoverArt(spec: s.art, radius: 10),
                    Positioned(left: 7, bottom: 7, child: SidePlayButton(side: s, size: 34)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(s.name,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: T.display(18, color: ink, w: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(s.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(13, color: soft)),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          switchInCurve: Curves.easeOutCubic,
          child: reveal
              ? Column(
                  key: ValueKey('r$side'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CountUp(pctOf(b, side), suffix: '%', style: T.display(40, color: ink)),
                    if (picked) ...[
                      const SizedBox(height: 4),
                      Text('Your pick', style: T.body(13, color: ink, w: FontWeight.w700)),
                    ],
                  ],
                )
              : Pressable(
                  key: ValueKey('v$side'),
                  haptic: true,
                  onTap: () => castVote(context, ref, id, side),
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text('Vote', style: T.body(15, color: C.onAccent, w: FontWeight.w600)),
                  ),
                ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ list tile

class BattleTile extends ConsumerWidget {
  const BattleTile({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(battleProvider(id));
    final reveal = b.voted || b.ended;

    Widget sleeve(Side s) => Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(10)),
          child: CoverArt(spec: s.art, size: 56, radius: 8),
        );

    return Pressable(
      dim: true,
      onTap: () => openBattle(context, id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 6),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 12, 14, 12),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 98,
                height: 78,
                child: Stack(
                  children: [
                    Positioned(left: 0, top: 10, child: sleeve(b.a)),
                    Positioned(right: 0, top: 0, child: sleeve(b.b)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(b.ended ? 'Final result' : b.tag,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(12, color: C.muted)),
                      ),
                      Countdown(b.endsAt, color: C.muted, size: 10),
                    ]),
                    const SizedBox(height: 6),
                    _line(b.a.name, C.ember, b, 0, reveal),
                    const SizedBox(height: 3),
                    _line(b.b.name, C.cobalt, b, 1, reveal),
                    const SizedBox(height: 10),
                    VoteBar(fracA: b.fracA, revealed: reveal, height: 6),
                    const SizedBox(height: 7),
                    Row(children: [
                      Text(votesLabel(b.total), style: T.body(12, color: C.muted)),
                      const Spacer(),
                      if (b.voted)
                        Text('Voted', style: T.body(12, color: C.accent, w: FontWeight.w700))
                      else if (!b.ended)
                        Text('Vote ›', style: T.body(12, w: FontWeight.w700)),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(String name, Color c, Battle b, int side, bool reveal) => Row(
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.display(15, w: FontWeight.w700)),
          ),
          if (reveal) Text('${pctOf(b, side)}%', style: T.mono(12, color: c)),
        ],
      );
}

// ------------------------------------------------------------------ empty states

/// Shown instead of battles while loading, after a failed load, or when none exist.
class BattlesEmpty extends ConsumerWidget {
  const BattlesEmpty({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(battlesStatusProvider);
    final String title, body;
    Widget? action;
    if (status == 'loading') {
      title = 'Loading battles.';
      body = 'One moment.';
    } else if (status == 'error') {
      title = 'Could not load battles.';
      body = 'Check your connection and try again.';
      action = Btn('Try again', onTap: () => ref.invalidate(battlesProvider));
    } else {
      title = 'No battle running.';
      body = 'Start one and send it to a friend.';
      action = Btn('Start a battle', onTap: () => showCreateBattle(context));
    }
    return Padding(
      padding: const EdgeInsets.all(S.pad),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: C.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: T.display(24)),
            const SizedBox(height: 8),
            Text(body, style: T.body(15, color: C.muted)),
            if (action != null) ...[const SizedBox(height: 18), action],
          ],
        ),
      ),
    );
  }
}
