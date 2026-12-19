import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/my_profile.dart';
import 'package:vibesync/data/progress.dart';
import 'package:vibesync/data/social_models.dart';

void main() {
  group('profile', () {
    test('a profile row keeps bio and picture version, and the saved copy never holds the picture', () {
      final p = Profile.fromJson({
        'id': 'u1',
        'username': 'hira.m',
        'name': 'Hira',
        'city': 'Lahore',
        'bio': 'loves slow songs',
        'avatar_v': 3,
      }).withAvatar('AAAA');
      expect((p.bio, p.avatarV, p.avatar), ('loves slow songs', 3, 'AAAA'));
      expect(p.toJson().containsKey('avatar'), isFalse);
      expect(Profile.fromJson(p.toJson()).avatarV, 3);
    });

    test('an old saved friend list without the new fields still loads', () {
      final p = Profile.fromJson({'id': 'u1', 'username': 'a', 'name': 'A', 'city': 'Other'});
      expect((p.bio, p.avatarV, p.avatar), (null, 0, null));
    });

    test('my profile survives a save and load', () {
      const m = MyProfile(name: 'Ali Khan', bio: 'slow songs', avatar: 'AAAA');
      final back = MyProfile.fromJson(m.toJson());
      expect((back.name, back.bio, back.avatar), ('Ali Khan', 'slow songs', 'AAAA'));
    });
  });

  group('friend pictures on the phone', () {
    test('a picture is used only while its version matches', () async {
      SharedPreferences.setMockInitialValues({});
      final store = LocalStore(await SharedPreferences.getInstance(), 'me');
      expect(store.avatarData('f1', 1), isNull);
      await store.saveAvatar('f1', 1, 'PIC1');
      expect(store.avatarData('f1', 1), 'PIC1');
      expect(store.avatarData('f1', 2), isNull); // they changed it, so download again
      await store.saveAvatar('f1', 2, 'PIC2');
      expect(store.avatarData('f1', 2), 'PIC2');
    });

    test('two accounts on one phone keep separate copies', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await LocalStore(prefs, 'me').saveAvatar('f1', 1, 'MINE');
      expect(LocalStore(prefs, 'other').avatarData('f1', 1), isNull);
    });
  });

  group('profile meter and badges', () {
    List<ProfileStep> steps({bool photo = false, bool bio = false, bool city = true, int votes = 0, int friends = 0}) =>
        profileSteps(hasPhoto: photo, hasBio: bio, cityPicked: city, votes: votes, friends: friends);

    test('signing up already counts: a new account starts at 2 of 6, not 0', () {
      expect(steps().where((s) => s.done).length, 2);
    });

    test('with no city picked it starts at 1, and every real action adds one', () {
      expect(steps(city: false).where((s) => s.done).length, 1);
      expect(steps(photo: true, bio: true, votes: 1, friends: 1).every((s) => s.done), isTrue);
    });

    test('the first open step is the one shown next', () {
      expect(steps().firstWhere((s) => !s.done).id, 'photo');
      expect(steps(photo: true).firstWhere((s) => !s.done).id, 'bio');
    });

    test('badges are earned only from real counts and show progress otherwise', () {
      final b = badgesFor(votes: 2, bestStreak: 3, crowdAgree: 4, started: 0, friends: 1);
      final byName = {for (final x in b) x.name: x};
      expect(byName['First vote']!.earned, isTrue);
      expect(byName['On a roll']!.earned, isTrue);
      expect(byName['Week streak']!.earned, isFalse);
      expect((byName['Called it']!.have, byName['Called it']!.need), (4, 5));
      expect(byName['Battle starter']!.earned, isFalse);
      expect(byName['Connector']!.earned, isFalse);
      expect(byName['Ten favourites']!.earned, isFalse);
      expect(badgesFor(votes: 0, bestStreak: 0, crowdAgree: 0, started: 0, friends: 0, likes: 10)
          .firstWhere((x) => x.name == 'Ten favourites').earned, isTrue);
    });
  });
}
