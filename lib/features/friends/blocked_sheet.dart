import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/social.dart';
import '../../ui/bits.dart';

/// A row on the You tab that opens the list of people you blocked.
class BlockedRow extends StatelessWidget {
  const BlockedRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      dim: true,
      onTap: () => showBlockedSheet(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Blocked people', style: T.body(16, w: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('See who you blocked, and unblock.', style: T.body(13, color: C.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: C.muted),
          ],
        ),
      ),
    );
  }
}

Future<void> showBlockedSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (_) => const _BlockedSheet(),
    );

class _BlockedSheet extends ConsumerWidget {
  const _BlockedSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 6),
              child: Text('Blocked people', style: T.display(26)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 12),
              child: Text(
                'They cannot find you or message you. Unblocking lets you find each other again. '
                'It does not bring back the friendship.',
                style: T.body(14, color: C.muted),
              ),
            ),
            Flexible(
              child: blocked.when(
                loading: () => const SizedBox(height: 80),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.all(S.pad),
                  child: Text('Could not load the list.', style: T.body(15, color: C.muted)),
                ),
                data: (rows) => rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(S.pad, 4, S.pad, 28),
                        child: Text('Nobody is blocked.', style: T.body(16, color: C.muted)),
                      )
                    : ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: 16),
                        children: [
                          for (final p in rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
                              child: Row(
                                children: [
                                  Avatar(p.name, size: 42),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(p.name,
                                            maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16, w: FontWeight.w700)),
                                        Text('@${p.username}', style: T.body(13, color: C.muted)),
                                      ],
                                    ),
                                  ),
                                  Btn('Unblock', primary: false, small: true, haptic: true, onTap: () async {
                                    try {
                                      await unblock(ref, p.id);
                                    } catch (_) {
                                      if (context.mounted) toast(context, 'Could not unblock. Try again.', bottom: 24);
                                    }
                                  }),
                                ],
                              ),
                            ),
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
