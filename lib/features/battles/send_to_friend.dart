import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/social.dart';
import '../../data/social_models.dart';
import '../../ui/bits.dart';
import '../friends/chat_screen.dart' show kBattleMessage;

/// Sends a battle into a friend's chat: pick the friend, and the battle card lands in the chat.
/// [message] is the line that goes with it; without one the chat shows just the card.
/// Where there are no chats (demo mode) or no friends yet, it falls back to copying the invite.
Future<void> sendBattleToFriend(BuildContext context, WidgetRef ref, Battle b, {String? message}) async {
  final link = Config.battleLink(b.id);
  final invite = '${message ?? '${b.a.name} or ${b.b.name}? Vote on VibeSync'}${link.isEmpty ? '.' : ': $link'}';
  final friends = Config.live ? ref.read(friendsProvider).friends : const <FriendLink>[];
  final messenger = ScaffoldMessenger.of(context);

  Future<void> copy() async {
    await Clipboard.setData(ClipboardData(text: invite));
    toastOn(messenger, 'Copied. Paste it in any chat.');
  }

  if (friends.isEmpty) {
    await copy();
    return;
  }

  final choice = await showModalBottomSheet<Object>(
    context: context,
    backgroundColor: C.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.75),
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
              padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 8),
              child: Text('Send to a friend', style: T.display(26)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final f in friends)
                    Pressable(
                      dim: true,
                      onTap: () => Navigator.of(sheet).pop(f.who),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 10),
                        child: Row(
                          children: [
                            Avatar(f.who.name, size: 44, photo: f.who.avatar, ring: f.who.supporter),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(f.who.name, style: T.body(16, w: FontWeight.w700)),
                                  Caption('@${f.who.username}', size: 13),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 16),
              child: Btn(
                'Copy the link instead',
                primary: false,
                expand: true,
                onTap: () => Navigator.of(sheet).pop('copy'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  if (choice == 'copy') {
    await copy();
  } else if (choice is Profile) {
    final problem = await ref.read(chatProvider.notifier).send(choice.id, message ?? kBattleMessage, battleId: b.id);
    toastOn(messenger, problem ?? 'Sent to ${choice.name}. It is in your chat.');
  }
}
