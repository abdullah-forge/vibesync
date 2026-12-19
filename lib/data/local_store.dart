import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'social_models.dart';

/// Set in main(). Chats live here, on the phone (browser storage on the web).
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider'));

/// How many messages one chat keeps on the phone. Older ones drop off.
const kMaxMessagesPerChat = 500;

/// Everything the phone remembers about one account, keyed by the account id so two
/// accounts on one device never see each other's chats.
class LocalStore {
  LocalStore(this._p, this.uid);
  final SharedPreferences _p;
  final String uid;

  String _chatKey(String friendId) => 'chat.$uid.$friendId';
  String get _chatsIndex => 'chats.$uid';
  String get _readKey => 'read.$uid';
  String get _friendsKey => 'friends.$uid';

  /// Removes everything this phone keeps for this account: chats, read marks, friends,
  /// pictures, streak, profile and saved albums.
  Future<void> wipeAccount() async {
    for (final k in _p.getKeys().toList()) {
      if (k.contains('.$uid')) await _p.remove(k);
    }
  }

  // ---- friends' pictures

  String _avatarKey(String userId) => 'avatar.$uid.$userId';

  /// A friend's picture, if the phone holds exactly version [v] of it.
  String? avatarData(String userId, int v) {
    final raw = _p.getString(_avatarKey(userId));
    if (raw == null) return null;
    final cut = raw.indexOf('|');
    if (cut < 0 || int.tryParse(raw.substring(0, cut)) != v) return null;
    return raw.substring(cut + 1);
  }

  Future<void> saveAvatar(String userId, int v, String data) => _p.setString(_avatarKey(userId), '$v|$data');

  // ---- messages

  List<String> chatIds() => _p.getStringList(_chatsIndex) ?? const [];

  List<ChatMessage> loadChat(String friendId) {
    final raw = _p.getString(_chatKey(friendId));
    if (raw == null) return const [];
    try {
      return [
        for (final m in jsonDecode(raw) as List) ChatMessage.fromJson(Map<String, dynamic>.from(m as Map)),
      ];
    } catch (_) {
      return const []; // A damaged chat should never crash the app.
    }
  }

  Future<void> saveChat(String friendId, List<ChatMessage> messages) async {
    final kept = messages.length > kMaxMessagesPerChat
        ? messages.sublist(messages.length - kMaxMessagesPerChat)
        : messages;
    await _p.setString(_chatKey(friendId), jsonEncode([for (final m in kept) m.toJson()]));
    final ids = chatIds();
    if (!ids.contains(friendId)) await _p.setStringList(_chatsIndex, [...ids, friendId]);
  }

  Future<void> deleteChat(String friendId) async {
    await _p.remove(_chatKey(friendId));
    await _p.setStringList(_chatsIndex, [for (final id in chatIds()) if (id != friendId) id]);
    final read = loadRead()..remove(friendId);
    await _p.setString(_readKey, jsonEncode({for (final e in read.entries) e.key: e.value.millisecondsSinceEpoch}));
  }

  // ---- when each chat was last opened (for unread counts)

  Map<String, DateTime> loadRead() {
    final raw = _p.getString(_readKey);
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: DateTime.fromMillisecondsSinceEpoch(e.value as int),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveRead(Map<String, DateTime> read) =>
      _p.setString(_readKey, jsonEncode({for (final e in read.entries) e.key: e.value.millisecondsSinceEpoch}));

  // ---- friends list, so it shows at once and offline

  List<FriendLink> loadFriends() {
    final raw = _p.getString(_friendsKey);
    if (raw == null) return const [];
    try {
      return [
        for (final f in jsonDecode(raw) as List) FriendLink.fromJson(Map<String, dynamic>.from(f as Map)),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveFriends(List<FriendLink> links) =>
      _p.setString(_friendsKey, jsonEncode([for (final l in links) l.toJson()]));
}
