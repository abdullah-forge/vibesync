import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'local_store.dart';
import 'models.dart';
import 'player.dart';
import 'session.dart';

// Keep these in step with the policies in schema.sql.
const kMaxLikes = 2000;
const kMaxPlaylists = 50;
const kMaxPlaylistSongs = 500;

/// Songs across all your playlists together, so one account cannot fill the database.
const kMaxPlaylistSongsTotal = 2000;
const kMaxPlaylistName = 60;

/// The name a song is saved under, so it is saved once: `audius:ID`, `itunes:ID` or the
/// preview link. The database works it out the same way (track_key in schema.sql).
String? songKey(Side s) {
  if (s.src != null && s.sid != null) return '${s.src}:${s.sid}';
  if (s.itunes != null) return 'itunes:${s.itunes}';
  return s.preview;
}

/// A playlist you made.
@immutable
class Playlist {
  const Playlist(this.id, this.name, this.songs);
  final String id, name;
  final List<Song> songs;

  Playlist copyWith({String? name, List<Song>? songs}) => Playlist(id, name ?? this.name, songs ?? this.songs);

  bool has(Song s) {
    final k = songKey(s.side);
    return songs.any((x) => songKey(x.side) == k);
  }
}

/// Your liked songs (newest first) and your playlists (oldest first).
@immutable
class Library {
  Library({this.liked = const [], this.playlists = const []});
  final List<Song> liked;
  final List<Playlist> playlists;

  late final Set<String?> _likedKeys = {for (final s in liked) songKey(s.side)};

  bool likes(Song s) => _likedKeys.contains(songKey(s.side));

  Playlist? playlist(String id) => playlists.where((p) => p.id == id).firstOrNull;

  Library copyWith({List<Song>? liked, List<Playlist>? playlists}) =>
      Library(liked: liked ?? this.liked, playlists: playlists ?? this.playlists);

  String encode() => jsonEncode({
    'liked': [for (final s in liked) s.side.toJson()],
    'playlists': [
      for (final p in playlists)
        {
          'id': p.id,
          'name': p.name,
          'songs': [for (final s in p.songs) s.side.toJson()],
        },
    ],
  });

  /// Reads the copy kept on the phone. A damaged copy reads as empty.
  static Library decode(String? raw) {
    if (raw == null) return Library();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return Library(
        liked: _songs(j['liked']),
        playlists: [
          for (final p in (j['playlists'] as List? ?? const []))
            if (p is Map && p['id'] is String && p['name'] is String)
              Playlist(p['id'] as String, p['name'] as String, _songs(p['songs'])),
        ],
      );
    } catch (_) {
      return Library();
    }
  }
}

/// Only songs that can be played and saved; anything else is dropped.
List<Song> _songs(Object? list) => [
  for (final j in (list is List ? list : const []))
    if (j is Map<String, dynamic>) ?_song(Side.fromJson(j)),
];

Song? _song(Side s) => s.playUrl == null ? null : Song(s);

final libraryProvider = NotifierProvider<LibraryNotifier, Library>(LibraryNotifier.new);

/// Your library. Kept on the phone so it opens at once; when signed in it is also saved to your
/// account, so it follows you to a new phone. Changes show at once and are undone if the server
/// refuses them. Every change returns null when it worked, or a sentence saying why not.
class LibraryNotifier extends Notifier<Library> {
  String _key = 'library.demo';
  String? _uid;
  var _seq = 0;

  @override
  Library build() {
    final uid = Config.live ? ref.watch(sessionProvider.select((s) => s?.user.id)) : null;
    _uid = uid;
    _key = 'library.${uid ?? 'demo'}';
    if (uid != null) Future.microtask(() => _load(uid));
    return Library.decode(ref.read(prefsProvider).getString(_key));
  }

  void _keep() => ref.read(prefsProvider).setString(_key, state.encode());

  Future<void> _load(String uid) async {
    try {
      final likes = await _all((from, to) =>
          sb.from('liked_tracks').select('track').order('created_at', ascending: false).range(from, to));
      final lists = await sb.from('playlists').select('id, name').order('created_at');
      final tracks = await _all((from, to) =>
          sb.from('playlist_tracks').select('playlist_id, track').order('added_at').range(from, to));
      if (_uid != uid) return;
      final byList = <String, List<Object?>>{};
      for (final t in tracks) {
        (byList[t['playlist_id'] as String] ??= []).add(t['track']);
      }
      state = Library(
        liked: _songs([for (final l in likes) l['track']]),
        playlists: [for (final p in lists) Playlist(p['id'] as String, p['name'] as String, _songs(byList[p['id']]))],
      );
      _keep();
    } catch (_) {
      // Offline: keep the copy from the phone.
    }
  }

