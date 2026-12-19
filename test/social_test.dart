import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/social.dart';
import 'package:vibesync/data/social_models.dart';

ChatMessage msg(String id, String from, String to, {int minute = 0, String? battle}) => ChatMessage(
      id: id,
      from: from,
      to: to,
      body: 'text $id',
      at: DateTime(2026, 12, 17, 10, minute),
      battleId: battle,
    );

Future<LocalStore> storeFor(String uid) async {
  SharedPreferences.setMockInitialValues({});
  return LocalStore(await SharedPreferences.getInstance(), uid);
}

void main() {
  test('a message survives a JSON round trip', () {
    final m = msg('1', 'a', 'b', minute: 5, battle: 'x');
    final back = ChatMessage.fromJson(m.toJson());
    expect(back.id, '1');
    expect(back.body, 'text 1');
    expect(back.at, m.at);
    expect(back.battleId, 'x');
  });

  test('a messages row from the server becomes a ChatMessage', () {
    final m = ChatMessage.fromRow({
      'id': 'm1',
      'sender': 'a',
      'recipient': 'b',
      'body': 'hello',
      'created_at': '2026-12-17T10:00:00+00:00',
      'battle_id': null,
    });
    expect(m.isMine('a'), isTrue);
    expect(m.isMine('b'), isFalse);
    expect(m.battleId, isNull);
  });

  test('chats are saved on the phone and read back', () async {
    final s = await storeFor('me');
    await s.saveChat('f1', [msg('1', 'f1', 'me'), msg('2', 'me', 'f1', minute: 1)]);
    expect(s.chatIds(), ['f1']);
    expect([for (final m in s.loadChat('f1')) m.id], ['1', '2']);
  });

  test('a chat keeps only the newest 500 messages', () async {
    final s = await storeFor('me');
    await s.saveChat('f1', [for (var i = 0; i < 520; i++) msg('$i', 'f1', 'me')]);
    final kept = s.loadChat('f1');
    expect(kept.length, kMaxMessagesPerChat);
    expect(kept.first.id, '20');
    expect(kept.last.id, '519');
  });

  test('two accounts on one phone never see each other\'s chats', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final a = LocalStore(prefs, 'alice');
    final b = LocalStore(prefs, 'bob');
    await a.saveChat('f1', [msg('1', 'f1', 'alice')]);
    expect(b.loadChat('f1'), isEmpty);
    expect(b.chatIds(), isEmpty);
  });

  test('deleting a chat removes it and its read mark', () async {
    final s = await storeFor('me');
    await s.saveChat('f1', [msg('1', 'f1', 'me')]);
    await s.saveRead({'f1': DateTime(2026, 12, 17)});
    await s.deleteChat('f1');
    expect(s.loadChat('f1'), isEmpty);
    expect(s.chatIds(), isEmpty);
    expect(s.loadRead(), isEmpty);
  });

  test('a damaged chat opens empty instead of crashing', () async {
    SharedPreferences.setMockInitialValues({'chat.me.f1': 'not json{'});
    final s = LocalStore(await SharedPreferences.getInstance(), 'me');
    expect(s.loadChat('f1'), isEmpty);
  });

  test('friends list is cached for offline start', () async {
    final s = await storeFor('me');
    await s.saveFriends([
      const FriendLink(
        linkId: 'l1',
        who: Profile(id: 'f1', username: 'sara', name: 'Sara', city: 'Lahore'),
        state: LinkState.incoming,
      ),
    ]);
    final back = s.loadFriends();
    expect(back.single.who.username, 'sara');
    expect(back.single.state, LinkState.incoming);
  });

  test('unread counts only their messages newer than when you last looked', () {
    final chats = {
      'f1': [
        msg('1', 'f1', 'me', minute: 1),
        msg('2', 'me', 'f1', minute: 2),
        msg('3', 'f1', 'me', minute: 3),
        msg('4', 'f1', 'me', minute: 4),
      ],
    };
    expect(ChatState(chats, const {}).unread('f1', 'me'), 3);
    expect(ChatState(chats, {'f1': DateTime(2026, 12, 17, 10, 3)}).unread('f1', 'me'), 1);
    expect(ChatState(chats, {'f1': DateTime(2026, 12, 17, 10, 4)}).unread('f1', 'me'), 0);
  });

  test('taste match needs 3 shared battles before it shows a percentage', () {
    expect((shared: 0, agreed: 0).percent, isNull);
    expect((shared: 2, agreed: 2).percent, isNull);
    expect((shared: 3, agreed: 2).percent, 67);
    expect((shared: 12, agreed: 9).percent, 75);
    expect((shared: 4, agreed: 0).percent, 0);
  });
}
