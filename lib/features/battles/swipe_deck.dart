import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/habit.dart';
import '../../data/local_store.dart';
import '../../data/donations.dart';
import '../../data/models.dart';
import '../../data/player.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';
import '../../ui/confetti.dart';
import '../../ui/cover_art.dart';
import '../../ui/cover_tint.dart';
import '../../ui/preview_button.dart';
import '../../ui/responsive.dart';
import '../donate/donate.dart';
import 'battle_widgets.dart';
import 'create_battle_sheet.dart';
import 'send_to_friend.dart';

/// The nudge that teaches the gesture runs once per app session.
bool _nudgedOnce = false;

/// One battle floods the whole screen with the colour of its covers. Drag the
/// poster toward the cover you want to win (left is the first side, right the
/// second) or tap a name. The screen shifts toward the colour you are pulling
/// to, the poster flies off, confetti lands with the result, and the next
/// battle arrives in its own colour.
class SwipeDeck extends ConsumerStatefulWidget {
  const SwipeDeck({super.key, required this.onSeeAll, required this.header});
  final VoidCallback onSeeAll;

  /// The screen's title row and tabs, drawn on the flood. A null ink means the plain dark look.
  final Widget Function(Color? ink) header;

  @override
  ConsumerState<SwipeDeck> createState() => _SwipeDeckState();
}

