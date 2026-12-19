import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/install_check.dart';
import '../core/theme.dart';
import '../data/habit.dart';
import '../data/local_store.dart';
import 'mini_player.dart' show IconTap;

const _closedKey = 'install.hint.closed';

/// iPhone browser only: how to keep VibeSync on the Home Screen, where it opens full screen
/// like an app. Shown after the first vote, when the app has earned the space, and gone for
/// good once closed.
class InstallHint extends ConsumerStatefulWidget {
  const InstallHint({super.key});

  @override
  ConsumerState<InstallHint> createState() => _InstallHintState();
}

class _InstallHintState extends ConsumerState<InstallHint> {
  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider);
    final voted = ref.watch(habitProvider.select((h) => h.total > 0));
    if (_closed || !voted || !canAddToHomeScreen || (prefs.getBool(_closedKey) ?? false)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 12, S.pad, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: C.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.ios_share, size: 22, color: C.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Keep VibeSync on your Home Screen', style: T.display(15, w: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    'Tap Share, then Add to Home Screen. It opens full screen, like an app.',
                    style: T.body(13, color: C.muted),
                  ),
                ],
              ),
            ),
            IconTap(
              icon: Icons.close,
              label: 'Close',
              size: 18,
              color: C.muted,
              onTap: () {
                prefs.setBool(_closedKey, true);
                setState(() => _closed = true);
              },
            ),
          ],
        ),
      ),
    );
  }
}
