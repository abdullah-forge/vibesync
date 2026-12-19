import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'local_store.dart';
import 'session.dart';
import 'social_models.dart';

/// False while the app is in the background (another app on top, or the browser tab hidden).
/// Background polling would burn the free plan's bandwidth for nobody.
bool get appInFront {
  final s = WidgetsBinding.instance.lifecycleState;
  return s == null || s == AppLifecycleState.resumed;
}

// ---------------------------------------------------------------- friends

@immutable
class FriendsState {
  const FriendsState(this.links, this.status);
  final List<FriendLink> links;
  final String status; // 'loading', 'ready' or 'error'

  List<FriendLink> get friends => [
    for (final l in links)
      if (l.state == LinkState.friend) l,
  ];
  List<FriendLink> get incoming => [
    for (final l in links)
      if (l.state == LinkState.incoming) l,
  ];
  List<FriendLink> get outgoing => [
    for (final l in links)
      if (l.state == LinkState.outgoing) l,
  ];

  /// The link with this person, if any.
  FriendLink? with_(String userId) => links.where((l) => l.who.id == userId).firstOrNull;
}

final friendsProvider = NotifierProvider<FriendsNotifier, FriendsState>(FriendsNotifier.new);

/// Friends and requests. The server holds the links; the phone keeps a copy so the
/// list shows at once and offline.
class FriendsNotifier extends Notifier<FriendsState> {
  String? _uid;
  LocalStore? _store;

  @override
  FriendsState build() {
    if (!Config.live) return const FriendsState([], 'ready');
    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    if (uid == null) return const FriendsState([], 'ready');
    _uid = uid;
    _store = LocalStore(ref.watch(prefsProvider), uid);

    // A slow check instead of Realtime: the free plan allows 200 live connections in all,
    // so only an open chat holds one. It sleeps while the app is in the background.
    final timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (appInFront) reload();
    });
    final life = AppLifecycleListener(onResume: reload);
    ref.onDispose(() {
      life.dispose();
      timer.cancel();
    });
    Future.microtask(reload);
    return FriendsState(_withCachedPictures(_store!.loadFriends()), 'loading');
  }

  Future<void> reload() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final rows = await sb
          .from('friendships')
          .select(
            'id, status, requester, addressee, '
            'rq:profiles!requester(id, username, name, city, bio, avatar_v, supporter), '
            'ad:profiles!addressee(id, username, name, city, bio, avatar_v, supporter)',
          );
      final waiting = rows.any((r) => r['requester'] == uid && r['status'] == 'pending')
          ? await sb.rpc('my_sent_requests') as List
          : const [];
      final sent = {for (final s in waiting) (s as Map)['link_id'] as String: Map<String, dynamic>.from(s)};
      final links = <FriendLink>[];
      for (final r in rows) {
        final iAsked = r['requester'] == uid;
        final other = ((iAsked ? r['ad'] : r['rq']) as Map?) ?? (iAsked ? sent[r['id']] : null);
        if (other == null) continue;
        links.add(
          FriendLink(
            linkId: r['id'] as String,
            who: Profile.fromJson(Map<String, dynamic>.from(other)),
            state: r['status'] == 'accepted' ? LinkState.friend : (iAsked ? LinkState.outgoing : LinkState.incoming),
          ),
        );
      }
      await _store?.saveFriends(links);
      await _fetchMissingPictures(links);
      state = FriendsState(_withCachedPictures(links), 'ready');
    } catch (_) {
      state = FriendsState(state.links, state.links.isEmpty ? 'error' : 'ready');
    }
  }

  /// Puts each person's picture on their profile, from what the phone already holds.
  List<FriendLink> _withCachedPictures(List<FriendLink> links) {
    final store = _store;
    if (store == null) return links;
    return [
      for (final l in links)
        FriendLink(
          linkId: l.linkId,
          state: l.state,
          who: l.who.avatarV > 0 ? l.who.withAvatar(store.avatarData(l.who.id, l.who.avatarV)) : l.who,
        ),
    ];
  }

  /// Downloads only the pictures that are new or changed. The list above carries just a
  /// version number, so the regular refresh stays tiny.
  Future<void> _fetchMissingPictures(List<FriendLink> links) async {
    final store = _store;
    if (store == null) return;
    final need = [
      for (final l in links)
        if (l.who.avatarV > 0 && store.avatarData(l.who.id, l.who.avatarV) == null) l.who.id,
    ];
    if (need.isEmpty) return;
    try {
      final rows = await sb.from('profiles').select('id, avatar, avatar_v').inFilter('id', need);
      for (final r in rows) {
        final data = r['avatar'] as String?;
        if (data != null) await store.saveAvatar(r['id'] as String, (r['avatar_v'] as num).toInt(), data);
      }
    } catch (_) {
      // Try again on the next refresh.
    }
  }

  Future<void> request(Profile p) async {
    await sb.from('friendships').insert({'addressee': p.id});
    await reload();
  }

  Future<void> accept(FriendLink l) async {
    await sb.from('friendships').update({'status': 'accepted'}).eq('id', l.linkId);
    await reload();
  }

  /// Decline a request, cancel one you sent, or unfriend. Chat history stays on your phone.
  Future<void> remove(FriendLink l) async {
    await sb.from('friendships').delete().eq('id', l.linkId);
    await reload();
  }

  Future<void> block(String userId) async {
    await sb.rpc('block_user', params: {'target': userId});
    await ref.read(chatProvider.notifier).forget(userId);
    await reload();
  }
}