class _SwipeDeckState extends ConsumerState<SwipeDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this);
  Tween<double> _tween = Tween(begin: 0, end: 0);
  Curve _curve = Curves.easeOut;

  double _dx = 0;
  double _width = 340;
  bool _armed = false; // dragged past the point where release will vote
  bool _busy = false; // the poster is flying off
  String? _resultId; // the battle you just voted in, showing its result
  String? _coffeeFor; // the result that gets the coffee line, at most one a day

  double get _threshold => _width * 0.26;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() => setState(() => _dx = _tween.transform(_curve.transform(_anim.value))));
    if (!_nudgedOnce) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _nudge());
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Future<void> _animateTo(double target, {int ms = 240, Curve curve = Curves.easeOutCubic}) async {
    _anim.stop();
    _tween = Tween(begin: _dx, end: target);
    _curve = curve;
    _anim.duration = Duration(milliseconds: ms);
    await _anim.forward(from: 0);
  }

  /// A small wiggle so nobody has to be told the poster can be dragged.
  Future<void> _nudge() async {
    if (!mounted || _nudgedOnce) return;
    final myCity = ref.read(myCityProvider);
    final deck = ref.read(battlesProvider).where((b) => !b.voted && b.canVote(myCity));
    if (deck.isEmpty) return;
    _nudgedOnce = true;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted || _busy || _dx != 0) return;
    await _animateTo(-30, ms: 260);
    if (!mounted) return;
    await _animateTo(30, ms: 420, curve: Curves.easeInOut);
    if (!mounted) return;
    await _animateTo(0, ms: 320);
  }

  void _onStart(DragStartDetails d) {
    if (_busy) return;
    _anim.stop();
    _armed = false;
  }

  void _onUpdate(DragUpdateDetails d) {
    if (_busy) return;
    setState(() => _dx += d.delta.dx);
    final over = _dx.abs() > _threshold;
    if (over != _armed) {
      _armed = over;
      if (over) HapticFeedback.selectionClick();
    }
  }

  void _onEnd(DragEndDetails d, Battle b) {
    if (_busy) return;
    final v = d.velocity.pixelsPerSecond.dx;
    if (_dx.abs() > _threshold || v.abs() > 900) {
      _commit(b, (_dx != 0 ? _dx : v) < 0 ? 0 : 1);
    } else {
      _animateTo(0, ms: 380, curve: Curves.easeOutBack);
    }
  }

  Future<void> _commit(Battle b, int side) async {
    if (_busy) return;
    _busy = true;
    HapticFeedback.mediumImpact();
    ref.read(previewPlayerProvider.notifier).stop();
    await _animateTo((side == 0 ? -1.0 : 1.0) * _width * 1.3, ms: 280, curve: Curves.easeIn);
    if (!mounted) return;
    final ok = await ref.read(battlesProvider.notifier).vote(b.id, side);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _dx = 0;
        _busy = false;
      });
      toast(context, 'That vote did not count. Check your connection.');
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() {
      _resultId = b.id;
      _dx = 0;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(battlesProvider);
    final myCity = ref.watch(myCityProvider);
    final habit = ref.watch(habitProvider).on(DateTime.now());
    final myId = ref.watch(personProvider).id;
    final now = DateTime.now();
    // City-only battles for other cities are left out: you cannot vote in them.
    final deck = [
      for (final b in all)
        if (!b.voted && b.endsAt.isAfter(now) && b.canVote(myCity)) b,
    ];
    final result = _resultId == null ? null : all.where((b) => b.id == _resultId).firstOrNull;

    if (all.isEmpty && result == null) {
      return ColoredBox(
        color: C.bg,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              widget.header(null),
              const Expanded(child: SingleChildScrollView(child: BattlesEmpty())),
            ],
          ),
        ),
      );
    }

    final top = deck.firstOrNull;
    // Warm the colours of the battle after this one so it floods in without a pause.
    if (deck.length > 1) {
      tintOf(ref, deck[1].a.art);
      tintOf(ref, deck[1].b.art);
    }

    // The page stays plain; only while you pull a poster does it take on a little of that cover.
    final rest = C.bg;
    Color? tintA, tintB;
    if (result == null && top != null) {
      tintA = tintOf(ref, top.a.art);
      tintB = tintOf(ref, top.b.art);
    }

    return LayoutBuilder(
      builder: (context, c) {
        // Bigger poster on a laptop, phone size on a phone.
        _width = math.min(c.maxWidth - 2 * S.pad, c.maxWidth >= 900 ? 500 : 400);
        // A short laptop screen (1366x768, say) gets a smaller poster, so the names and the
        // buttons under it stay on screen instead of being cut off. About 480 px go to the
        // header, status line, title block and buttons; the poster takes the rest.
        if (c.hasBoundedHeight) _width = math.min(_width, math.max((c.maxHeight - 480) / 0.66, 280));
        final p = (_dx / (_threshold * 1.7)).clamp(-1.0, 1.0);

        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: rest),
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
          builder: (context, base, _) {
            var bg = base ?? rest;
            // The whole screen leans toward the colour of the cover you are pulling to.
            if (p != 0 && tintA != null && tintB != null) {
              bg = Color.lerp(bg, p < 0 ? tintA : tintB, p.abs() * 0.22)!;
            }
            final ink = inkOn(bg);

            // Ask about coffee only at a happy moment, once a day; latch it to this result so
            // marking it as asked does not make it vanish on the next rebuild.
            if (result != null && _coffeeFor != result.id) {
              final prefs = ref.read(prefsProvider);
              if (coffeeMomentDue(habit, prefs, now)) {
                _coffeeFor = result.id;
                markCoffeeAsked(prefs, now);
              }
            }

            final Widget stage;
            if (result != null) {
              stage = _ResultPanel(
                coffee: _coffeeFor == result.id,
                key: ValueKey('result-${result.id}'),
                battle: result,
                width: _width,
                ink: ink,
                hasNext: deck.isNotEmpty,
                habit: habit,
                crowd: crowdRecord(all),
                nudgeCreate: habit.total >= 3 && !all.any((b) => b.createdBy != null && b.createdBy == myId),
                onNext: () => setState(() => _resultId = null),
              );
            } else if (top == null) {
              stage = _CaughtUp(width: _width, ink: ink, onSeeAll: widget.onSeeAll);
            } else {
              stage = _stack(top, p, ink);
            }

            final status = result != null
                ? 'Your vote is in'
                : top == null
                ? 'All caught up'
                : habit.atRisk(now)
                ? 'Vote to keep your ${habit.streak} day streak'
                : deck.length == 1
                ? 'Last one'
                : '${deck.length} waiting for your vote';

            return ColoredBox(
              color: bg,
              child: Stack(
                children: [
                  SafeArea(
                    bottom: false,
                    // On a laptop the colour fills the screen; the battle itself stays a readable width.
                    child: ContentWidth(
                      maxWidth: 720,
                      child: Column(
                        children: [
                          widget.header(null),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(S.pad, 14, S.pad, 0),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.body(14, color: ink.withValues(alpha: 0.8), w: FontWeight.w600),
                                  ),
                                ),
                                Pressable(
                                  dim: true,
                                  onTap: widget.onSeeAll,
                                  child: Text(
                                    'See all ›',
                                    style: T.body(14, color: ink, w: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (top != null || result != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(S.pad, 10, S.pad, 0),
                              child: _Progress(done: habit.today, left: deck.length, ink: ink),
                            ),
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(
                                // The old stage leaves fast; the new one arrives just after, so the two never overlap.
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 340),
                                  reverseDuration: const Duration(milliseconds: 110),
                                  transitionBuilder: (child, a) {
                                    final t = CurvedAnimation(
                                      parent: a,
                                      curve: const Interval(0.3, 1, curve: Curves.easeOutCubic),
                                    );
                                    return FadeTransition(
                                      opacity: t,
                                      child: ScaleTransition(
                                        scale: Tween(begin: 0.94, end: 1.0).animate(t),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: stage,
                                ),
                              ),
                            ),
                          ),
                          if (result == null && top != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 16),
                              child: Column(
                                children: [
                                  Text(
                                    'Drag the poster toward your pick, or tap a name.',
                                    style: T.body(13, color: ink.withValues(alpha: 0.7)),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _SidePill(
                                          side: top.a,
                                          bg: C.ember,
                                          fg: Colors.white,
                                          left: true,
                                          onTap: () => _commit(top, 0),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _SidePill(
                                          side: top.b,
                                          bg: C.cobalt,
                                          fg: Colors.white,
                                          left: false,
                                          onTap: () => _commit(top, 1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            )
                          else
                            const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  if (result != null)
                    Positioned.fill(
                      child: Confetti(
                        key: ValueKey('confetti-${result.id}'),
                        colors: [C.ember, C.cobalt, C.accent, ink, const Color(0xFFFFC83D)],
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _stack(Battle top, double p, Color ink) {
    return SizedBox(
      key: const ValueKey('stack'),
      width: _width,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onStart,
        onHorizontalDragUpdate: _onUpdate,
        onHorizontalDragEnd: (d) => _onEnd(d, top),
        child: Transform.translate(
          offset: Offset(_dx, -_dx.abs() * 0.05),
          child: Transform.rotate(
            angle: _dx / _width * 0.42,
            alignment: Alignment.bottomCenter,
            child: _Poster(battle: top, p: p, ink: ink, width: _width),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ progress

/// One segment per battle in this sitting: the ones you have voted in are filled.
class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.left, required this.ink});
  final int done, left;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final total = math.min(done + left, 10);
    if (total < 2) return const SizedBox(height: 5);
    final filled = math.min(done, total);
    return Row(
      children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              height: 5,
              decoration: BoxDecoration(
                color: i < filled ? ink : ink.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------------ the poster

/// [p] is how far the poster is pulled: -1 toward the first side, +1 toward the second.
class _Poster extends StatelessWidget {
  const _Poster({required this.battle, required this.p, required this.ink, required this.width});
  final Battle battle;
  final double p;
  final Color ink;
  final double width;

  @override
  Widget build(BuildContext context) {
    final toA = p < 0 ? -p : 0.0;
    final toB = p > 0 ? p : 0.0;
    final pulled = p.abs();
    final size = width * 0.56;
    final picked = p < 0 ? battle.a : battle.b;

    final coverA = Positioned(
      left: 0,
      top: 28,
      child: _Sleeve(side: battle.a, size: size, angle: -0.035, scale: 1 + 0.12 * toA - 0.07 * toB, fade: toB),
    );
    final coverB = Positioned(
      right: 0,
      top: 0,
      child: _Sleeve(side: battle.b, size: size, angle: 0.03, scale: 1 + 0.12 * toB - 0.07 * toA, fade: toA),
    );
    final aOnTop = toA > toB;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                battle.tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.body(13, color: ink.withValues(alpha: 0.8), w: FontWeight.w600),
              ),
            ),
            if (battle.endsAt.difference(DateTime.now()) < const Duration(hours: 6)) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  'Ending soon',
                  style: T.body(11, color: C.onAccent, w: FontWeight.w700, h: 1.2),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Countdown(battle.endsAt, color: ink.withValues(alpha: 0.8), size: 12),
            BattleMoreButton(id: battle.id, color: ink.withValues(alpha: 0.85)),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: size + 36,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (aOnTop) coverB else coverA,
              if (aOnTop) coverA else coverB,
              Positioned(
                left: width / 2 - 23,
                top: size - 8,
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: C.bg, width: 3),
                  ),
                  child: Text('VS', style: T.display(14, color: C.onAccent)),
                ),
              ),
              if (pulled > 0.12)
                Positioned(
                  top: size * 0.4,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Opacity(
                      opacity: ((pulled - 0.12) * 1.6).clamp(0.0, 1.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          'Vote ${picked.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(15, color: C.onAccent, w: FontWeight.w800, h: 1.1),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: battle.a.name,
                style: T.display(30, color: ink),
              ),
              TextSpan(
                text: '\nvs ',
                style: T.display(30, color: ink.withValues(alpha: 0.55), w: FontWeight.w600),
              ),
              TextSpan(
                text: battle.b.name,
                style: T.display(30, color: ink),
              ),
            ],
          ),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        Text(
          '${battle.a.sub} vs ${battle.b.sub}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.body(13, color: ink.withValues(alpha: 0.8)),
        ),
        const SizedBox(height: 2),
        Text(
          battle.total == 0 ? 'Be the first to vote.' : '${votesLabel(battle.total)} so far.',
          style: T.body(13, color: ink.withValues(alpha: 0.8), w: FontWeight.w600),
        ),
      ],
    );
  }
}

/// A cover in a cream print sleeve, tilted like it was dropped on the table.
class _Sleeve extends StatelessWidget {
  const _Sleeve({required this.side, required this.size, required this.angle, this.scale = 1, this.fade = 0});
  final Side side;
  final double size, angle, scale, fade;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 1 - 0.55 * fade,
    child: Transform.rotate(
      angle: angle,
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
          child: Stack(
            children: [
              CoverArt(spec: side.art, radius: 8),
              Positioned(
                left: 8,
                bottom: 8,
                child: SidePlayButton(side: side, size: size > 150 ? 42 : 34),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SidePill extends StatelessWidget {
  const _SidePill({required this.side, required this.bg, required this.fg, required this.left, required this.onTap});
  final Side side;
  final Color bg, fg;
  final bool left;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      haptic: true,
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(
          children: [
            if (left)
              Text(
                '‹ ',
                style: T.body(20, color: fg, w: FontWeight.w800, h: 1),
              ),
            Expanded(
              child: Text(
                side.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: left ? TextAlign.left : TextAlign.right,
                style: T.body(15, color: fg, w: FontWeight.w700, h: 1.1),
              ),
            ),
            if (!left)
              Text(
                ' ›',
                style: T.body(20, color: fg, w: FontWeight.w800, h: 1),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ after the vote

class _ResultPanel extends ConsumerWidget {
  const _ResultPanel({
    super.key,
    required this.battle,
    required this.width,
    required this.ink,
    required this.hasNext,
    required this.habit,
    required this.crowd,
    required this.nudgeCreate,
    required this.onNext,
    this.coffee = false,
  });
  final Battle battle;
  final double width;
  final Color ink;
  final bool hasNext;
  final Habit habit;
  final ({int agree, int of})? crowd;

  /// True after a few votes when you have never started a battle yourself.
  final bool nudgeCreate;
  final VoidCallback onNext;

  /// Show the small coffee line (a happy moment, at most once a day).
  final bool coffee;

  String get _streakLine {
    if (habit.today > 1 && habit.streak > 1) {
      return '${habit.today} votes today. Day ${habit.streak} of your streak.';
    }
    if (habit.streak > 1) return 'Day ${habit.streak} of your streak.';
    if (habit.streak == 1 && habit.today == 1) {
      return 'Streak started. Vote again tomorrow to make it 2.';
    }
    return '${habit.today} ${habit.today == 1 ? 'vote' : 'votes'} today.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = battle;
    final mine = b.myVote ?? 0;
    final picked = mine == 0 ? b.a : b.b;
    final other = mine == 0 ? b.b : b.a;
    final agree = pctOf(b, mine);
    final line = b.total <= 1
        ? 'You are the first to vote.'
        : agree >= 50
        ? 'You are with the majority.'
        : 'You went against the crowd.';
    final soft = ink.withValues(alpha: 0.8);

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.4, end: 1),
                duration: const Duration(milliseconds: 800),
                curve: Curves.elasticOut,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: _Sleeve(side: picked, size: 116, angle: -0.09),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'You picked',
                      style: T.body(14, color: soft, w: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      picked.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: T.display(28, color: ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CountUp(
                pctA(b),
                suffix: '%',
                style: T.display(60, color: ink),
              ),
              const Spacer(),
              CountUp(
                100 - pctA(b),
                suffix: '%',
                style: T.display(60, color: ink),
              ),
            ],
          ),
          const SizedBox(height: 10),
          VoteBar(fracA: b.fracA, revealed: true, height: 12, colorA: C.ember, colorB: C.cobalt),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  b.a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(13, color: soft, w: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  b.b.name,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(13, color: soft, w: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(line, style: T.display(26, color: ink)),
          const SizedBox(height: 6),
          Text(
            votesLabel(b.total),
            style: T.body(13, color: soft, w: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(_streakLine, style: T.body(13, color: soft)),
          if (crowd != null) ...[
            const SizedBox(height: 2),
            Text(
              'Your picks matched the crowd in ${crowd!.agree} of ${crowd!.of} battles.',
              style: T.body(13, color: soft),
            ),
          ],
          if (coffee) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: BoxDecoration(color: ink.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Enjoying VibeSync? A ${rupees(Config.coffeePrice)} coffee keeps it free, with no ads.',
                      style: T.body(13, color: ink, h: 1.3),
                    ),
                  ),
                  Pressable(
                    dim: true,
                    haptic: true,
                    onTap: () => showDonateSheet(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Text(
                        'Buy one ›',
                        style: T.body(14, color: ink, w: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Btn(hasNext ? 'Next battle' : 'Done for now', expand: true, haptic: true, onTap: onNext),
          const SizedBox(height: 10),
          Btn(
            'Challenge a friend',
            primary: false,
            color: ink,
            expand: true,
            onTap: () => sendBattleToFriend(
              context,
              ref,
              b,
              message: 'I picked ${picked.name} over ${other.name}. Your turn on VibeSync',
            ),
          ),
          if (nudgeCreate)
            Center(
              child: Pressable(
                dim: true,
                onTap: () => showCreateBattle(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Text(
                    'Got a pairing in mind? Start your own battle.',
                    style: T.body(14, color: ink, w: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp({required this.width, required this.ink, required this.onSeeAll});
  final double width;
  final Color ink;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('caught-up'),
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('All caught up.', style: T.display(40, color: ink)),
          const SizedBox(height: 12),
          Text(
            'You have voted in every open battle. Start one of your own and send it to a friend.',
            style: T.body(16, color: ink.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 24),
          Btn('Start a battle', expand: true, onTap: () => showCreateBattle(context)),
          const SizedBox(height: 10),
          Btn('See all battles', primary: false, color: ink, expand: true, onTap: onSeeAll),
        ],
      ),
    );
  }
}