  /// Every row, 1,000 at a time: the API never returns more than that in one answer, and a
  /// short read would quietly drop songs from the phone's copy.
  static Future<List<Map<String, dynamic>>> _all(
    Future<List<Map<String, dynamic>>> Function(int from, int to) page,
  ) async {
    const size = 1000;
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += size) {
      final rows = await page(from, from + size - 1);
      out.addAll(rows);
      if (rows.length < size) return out;
    }
  }

  /// The database words its own limits ("Your playlists hold up to 2,000 songs in all.");
  /// a plain permission refusal gets [fallback].
  static String _refusal(PostgrestException e, String fallback) =>
      e.message.contains('row-level security') || e.message.isEmpty ? fallback : e.message;

  /// Applies [change] at once, then asks the server; puts things back if it says no.
  Future<String?> _apply(Library Function(Library) change, Future<void> Function()? remote, String refused) async {
    final before = state;
    state = change(state);
    _keep();
    if (remote == null || _uid == null) return null;
    try {
      await remote();
      return null;
    } on PostgrestException catch (e) {
      if (e.code == '23505') return null; // already saved: nothing to do
      state = before;
      _keep();
      return e.code == '42501' ? _refusal(e, refused) : "That didn't save. Try again in a moment.";
    } catch (_) {
      state = before;
      _keep();
      return "That didn't save. Check your connection.";
    }
  }

  // ---------------------------------------------------------------- likes

  /// Likes the song, or unlikes it when it is already liked.
  Future<String?> toggleLike(Song s) {
    final key = songKey(s.side);
    if (!s.savable || key == null) return Future.value("This one can't be saved.");
    if (state.likes(s)) {
      return _apply(
        (l) => l.copyWith(
          liked: [
            for (final x in l.liked)
              if (songKey(x.side) != key) x,
          ],
        ),
        () => sb.from('liked_tracks').delete().eq('key', key),
        "That didn't save. Try again in a moment.",
      );
    }
    if (state.liked.length >= kMaxLikes) {
      return Future.value('You have $kMaxLikes liked songs, the most there is room for. Unlike a few first.');
    }
    return _apply(
      (l) => l.copyWith(liked: [Song(s.side), ...l.liked]),
      () => sb.from('liked_tracks').insert({'key': key, 'track': s.side.toJson()}),
      'You have $kMaxLikes liked songs, the most there is room for. Unlike a few first.',
    );
  }

  // ---------------------------------------------------------------- playlists

  /// Makes a playlist and returns its id, or the reason it could not.
  Future<({String? id, String? problem})> create(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return (id: null, problem: 'Give it a name.');
    if (clean.length > kMaxPlaylistName) {
      return (id: null, problem: 'Keep the name under $kMaxPlaylistName characters.');
    }
    if (state.playlists.length >= kMaxPlaylists) {
      return (id: null, problem: 'You have $kMaxPlaylists playlists, the most there is room for.');
    }
    var id = 'local-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
    if (_uid != null) {
      try {
        final row = await sb.from('playlists').insert({'name': clean}).select('id').single();
        id = row['id'] as String;
      } on PostgrestException catch (e) {
        return (
          id: null,
          problem: e.code == '42501'
              ? 'You have $kMaxPlaylists playlists, the most there is room for.'
              : "That didn't save. Try again.",
        );
      } catch (_) {
        return (id: null, problem: "That didn't save. Check your connection.");
      }
    }
    state = state.copyWith(playlists: [...state.playlists, Playlist(id, clean, const [])]);
    _keep();
    return (id: id, problem: null);
  }

  Future<String?> rename(String id, String name) {
    final clean = name.trim();
    if (clean.isEmpty) return Future.value('Give it a name.');
    if (clean.length > kMaxPlaylistName) return Future.value('Keep the name under $kMaxPlaylistName characters.');
    return _apply(
      (l) => l.copyWith(playlists: [for (final p in l.playlists) p.id == id ? p.copyWith(name: clean) : p]),
      () => sb.from('playlists').update({'name': clean}).eq('id', id),
      "That didn't save. Try again in a moment.",
    );
  }

  Future<String?> delete(String id) => _apply(
    (l) => l.copyWith(
      playlists: [
        for (final p in l.playlists)
          if (p.id != id) p,
      ],
    ),
    () => sb.from('playlists').delete().eq('id', id),
    "That didn't save. Try again in a moment.",
  );

  /// Adds the song to the end of the playlist. Adding one that is already there does nothing.
  Future<String?> add(String id, Song s) {
    final key = songKey(s.side);
    final list = state.playlist(id);
    if (list == null) return Future.value('That playlist is gone.');
    if (!s.savable || key == null) return Future.value("This one can't be saved.");
    if (list.has(s)) return Future.value(null);
    if (list.songs.length >= kMaxPlaylistSongs) {
      return Future.value('${list.name} has $kMaxPlaylistSongs songs, the most one playlist holds.');
    }
    if (state.playlists.fold<int>(0, (n, p) => n + p.songs.length) >= kMaxPlaylistSongsTotal) {
      return Future.value('Your playlists hold up to 2,000 songs in all. Remove some to add more.');
    }
    return _apply(
      (l) => l.copyWith(
        playlists: [
          for (final p in l.playlists) p.id == id ? p.copyWith(songs: [...p.songs, Song(s.side)]) : p,
        ],
      ),
      () => sb.from('playlist_tracks').insert({'playlist_id': id, 'key': key, 'track': s.side.toJson()}),
      '${list.name} has $kMaxPlaylistSongs songs, the most one playlist holds.',
    );
  }

  Future<String?> remove(String id, Song s) {
    final key = songKey(s.side);
    return _apply(
      (l) => l.copyWith(
        playlists: [
          for (final p in l.playlists)
            p.id == id
                ? p.copyWith(
                    songs: [
                      for (final x in p.songs)
                        if (songKey(x.side) != key) x,
                    ],
                  )
                : p,
        ],
      ),
      () => sb.from('playlist_tracks').delete().eq('playlist_id', id).eq('key', key ?? ''),
      "That didn't save. Try again in a moment.",
    );
  }
}
