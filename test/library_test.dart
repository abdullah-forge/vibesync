import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/library.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/models.dart';
import 'package:vibesync/data/player.dart';
import 'package:vibesync/features/library/pick_artists.dart';
import 'package:vibesync/ui/cover_art.dart';

const _preview = 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview/a.m4a';

Side full(String id) => Side('Song $id', 'Artist', ArtSpec.fromId(id), src: 'audius', sid: id);
Side apple(int id) => Side('Apple $id', 'Artist', ArtSpec.fromId('$id'), itunes: id, preview: _preview);

Future<ProviderContainer> demo([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(p)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('songKey matches track_key in schema.sql', () {
    test('a full song is its source and id', () => expect(songKey(full('0dm5kK6')), 'audius:0dm5kK6'));
    test('an Apple song is its id', () => expect(songKey(apple(42)), 'itunes:42'));
    test('a bare preview is its link', () {
      expect(songKey(Side('A', 'B', ArtSpec.fromId('x'), preview: _preview)), _preview);
    });
  });

  group('the copy on the phone', () {
    test('survives a round trip', () {
      final lib = Library(liked: [Song(full('a'))], playlists: [Playlist('p1', 'Late night', [Song(apple(7))])]);
      final back = Library.decode(lib.encode());
      expect(back.liked.single.title, 'Song a');
      expect(back.playlists.single.name, 'Late night');
      expect(back.playlists.single.songs.single.side.itunes, 7);
    });

    test('a damaged copy reads as empty', () {
      expect(Library.decode('{nope').liked, isEmpty);
      expect(Library.decode(null).playlists, isEmpty);
    });

    test('songs with nothing to play are dropped', () {
      final back = Library.decode('{"liked":[{"name":"Silent","sub":""}],"playlists":[]}');
      expect(back.liked, isEmpty);
    });
  });

  group('likes', () {
    test('like, see it, unlike', () async {
      final c = await demo();
      final s = Song(full('a'));
      expect(await c.read(libraryProvider.notifier).toggleLike(s), isNull);
      expect(c.read(libraryProvider).likes(s), isTrue);
      expect(c.read(libraryProvider).likes(Song(full('b'))), isFalse);
      await c.read(libraryProvider.notifier).toggleLike(s);
      expect(c.read(libraryProvider).liked, isEmpty);
    });

    test('newest first, kept after a restart', () async {
      final c = await demo();
      await c.read(libraryProvider.notifier).toggleLike(Song(full('a')));
      await c.read(libraryProvider.notifier).toggleLike(Song(full('b')));
      expect(c.read(libraryProvider).liked.map((s) => s.title), ['Song b', 'Song a']);
      final saved = c.read(prefsProvider).getString('library.demo')!;
      final again = await demo({'library.demo': saved});
      expect(again.read(libraryProvider).liked.length, 2);
    });

    test('a preview of the same song as a full song counts as the same like', () async {
      final c = await demo();
      final side = full('a');
      await c.read(libraryProvider.notifier).toggleLike(Song(side, url: side.playUrl));
      expect(c.read(libraryProvider).likes(Song(side)), isTrue);
    });

    test('a song that cannot be played cannot be liked', () async {
      final c = await demo();
      final silent = Song(Side('Silent', '', ArtSpec.fromId('s')), url: 'https://example.com/x.mp3');
      expect(await c.read(libraryProvider.notifier).toggleLike(silent), isNotNull);
      expect(c.read(libraryProvider).liked, isEmpty);
    });

    test('stops at the limit and says so', () async {
      final many = Library(liked: [for (var i = 0; i < kMaxLikes; i++) Song(full('n$i'))]);
      final c = await demo({'library.demo': many.encode()});
      final problem = await c.read(libraryProvider.notifier).toggleLike(Song(full('onemore')));
      expect(problem, contains('$kMaxLikes'));
      expect(c.read(libraryProvider).liked.length, kMaxLikes);
    });
  });

  group('playlists', () {
    test('make, add, add again, remove, rename, delete', () async {
      final c = await demo();
      final lib = c.read(libraryProvider.notifier);
      final made = await lib.create('  Late night  ');
      expect(made.problem, isNull);
      final id = made.id!;
      expect(c.read(libraryProvider).playlist(id)!.name, 'Late night');

      await lib.add(id, Song(full('a')));
      await lib.add(id, Song(full('a')));
      await lib.add(id, Song(apple(3)));
      expect(c.read(libraryProvider).playlist(id)!.songs.map((s) => s.title), ['Song a', 'Apple 3']);

      await lib.remove(id, Song(full('a')));
      expect(c.read(libraryProvider).playlist(id)!.songs.single.title, 'Apple 3');

      expect(await lib.rename(id, 'Drives'), isNull);
      expect(c.read(libraryProvider).playlist(id)!.name, 'Drives');

      await lib.delete(id);
      expect(c.read(libraryProvider).playlists, isEmpty);
    });

    test('names must be there and short', () async {
      final c = await demo();
      final lib = c.read(libraryProvider.notifier);
      expect((await lib.create('   ')).problem, isNotNull);
      expect((await lib.create('x' * (kMaxPlaylistName + 1))).problem, isNotNull);
      expect(c.read(libraryProvider).playlists, isEmpty);
    });

    test('stops at the playlist and song limits', () async {
      final full500 = [for (var i = 0; i < kMaxPlaylistSongs; i++) Song(full('m$i'))];
      final start = Library(playlists: [
        Playlist('big', 'Big', full500),
        for (var i = 1; i < kMaxPlaylists; i++) Playlist('p$i', 'P$i', const []),
      ]);
      final c = await demo({'library.demo': start.encode()});
      final lib = c.read(libraryProvider.notifier);
      expect((await lib.create('One too many')).problem, contains('$kMaxPlaylists'));
      expect(await lib.add('big', Song(full('extra'))), contains('$kMaxPlaylistSongs'));
    });

    test('stops at 2,000 songs across all playlists', () async {
      final start = Library(playlists: [
        for (var p = 0; p < 4; p++)
          Playlist('p$p', 'P$p', [for (var i = 0; i < kMaxPlaylistSongs; i++) Song(full('s${p}x$i'))]),
        Playlist('small', 'Small', const []),
      ]);
      final c = await demo({'library.demo': start.encode()});
      final lib = c.read(libraryProvider.notifier);
      expect(await lib.add('small', Song(full('one more'.replaceAll(' ', '')))), contains('2,000'));
      expect(c.read(libraryProvider).playlist('small')!.songs, isEmpty);
    });
  });

  group('queue helpers', () {
    test('up next follows the list, or the shuffle order', () {
      expect(upNextIndices(length: 4, start: 1), [2, 3]);
      expect(upNextIndices(length: 4, start: 3), isEmpty);
      expect(upNextIndices(length: 4, start: 2, order: [3, 2, 0, 1]), [0, 1]);
    });

    test('recently played keeps one of each, newest first, at most 20', () {
      var list = <Song>[];
      for (var i = 0; i < 25; i++) {
        list = pushRecent(list, Song(full('r$i')));
      }
      list = pushRecent(list, Song(full('r10')));
      expect(list.length, recentLimit);
      expect(list.first.title, 'Song r10');
      expect(list.where((s) => s.title == 'Song r10').length, 1);
    });

    test('a saved song only comes back with the address its side vouches for', () {
      final s = Song(full('a'));
      expect(Song.fromJson(s.toJson())!.url, s.url);
      final forged = {...s.toJson(), 'url': 'https://evil.example/x.mp3'};
      expect(Song.fromJson(forged), isNull);
    });
  });

  test('the starter queue takes the picked artists in turns', () {
    expect(takeTurns([
      ['a1', 'a2', 'a3'],
      ['b1'],
      ['c1', 'c2'],
    ]), ['a1', 'b1', 'c1', 'a2', 'c2', 'a3']);
    expect(takeTurns(<List<String>>[[], []]), isEmpty);
  });
}