/// People whose username or name starts with [q]. Needs at least 2 letters.
Future<List<Profile>> searchPeople(String q) async {
  if (q.trim().length < 2) return const [];
  final rows = await sb.rpc('search_people', params: {'q': q.trim()}) as List;
  return [for (final r in rows) Profile.fromJson(Map<String, dynamic>.from(r as Map))];
}

// ---------------------------------------------------------------- chat

@immutable
class ChatState {
  const ChatState(this.chats, this.read);
  final Map<String, List<ChatMessage>> chats;
  final Map<String, DateTime> read; // when you last had that chat open

  List<ChatMessage> of(String friendId) => chats[friendId] ?? const [];
  ChatMessage? last(String friendId) => of(friendId).lastOrNull;

  int unread(String friendId, String me) {
    final seen = read[friendId] ?? DateTime.fromMillisecondsSinceEpoch(0);
    return of(friendId).where((m) => !m.isMine(me) && m.at.isAfter(seen)).length;
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(ChatNotifier.new);

/// Chat. A message waits on the server only until this phone collects it: it is saved
/// here first, and only then deleted from the server. History lives on the phone.
class ChatNotifier extends Notifier<ChatState> {
  String? _uid;
  LocalStore? _store;
  bool _syncing = false;

  @override
  ChatState build() {
    if (!Config.live) return const ChatState({}, {});
    final uid = ref.watch(sessionProvider.select((s) => s?.user.id));
    if (uid == null) return const ChatState({}, {});
    _uid = uid;
    final store = _store = LocalStore(ref.watch(prefsProvider), uid);

    // Outside an open chat a 30 second check is enough (see openLive).
    final timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (appInFront) sync();
    });
    final life = AppLifecycleListener(onResume: sync);
    ref.onDispose(() {
      life.dispose();
      timer.cancel();
    });
    Future.microtask(sync);

    return ChatState({for (final id in store.chatIds()) id: store.loadChat(id)}, store.loadRead());
  }

  /// Instant delivery while a chat is open. The free plan allows 200 live connections in
  /// all, so only open chats hold one; close it with sb.removeChannel when the chat closes.
  RealtimeChannel? openLive() {
    final uid = _uid;
    if (uid == null) return null;
    return sb
        .channel('inbox-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'recipient', value: uid),
          callback: (_) => sync(),
        )
        .subscribe();
  }

  /// Collect new messages: save on the phone, then clear them from the server.
  Future<void> sync() async {
    final uid = _uid;
    if (uid == null || _syncing) return;
    _syncing = true;
    try {
      final rows = await sb.from('messages').select().eq('recipient', uid).order('created_at');
      if (rows.isEmpty) return;
      final incoming = [for (final r in rows) ChatMessage.fromRow(r)];
      final byFriend = <String, List<ChatMessage>>{};
      for (final m in incoming) {
        (byFriend[m.from] ??= []).add(m);
      }
      // Merge into the newest state each time (not a copy taken before the awaits), so a
      // message you send while this runs is never overwritten.
      for (final entry in byFriend.entries) {
        final list = [...(state.chats[entry.key] ?? const <ChatMessage>[])];
        for (final m in entry.value) {
          if (!list.any((x) => x.id == m.id)) list.add(m); // already saved on an earlier try
        }
        list.sort((a, b) => a.at.compareTo(b.at));
        state = ChatState({...state.chats, entry.key: list}, state.read);
        // If the phone cannot save (storage full), this throws and the server keeps its copy.
        await _store!.saveChat(entry.key, list);
      }

      // Saved. Now the server copy can go.
      await sb.from('messages').delete().inFilter('id', [for (final m in incoming) m.id]);
    } catch (_) {
      // Offline or a hiccup: the messages are still on the server and the next sync gets them.
    } finally {
      _syncing = false;
    }
  }

