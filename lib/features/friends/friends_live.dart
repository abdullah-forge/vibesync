import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/session.dart';
import '../../data/safety.dart';
import '../../data/social.dart';
import '../../data/social_models.dart';
import '../../ui/bits.dart';
import '../../ui/responsive.dart';
import '../donate/donate.dart';
import '../../ui/cover_art.dart';
import '../../data/mock.dart';
import '../../ui/report_sheet.dart';
import '../../ui/share.dart';
import 'chat_screen.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Friends for real accounts: requests, friends and their chats.
class LiveFriendsScreen extends ConsumerWidget {
  const LiveFriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fs = ref.watch(friendsProvider);
    final chat = ref.watch(chatProvider);
    final me = ref.watch(personProvider).id;

    // Newest conversation first; friends you have not spoken to follow by name.
    final friends = [...fs.friends]
      ..sort((a, b) {
        final la = chat.last(a.who.id)?.at;
        final lb = chat.last(b.who.id)?.at;
        if (la != null && lb != null) return lb.compareTo(la);
        if (la != null) return -1;
        if (lb != null) return 1;
        return a.who.name.toLowerCase().compareTo(b.who.name.toLowerCase());
      });

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 4),
            child: Row(
              children: [
                Expanded(child: Text('Friends', style: T.display(33))),
                const CoffeeCupButton(),
                Btn('Add', small: true, haptic: true, onTap: () => showAddFriend(context)),
              ],
            ),
          ),
          TwoColumns(
            rightFirstWhenStacked: true,
            leftFlex: 3,
            rightFlex: 2,
            left: [
              if (friends.isNotEmpty) ...[
                SectionHead('Chats', meta: '${friends.length}'),
                for (final f in friends) ...[
                  _ChatRow(friend: f.who, last: chat.last(f.who.id), unread: chat.unread(f.who.id, me), me: me),
                  const Rule(),
                ],
              ] else if (fs.incoming.isEmpty && fs.outgoing.isEmpty)
                _Empty(status: fs.status),
              Padding(
                padding: const EdgeInsets.fromLTRB(S.pad, 28, S.pad, 0),
                child: Text(
                  'Chats stay on this phone. We hold a message only until it reaches the other phone.',
                  style: T.body(12, color: C.faint),
                ),
              ),
            ],
            right: [
              if (fs.incoming.isNotEmpty) ...[
                SectionHead('Requests', meta: '${fs.incoming.length}'),
                for (final l in fs.incoming) _RequestRow(link: l),
              ],
              if (fs.outgoing.isNotEmpty) ...[
                const SectionHead('Waiting for a reply'),
                for (final l in fs.outgoing) _WaitingRow(link: l),
              ],
            ],
          ),
          const SizedBox(height: 28),
          const CoffeeFooter(),
        ],
      ),
    );
  }
}

class _Empty extends ConsumerWidget {
  const _Empty({required this.status});
  final String status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = status == 'loading';
    final failed = status == 'error';
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 40, S.pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!loading && !failed) ...[
            // Three real covers, fanned out: what you and your friends will be fighting over.
            SizedBox(
              height: 118,
              child: Stack(
                children: [
                  for (final (i, id) in const ['mustt-mustt', 'blonde', 'am'].indexed)
                    Positioned(
                      left: i * 62.0,
                      top: i == 1 ? 0 : 14,
                      child: Transform.rotate(
                        angle: (i - 1) * 0.12,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12)),
                          child: CoverArt(spec: album(id).art, size: 92, radius: 9),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
          ],
          Text(
            loading
                ? 'One moment.'
                : failed
                ? 'Could not load.'
                : 'Bring your people.',
            style: T.display(30),
          ),
          const SizedBox(height: 12),
          Text(
            failed
                ? 'Check your connection and try again.'
                : 'Friends see how much your taste matches, chat, and send each other battles. '
                      'Find them by username, or send the link.',
            style: T.body(16, color: C.muted),
          ),
          const SizedBox(height: 22),
          if (failed)
            Btn('Try again', onTap: () => ref.read(friendsProvider.notifier).reload())
          else if (!loading) ...[
            Btn('Find friends', expand: true, haptic: true, onTap: () => showAddFriend(context)),
            const SizedBox(height: 10),
            Btn('Copy invite link', primary: false, expand: true, onTap: () => copyInvite(context)),
          ],
        ],
      ),
    );
  }
}

