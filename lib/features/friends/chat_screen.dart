import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../../data/safety.dart';
import '../../data/social.dart';
import '../../data/social_models.dart';
import '../../ui/bits.dart';
import '../../ui/report_sheet.dart';
import '../../ui/cover_art.dart';
import '../battles/battle_widgets.dart';

/// What a message with only a battle in it says. The chat shows the battle card instead.
const kBattleMessage = 'Battle';

/// One chat. The messages come from this phone's own copy, so it opens at once and works offline.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.friend});
  final Profile friend;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _ctrl = TextEditingController();
  Timer? _poll;
  RealtimeChannel? _live;
  bool _sending = false;

  Profile get friend => widget.friend;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(chatProvider.notifier).markRead(friend.id));
    _live = ref.read(chatProvider.notifier).openLive();
    // Backup for when the live connection drops or all 200 free ones are in use.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (appInFront) ref.read(chatProvider.notifier).sync();
    });
  }

  @override
  void dispose() {
    final live = _live;
    if (live != null) {
      // realtime_client 2.13.2 keeps retrying a failed socket after its last channel goes
      // (each retry cancels its own "no channels" disconnect), so close it here.
      sb.removeChannel(live).then((_) {
        if (sb.getChannels().isEmpty) sb.realtime.disconnect();
      });
    }
    _poll?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send({String? battleId, String? fallbackText}) async {
    if (_sending) return;
    var text = _ctrl.text.trim();
    if (text.isEmpty) text = fallbackText ?? '';
    if (text.isEmpty) return;
    final typed = _ctrl.text;
    _ctrl.clear();
    setState(() => _sending = true);
    final problem = await ref.read(chatProvider.notifier).send(friend.id, text, battleId: battleId);
    if (!mounted) return;
    setState(() => _sending = false);
    if (problem != null) {
      _ctrl.text = typed; // give the words back
      toast(context, problem);
    }
  }

  Future<void> _attachBattle() async {
    final picked = await showModalBottomSheet<Battle>(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (sheet) => Consumer(
        builder: (_, ref, _) {
          final open = [
            for (final b in ref.watch(battlesProvider))
              if (b.endsAt.isAfter(DateTime.now())) b,
          ];
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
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
                    child: Text('Send a battle', style: T.display(26)),
                  ),
                  if (open.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 24),
                      child: Text('No open battles right now.', style: T.body(15, color: C.muted)),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: 16),
                        children: [
                          for (final b in open)
                            Pressable(
                              dim: true,
                              onTap: () => Navigator.of(sheet).pop(b),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 10),
                                child: Row(
                                  children: [
                                    CoverArt(spec: b.a.art, size: 44),
                                    const SizedBox(width: 6),
                                    CoverArt(spec: b.b.art, size: 44),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${b.a.name} or ${b.b.name}?',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: T.body(15, w: FontWeight.w700),
                                          ),
                                          Caption(b.tag, size: 12),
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
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked != null) {
      await _send(battleId: picked.id, fallbackText: kBattleMessage);
    }
  }

  Future<void> _menu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 14, S.pad, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              Text(friend.name, style: T.display(24)),
              const SizedBox(height: 14),
              _MenuRow(
                label: 'Unfriend',
                note: 'Chat history stays on your phone.',
                onTap: () => Navigator.of(sheet).pop('unfriend'),
              ),
              _MenuRow(
                label: 'Report',
                note: 'Tell the developer. They are never told who reported them.',
                onTap: () => Navigator.of(sheet).pop('report'),
              ),
              _MenuRow(
                label: 'Block',
                note: 'Removes the friendship and this chat. They cannot find or message you.',
                color: C.ember,
                onTap: () => Navigator.of(sheet).pop('block'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'report') {
      // Their last few messages go along, because delivered messages leave the server.
      final theirs = [
        for (final m in ref.read(chatProvider).of(friend.id))
          if (m.from == friend.id) m.body,
      ];
      await showReportSheet(
        context,
        kind: ReportKind.user,
        targetId: friend.id,
        title: '${friend.name} (@${friend.username})',
        evidence: theirs.isEmpty ? null : theirs.reversed.take(5).toList().reversed.join('\n'),
      );
      return;
    }
    if (choice == 'block' && !await _confirmBlock()) return;
    final friends = ref.read(friendsProvider.notifier);
    try {
      if (choice == 'block') {
        await friends.block(friend.id);
      } else {
        final link = ref.read(friendsProvider).with_(friend.id);
        if (link != null) await friends.remove(link);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) toast(context, 'That did not work. Try again.');
    }
  }

  Future<bool> _confirmBlock() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Block ${friend.name}?', style: T.display(26)),
              const SizedBox(height: 10),
              Text(
                'You stop being friends, this chat is erased from your phone, and they cannot find or message you. '
                'You can unblock them later under You, Blocked people. That does not bring the friendship back.',
                style: T.body(15, color: C.muted),
              ),
              const SizedBox(height: 22),
              Btn(
                'Block',
                color: C.ember,
                onColor: Colors.white,
                expand: true,
                onTap: () => Navigator.of(sheet).pop(true),
              ),
              const SizedBox(height: 10),
              Btn('Cancel', primary: false, expand: true, onTap: () => Navigator.of(sheet).pop(false)),
            ],
          ),
        ),
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(personProvider).id;
    final messages = ref.watch(chatProvider.select((c) => c.of(friend.id)));
    final isFriend = ref.watch(friendsProvider.select((s) => s.with_(friend.id)?.state == LinkState.friend));
    final match = ref.watch(tasteMatchProvider(friend.id)).value?.percent;

    // New message while this chat is open counts as read.
    ref.listen(chatProvider.select((c) => c.of(friend.id).length), (_, _) {
      ref.read(chatProvider.notifier).markRead(friend.id);
    });

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 6, S.pad, 6),
              child: Row(
                children: [
                  Pressable(
                    dim: true,
                    onTap: () => Navigator.of(context).pop(),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(0, 10, 14, 10),
                      child: Icon(Icons.arrow_back_ios_new, size: 20, color: C.ink),
                    ),
                  ),
                  Avatar(friend.name, size: 38, photo: friend.avatar, ring: friend.supporter),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          friend.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(17, w: FontWeight.w700, h: 1.15),
                        ),
                        Text(
                          '@${friend.username}  ·  ${friend.city}${match == null ? '' : '  ·  $match% match'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(12, color: C.muted, h: 1.2),
                        ),
                      ],
                    ),
                  ),
                  Pressable(
                    dim: true,
                    onTap: _menu,
                    child: Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(Icons.more_horiz, size: 24, color: C.ink),
                    ),
                  ),
                ],
              ),
            ),
            const Rule(indent: 0),
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Say hi.', style: T.display(30)),
                            const SizedBox(height: 10),
                            Text(
                              'Messages are saved on this phone. After delivery we do not keep them.',
                              textAlign: TextAlign.center,
                              style: T.body(14, color: C.muted),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(S.pad, 12, S.pad, 12),
                      itemCount: messages.length,
                      itemBuilder: (_, i) {
                        final m = messages[messages.length - 1 - i];
                        final older = i + 1 < messages.length ? messages[messages.length - 2 - i] : null;
                        final newDay = older == null || dayLabel(older.at) != dayLabel(m.at);
                        return Column(
                          children: [
                            if (newDay)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Text(dayLabel(m.at), style: T.body(12, color: C.faint)),
                              ),
                            _Bubble(
                              message: m,
                              mine: m.isMine(me),
                              onLongPress: m.isMine(me)
                                  ? null
                                  : () => showReportSheet(
                                      context,
                                      kind: ReportKind.message,
                                      targetId: m.id,
                                      title: '"${m.body}"',
                                      evidence: m.body,
                                    ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            if (isFriend)
              _Composer(controller: _ctrl, sending: _sending, onSend: _send, onAttach: _attachBattle)
            else
              Padding(
                padding: const EdgeInsets.all(S.pad),
                child: Text(
                  'You are not friends any more. The history stays on this phone.',
                  textAlign: TextAlign.center,
                  style: T.body(14, color: C.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  _MenuRow({required this.label, required this.note, required this.onTap, Color? color}) : color = color ?? C.ink;
  final String label, note;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    dim: true,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: T.body(17, color: color, w: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(note, style: T.body(13, color: C.muted)),
        ],
      ),
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, this.onLongPress});
  final ChatMessage message;
  final bool mine;

  /// Press and hold a message from them to report it.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final fg = mine ? C.bg : C.ink;
    final maxW = MediaQuery.sizeOf(context).width.clamp(0.0, 440.0) * 0.78;
    final bubble = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
          decoration: BoxDecoration(
            color: mine ? C.ink : C.surface2,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 5),
              bottomRight: Radius.circular(mine ? 5 : 18),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (message.battleId != null) ...[
                _BattleChip(id: message.battleId!, onInk: mine),
                const SizedBox(height: 8),
              ],
              if (!(message.battleId != null && message.body == kBattleMessage)) ...[
                Text(message.body, style: T.body(16, color: fg, h: 1.3)),
                const SizedBox(height: 3),
              ],
              Text(clockLabel(message.at), style: T.body(11, color: fg.withValues(alpha: 0.55), h: 1)),
            ],
          ),
        ),
      ),
    );
    if (onLongPress == null) return bubble;
    return GestureDetector(onLongPress: onLongPress, child: bubble);
  }
}