  /// Returns null on success, or a short reason to show the person.
  Future<String?> send(String friendId, String body, {String? battleId}) async {
    final text = body.trim();
    if (text.isEmpty || _uid == null) return null;
    try {
      final row = await sb
          .from('messages')
          .insert({'recipient': friendId, 'body': text, 'battle_id': ?battleId})
          .select()
          .single();
      final sent = ChatMessage.fromRow(row);
      final list = [...(state.chats[friendId] ?? const <ChatMessage>[])];
      if (!list.any((x) => x.id == sent.id)) list.add(sent);
      state = ChatState({...state.chats, friendId: list}, state.read);
      try {
        await _store!.saveChat(friendId, list);
      } catch (_) {
        // The message was delivered; only this phone's copy failed. Never say "could not send"
        // for a message the server already has, or the person sends it twice.
      }
      return null;
    } on PostgrestException catch (e) {
      if (e.code == 'P0001') return e.message; // a rate limit, worded by the database
      return e.code == '42501' ? 'You can only message friends.' : 'Could not send. Try again.';
    } catch (_) {
      return 'Could not send. Check your connection.';
    }
  }

  Future<void> markRead(String friendId) async {
    final last = state.last(friendId);
    if (last == null) return;
    final seen = state.read[friendId];
    if (seen != null && !last.at.isAfter(seen)) return;
    final read = {...state.read, friendId: last.at};
    state = ChatState(state.chats, read);
    await _store?.saveRead(read);
  }

  /// Erase one chat from this phone (used when you block someone).
  Future<void> forget(String friendId) async {
    await _store?.deleteChat(friendId);
    final chats = {...state.chats}..remove(friendId);
    final read = {...state.read}..remove(friendId);
    state = ChatState(chats, read);
  }
}

/// Unread messages across all current friends, for the badge on the Friends tab.
final unreadTotalProvider = Provider<int>((ref) {
  if (!Config.live) return 0;
  final me = ref.watch(sessionProvider.select((s) => s?.user.id));
  if (me == null) return 0;
  final chat = ref.watch(chatProvider);
  final friends = ref.watch(friendsProvider).friends;
  return friends.fold<int>(0, (sum, f) => sum + chat.unread(f.who.id, me));
});

// ---------------------------------------------------------------- taste match and blocked people

/// Of the battles you both voted in, how many you picked the same side on.
typedef TasteMatch = ({int shared, int agreed});

/// Needs at least this many shared battles before a percentage means anything.
const kMinSharedForMatch = 3;

extension TasteMatchX on TasteMatch {
  int? get percent => shared < kMinSharedForMatch ? null : (agreed / shared * 100).round();
}

final tasteMatchProvider = FutureProvider.autoDispose.family<TasteMatch, String>((ref, friendId) async {
  if (!Config.live) return (shared: 0, agreed: 0);
  // New votes by either of you change the answer, so refresh when the friends list reloads.
  ref.watch(friendsProvider.select((s) => s.friends.length));
  final rows = await sb.rpc('taste_match', params: {'friend': friendId}) as List;
  if (rows.isEmpty) return (shared: 0, agreed: 0);
  final r = Map<String, dynamic>.from(rows.first as Map);
  return (shared: (r['shared'] as num).toInt(), agreed: (r['agreed'] as num).toInt());
});

final blockedProvider = FutureProvider.autoDispose<List<Profile>>((ref) async {
  if (!Config.live) return const [];
  final rows = await sb.rpc('my_blocked') as List;
  return [
    for (final r in rows)
      Profile(
        id: r['id'] as String,
        username: r['username'] as String? ?? '',
        name: r['name'] as String? ?? '',
        city: '',
      ),
  ];
});

Future<void> unblock(WidgetRef ref, String userId) async {
  await sb.rpc('unblock_user', params: {'target': userId});
  ref.invalidate(blockedProvider);
}
