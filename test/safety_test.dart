import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/models.dart';
import 'package:vibesync/data/providers.dart';
import 'package:vibesync/data/safety.dart';

void main() {
  test('deleting an account wipes only that account from the phone', () async {
    SharedPreferences.setMockInitialValues({
      'chat.u1.f1': '[]',
      'chats.u1': <String>['f1'],
      'habit.u1': '{}',
      'avatar.u1.f2': '1|PIC',
      'myprofile.u1': '{}',
      'saved.u1': <String>['x'],
      'chat.u2.f1': '[]',
      'habit.u2': '{}',
      'habit.demo': '{}',
    });
    final prefs = await SharedPreferences.getInstance();
    await LocalStore(prefs, 'u1').wipeAccount();
    expect(prefs.getKeys(), {'chat.u2.f1', 'habit.u2', 'habit.demo'});
  });

  test('every report reason matches the database list', () {
    expect(kReportReasons.keys.toSet(), {'spam', 'harassment', 'sexual', 'impersonation', 'other'});
  });

  test('a report in demo mode never leaves the phone', () async {
    expect(await fileReport(kind: ReportKind.battle, targetId: 'x', reason: 'spam'), isNull);
  });

  test('a battle row remembers when it was made', () {
    final b = Battle.tryFromRow({
      'id': 'x',
      'kind': 'album',
      'a': {'name': 'A'},
      'b': {'name': 'B'},
      'votes_a': 0,
      'votes_b': 0,
      'ends_at': '2030-01-01T00:00:00Z',
      'created_at': '2026-12-18T10:00:00Z',
    })!;
    expect(b.createdAt!.toUtc(), DateTime.utc(2026, 12, 18, 10));
  });

  test('a removed or hidden battle leaves the list', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final first = c.read(battlesProvider).first.id;
    c.read(battlesProvider.notifier).forget(first);
    expect(c.read(battlesProvider).any((b) => b.id == first), isFalse);
  });
}