class _ChatRow extends ConsumerWidget {
  const _ChatRow({required this.friend, required this.last, required this.unread, required this.me});
  final Profile friend;
  final ChatMessage? last;
  final int unread;
  final String me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = ref.watch(tasteMatchProvider(friend.id)).value?.percent;
    final preview = last == null
        ? 'Say hi'
        : '${last!.isMine(me) ? 'You: ' : ''}${last!.battleId != null && last!.body == kBattleMessage ? 'Sent a battle' : last!.body}';
    return Pressable(
      dim: true,
      onTap: () => Navigator.of(context).push(pushRoute(ChatScreen(friend: friend))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 14),
        child: Row(
          children: [
            Avatar(friend.name, size: 48, photo: friend.avatar, ring: friend.supporter),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          friend.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(17, w: unread > 0 ? FontWeight.w800 : FontWeight.w700),
                        ),
                      ),
                      if (match != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '$match% match',
                          style: T.body(12, color: C.muted, w: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14, color: unread > 0 ? C.ink : C.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (last != null) Text(chatStamp(last!.at), style: T.body(12, color: C.muted)),
                if (unread > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '$unread',
                      textAlign: TextAlign.center,
                      style: T.body(12, color: C.onAccent, w: FontWeight.w800, h: 1.1),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestRow extends ConsumerWidget {
  const _RequestRow({required this.link});
  final FriendLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = link.who;
    Future<void> act(Future<void> Function() f, String failed) async {
      try {
        await f();
      } catch (_) {
        if (context.mounted) toast(context, failed);
      }
    }

    final notifier = ref.read(friendsProvider.notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 10),
      child: Row(
        children: [
          Avatar(p.name, size: 46, photo: p.avatar, ring: p.supporter),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(16, w: FontWeight.w700),
                ),
                Text(
                  '@${p.username}  ·  ${p.city}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(13, color: C.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pressable(
            dim: true,
            onTap: () async {
              final choice = await _askDecline(context, p.name);
              if (choice == 'decline') {
                await act(() => notifier.remove(link), 'Could not decline. Try again.');
              } else if (choice == 'block') {
                // Declining alone lets them send again at once; blocking stops them for good.
                await act(() => notifier.block(p.id), 'Could not block. Try again.');
              } else if (choice == 'report' && context.mounted) {
                await showReportSheet(
                  context,
                  kind: ReportKind.user,
                  targetId: p.id,
                  title: '${p.name} (@${p.username})',
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Text(
                'Decline',
                style: T.body(14, color: C.muted, w: FontWeight.w600),
              ),
            ),
          ),
          Btn(
            'Accept',
            small: true,
            haptic: true,
            onTap: () => act(() => notifier.accept(link), 'Could not accept. Try again.'),
          ),
        ],
      ),
    );
  }
}

class _WaitingRow extends ConsumerWidget {
  const _WaitingRow({required this.link});
  final FriendLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = link.who;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
      child: Row(
        children: [
          Avatar(p.name, size: 40, photo: p.avatar, ring: p.supporter),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${p.name}  ·  @${p.username}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.body(15, w: FontWeight.w600),
            ),
          ),
          Pressable(
            dim: true,
            onTap: () async {
              try {
                await ref.read(friendsProvider.notifier).remove(link);
              } catch (_) {
                if (context.mounted) {
                  toast(context, 'Could not cancel. Try again.');
                }
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                'Cancel',
                style: T.body(14, color: C.muted, w: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ add a friend

Future<void> showAddFriend(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: C.surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
  builder: (_) => const _AddFriendSheet(),
);

class _AddFriendSheet extends ConsumerStatefulWidget {
  const _AddFriendSheet();
  @override
  ConsumerState<_AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends ConsumerState<_AddFriendSheet> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<Profile>? _results;
  bool _loading = false;
  bool _failed = false;
  int _ticket = 0; // ignore answers to searches that are already out of date

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _results = null;
        _loading = false;
        _failed = false;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final ticket = ++_ticket;
    try {
      final r = await searchPeople(q);
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _results = r;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(myUsernameProvider);
    final links = ref.watch(friendsProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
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
                padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 4),
                child: Text('Add a friend', style: T.display(28)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 14),
                child: Text(
                  mine == null ? 'Search by username or name.' : 'Your username is @$mine. Search by username or name.',
                  style: T.body(14, color: C.muted),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad),
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  onChanged: _onChanged,
                  cursorColor: C.accent,
                  style: T.body(16),
                  decoration: InputDecoration(
                    hintText: 'Username or name',
                    hintStyle: T.body(16, color: C.faint),
                    filled: true,
                    fillColor: C.bg,
                    prefixIcon: Icon(Icons.search, size: 20, color: C.muted),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: C.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: C.ink),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    if (_failed)
                      Padding(
                        padding: const EdgeInsets.all(S.pad),
                        child: Text('Could not search. Check your connection.', style: T.body(15, color: C.muted)),
                      )
                    else if (_results != null && _results!.isEmpty && !_loading)
                      Padding(
                        padding: const EdgeInsets.all(S.pad),
                        child: Text(
                          'Nobody found. Check the spelling, or send them the invite link.',
                          style: T.body(15, color: C.muted),
                        ),
                      )
                    else
                      for (final p in _results ?? const <Profile>[]) _ResultRow(person: p, links: links),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultRow extends ConsumerStatefulWidget {
  const _ResultRow({required this.person, required this.links});
  final Profile person;
  final FriendsState links;

  @override
  ConsumerState<_ResultRow> createState() => _ResultRowState();
}

class _ResultRowState extends ConsumerState<_ResultRow> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() f, String done, String failed) async {
    setState(() => _busy = true);
    try {
      await f();
      if (mounted) toast(context, done, bottom: 320);
    } on PostgrestException catch (e) {
      // P0001 is a rate limit, worded by the database.
      if (mounted) toast(context, e.code == 'P0001' ? e.message : failed, bottom: 320);
    } catch (_) {
      if (mounted) toast(context, failed, bottom: 320);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    final link = widget.links.with_(p.id);
    final notifier = ref.read(friendsProvider.notifier);

    final Widget action;
    if (link == null) {
      action = Btn(
        'Add',
        small: true,
        haptic: true,
        onTap: _busy ? null : () => _run(() => notifier.request(p), 'Request sent', 'Could not send. Try again.'),
      );
    } else if (link.state == LinkState.incoming) {
      action = Btn(
        'Accept',
        small: true,
        haptic: true,
        onTap: _busy
            ? null
            : () => _run(() => notifier.accept(link), 'You are friends', 'Could not accept. Try again.'),
      );
    } else if (link.state == LinkState.outgoing) {
      action = Text(
        'Requested',
        style: T.body(14, color: C.muted, w: FontWeight.w600),
      );
    } else {
      action = Text(
        'Friends',
        style: T.body(14, color: C.muted, w: FontWeight.w600),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
      child: Row(
        children: [
          Avatar(p.name, size: 46, photo: p.avatar, ring: p.supporter),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(16, w: FontWeight.w700),
                ),
                Text(
                  '@${p.username}  ·  ${p.city}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(13, color: C.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          action,
        ],
      ),
    );
  }
}

/// "Decline" or "Decline and block". Returns 'decline', 'block' or null.
Future<String?> _askDecline(BuildContext context, String name) {
  return showModalBottomSheet<String>(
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
            Text('Request from $name', style: T.display(24)),
            const SizedBox(height: 16),
            Pressable(
              dim: true,
              onTap: () => Navigator.of(sheet).pop('decline'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Decline', style: T.body(16, w: FontWeight.w700)),
                    Text('They can send another request later.', style: T.body(13, color: C.muted)),
                  ],
                ),
              ),
            ),
            Pressable(
              dim: true,
              onTap: () => Navigator.of(sheet).pop('block'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Decline and block',
                      style: T.body(16, color: C.ember, w: FontWeight.w700),
                    ),
                    Text(
                      'They cannot find you or send requests. You can unblock them from You.',
                      style: T.body(13, color: C.muted),
                    ),
                  ],
                ),
              ),
            ),
            Pressable(
              dim: true,
              onTap: () => Navigator.of(sheet).pop('report'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Report', style: T.body(16, w: FontWeight.w700)),
                    Text(
                      'A fake profile, spam, or something worse. Only the developer sees it.',
                      style: T.body(13, color: C.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
