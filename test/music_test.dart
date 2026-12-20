import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/links.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/models.dart';
import 'package:vibesync/data/music.dart';
import 'package:vibesync/data/providers.dart';
import 'package:vibesync/ui/cover_art.dart';

const _art = 'https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/7e/dc/91/x/1200220101269.jpg/100x100bb.jpg';
const _preview = 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/54/x/mzaf_1.plus.aac.p.m4a';

void main() {
  group('outside links', () {
    test('only Apple artwork and Apple previews are accepted', () {
      expect(appleArtOrNull(_art), _art);
      expect(appleArtOrNull('https://evil.example/x.jpg'), isNull);
      expect(appleArtOrNull('javascript:alert(1)'), isNull);
      expect(applePreviewOrNull(_preview), _preview);
      expect(applePreviewOrNull('https://audio-ssl.itunes.apple.com.evil.example/x.m4a'), isNull);
      expect(applePreviewOrNull(42), isNull);
    });

    test('Apple artwork can be asked for at another size', () {
      expect(appleArtAt(_art, 600), endsWith('/600x600bb.jpg'));
    });
  });

  group('songs from search', () {
    test("a song keeps how long it lasts (Apple's trackTimeMillis), an album and a missing value do not", () {
      Track? row(Map<String, dynamic> extra, {required bool album}) => Track.fromJson({
            album ? 'collectionId' : 'trackId': 5,
            album ? 'collectionName' : 'trackName': 'Believer',
            'artistName': 'Imagine Dragons',
            ...extra,
          }, album: album);
      expect(row({'trackTimeMillis': 204000}, album: false)!.seconds, 204);
      expect(row({}, album: false)!.seconds, isNull);
      expect(row({'trackTimeMillis': 0}, album: false)!.seconds, isNull);
      expect(row({'trackTimeMillis': 204000}, album: true)!.seconds, isNull);
    });

    test('a search row becomes a battle side with art, preview and id', () {
      final t = Track.fromJson({
        'trackId': 1617,
        'trackName': 'Rangeen',
        'artistName': 'Hasan Raheem',
        'artworkUrl100': _art,
        'previewUrl': _preview,
        'releaseDate': '2023-05-01T07:00:00Z',
      }, album: false)!;
      expect((t.title, t.artist, t.year), ('Rangeen', 'Hasan Raheem', 2023));
      final s = t.toSide();
      expect(s.preview, _preview);
      expect(s.itunes, 1617);
      expect(s.art.url, endsWith('600x600bb.jpg'));
      final back = Side.fromJson(s.toJson());
      expect((back.name, back.preview, back.itunes, back.art.url), (s.name, s.preview, s.itunes, s.art.url));
    });

    test('a hostile link in a side from the server is dropped, not used', () {
      final s = Side.fromJson({'name': 'X', 'sub': 'Y', 'art': 'https://evil.example/a.jpg', 'preview': 'http://x/y.mp3'});
      expect(s.art.url, isNull);
      expect(s.preview, isNull);
    });

    test('long names are cut to what the database accepts', () {
      final t = Track(id: 1, title: 'x' * 120, artist: 'y', isAlbum: false);
      expect(t.toSide().name.length, lessThanOrEqualTo(80));
    });

    test('a row missing its id or title is skipped', () {
      expect(Track.fromJson({'trackName': 'No id', 'artistName': 'A'}, album: false), isNull);
    });
  });

  group('battle rows', () {
    test('a broken row is skipped instead of breaking the list', () {
      expect(Battle.tryFromRow({'id': 'x', 'kind': 'album', 'a': {'name': 1}, 'b': {}, 'votes_a': 'many'}), isNull);
    });

    test('song battles read back as songs', () {
      final b = Battle.tryFromRow({
        'id': 'x',
        'kind': 'song',
        'a': {'name': 'A', 'sub': 'a'},
        'b': {'name': 'B', 'sub': 'b'},
        'votes_a': 0,
        'votes_b': 0,
        'ends_at': DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String(),
      })!;
      expect(b.kind, BattleKind.song);
      expect(b.kind.label, 'Song vs song');
    });

    test('an ended battle or another city\'s battle cannot be voted in', () {
      final open = Battle(
        id: 'o',
        kind: BattleKind.album,
        a: const Side('A', '', ArtSpec(0, 0)),
        b: const Side('B', '', ArtSpec(0, 1)),
        votesA: 0,
        votesB: 0,
        endsAt: DateTime.now().add(const Duration(hours: 1)),
        city: 'Lahore',
      );
      final over = Battle(
        id: 'e',
        kind: BattleKind.album,
        a: open.a,
        b: open.b,
        votesA: 3,
        votesB: 1,
        endsAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(open.votableBy('Lahore'), isTrue);
      expect(open.votableBy('Karachi'), isFalse);
      expect(over.ended, isTrue);
      expect(over.votableBy('Lahore'), isFalse);
      expect(open.copyWith(myVote: 0).votableBy('Lahore'), isFalse);
    });
  });

  group('voting (demo mode)', () {
    late ProviderContainer c;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    });
    tearDown(() => c.dispose());

    test('a second tap on the same battle does not count twice', () async {
      final n = c.read(battlesProvider.notifier);
      final id = c.read(battlesProvider).firstWhere((b) => !b.voted && !b.ended && b.city == null).id;
      final before = c.read(battleProvider(id)).total;
      final results = await Future.wait([n.vote(id, 0), n.vote(id, 1)]);
      expect(results, [true, false]);
      final after = c.read(battleProvider(id));
      expect(after.total, before + 1);
      expect(after.myVote, 0);
    });
  });
}