/// A battle someone sent. Tap to open it and vote.
class _BattleChip extends ConsumerWidget {
  const _BattleChip({required this.id, required this.onInk});
  final String id;
  final bool onInk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battle = ref.watch(battlesProvider.select((l) => l.where((b) => b.id == id).firstOrNull));
    final fg = onInk ? C.bg : C.ink;
    if (battle == null) {
      return Text('A battle that is no longer open', style: T.body(13, color: fg.withValues(alpha: 0.6)));
    }
    return Pressable(
      dim: true,
      onTap: () => openBattle(context, id),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: C.bg.withValues(alpha: onInk ? 0.08 : 0.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoverArt(spec: battle.a.art, size: 46, radius: 5),
            const SizedBox(width: 4),
            CoverArt(spec: battle.b.art, size: 46, radius: 5),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${battle.a.name} or ${battle.b.name}?',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(13, color: fg, w: FontWeight.w700, h: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Text('Tap to vote', style: T.body(12, color: fg.withValues(alpha: 0.6), h: 1.2)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({required this.controller, required this.sending, required this.onSend, required this.onAttach});
  final TextEditingController controller;
  final bool sending;
  final Future<void> Function({String? battleId, String? fallbackText}) onSend;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      minLines: 1,
      maxLines: 4,
      maxLength: 1000,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      cursorColor: C.accent,
      style: T.body(16),
      decoration: InputDecoration(
        hintText: 'Message',
        hintStyle: T.body(16, color: C.faint),
        counterText: '',
        filled: true,
        fillColor: C.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: C.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: C.ink),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(S.pad - 6, 8, S.pad, 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: C.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Pressable(
            dim: true,
            onTap: onAttach,
            child: Padding(
              padding: EdgeInsets.fromLTRB(6, 8, 10, 8),
              child: Icon(Icons.add_circle_outline, size: 28, color: C.ink),
            ),
          ),
          Expanded(
            // On the web, Enter sends and Shift+Enter makes a new line.
            child: kIsWeb
                ? Focus(
                    onKeyEvent: (_, e) {
                      if (e is KeyDownEvent &&
                          e.logicalKey == LogicalKeyboardKey.enter &&
                          !HardwareKeyboard.instance.isShiftPressed) {
                        onSend();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: field,
                  )
                : field,
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, v, _) {
              final ready = v.text.trim().isNotEmpty && !sending;
              return Pressable(
                haptic: true,
                onTap: ready ? () => onSend() : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: ready ? C.accent : C.surface2, shape: BoxShape.circle),
                  child: Icon(Icons.arrow_upward, size: 22, color: ready ? C.onAccent : C.faint),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
