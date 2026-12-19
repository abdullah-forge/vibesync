import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/progress.dart';
import '../../ui/bits.dart';

/// "Your profile, 3 of 6" with the next step one tap away. Hides itself when everything is done.
class ProfileProgressCard extends StatelessWidget {
  const ProfileProgressCard({super.key, required this.steps, required this.onStep});
  final List<ProfileStep> steps;

  /// Called with the id of the step that was tapped.
  final ValueChanged<String> onStep;

  @override
  Widget build(BuildContext context) {
    final done = steps.where((s) => s.done).length;
    final next = steps.where((s) => !s.done).firstOrNull;
    if (next == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 20, S.pad, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: C.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Your profile', style: T.display(18, w: FontWeight.w700)),
                const Spacer(),
                Text('$done of ${steps.length}', style: T.mono(12, color: C.muted)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      height: 5,
                      decoration: BoxDecoration(
                        color: steps[i].done ? C.accent : C.line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Pressable(
              dim: true,
              onTap: () => onStep(next.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text('Next: ${next.label}', style: T.body(15, w: FontWeight.w600))),
                    Text('›', style: T.body(20, color: C.muted, w: FontWeight.w700, h: 1)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Earned badges are filled; locked ones show how far along you are.
class BadgeShelf extends StatelessWidget {
  const BadgeShelf({super.key, required this.badges});
  final List<BadgeInfo> badges;

  @override
  Widget build(BuildContext context) {
    final earned = badges.where((b) => b.earned).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Badges', style: T.display(20, w: FontWeight.w700)),
              const Spacer(),
              Text('$earned of ${badges.length}', style: T.mono(12, color: C.muted)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final b in badges) _BadgeChip(b)],
          ),
        ],
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip(this.b);
  final BadgeInfo b;

  @override
  Widget build(BuildContext context) {
    final e = b.earned;
    return Tooltip(
      message: b.how,
      triggerMode: TooltipTriggerMode.tap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: e ? C.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: e ? null : Border.all(color: C.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(b.name, style: T.body(13, color: e ? C.onAccent : C.muted, w: FontWeight.w700, h: 1.1)),
            if (!e) ...[
              const SizedBox(width: 8),
              Text('${b.have.clamp(0, b.need)}/${b.need}', style: T.mono(11, color: C.faint)),
            ],
          ],
        ),
      ),
    );
  }
}
