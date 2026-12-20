import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../ui/cover_art.dart';
import 'links.dart';
import 'models.dart';

/// A song or an album from Apple's free search (no key, no account). Pakistan's store is
/// searched first, so local music (Coke Studio, Atif Aslam, Talha Anjum) comes up.
@immutable
class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.isAlbum,
    this.art,
    this.preview,
    this.year,
    this.seconds,
  });

  final int id;
  final String title, artist;
  final bool isAlbum;
  final String? art; // Apple artwork, already sized for covers
  final String? preview; // 30 seconds, songs only; albums look theirs up on demand
  final int? year;
  final int? seconds; // songs only: how long the whole song is, to tell a full upload from a partial one

  static Track? fromJson(Map<String, dynamic> j, {required bool album}) {
    final id = (album ? j['collectionId'] : j['trackId']) as num?;
    final title = (album ? j['collectionName'] : j['trackName']) as String?;
    final artist = j['artistName'] as String?;
    if (id == null || title == null || artist == null) return null;
    final art100 = appleArtOrNull(j['artworkUrl100']);
    final date = j['releaseDate'] as String?;
    final ms = (j['trackTimeMillis'] as num?)?.toInt();
    return Track(
      id: id.toInt(),
      title: title,
      artist: artist,
      isAlbum: album,
      art: art100 == null ? null : appleArtAt(art100, 600),
      preview: album ? null : applePreviewOrNull(j['previewUrl']),
      year: date == null || date.length < 4 ? null : int.tryParse(date.substring(0, 4)),
      seconds: album || ms == null || ms <= 0 ? null : ms ~/ 1000,
    );
  }

  /// One side of a battle. Names are cut to what the database accepts.
  Side toSide({String? preview}) {
    final look = ArtSpec.fromId('apple-$id');
    return Side(
      _cut(title),
      _cut(artist),
      ArtSpec(look.style, look.pal, look.seed, null, art),
      preview: preview ?? this.preview,
      itunes: id,
    );
  }

  static String _cut(String s) => s.length <= 80 ? s : '${s.substring(0, 79)}…';
}

Uri _apple(String path, Map<String, String> q) => Uri.https('itunes.apple.com', path, q);

Future<List<Map<String, dynamic>>> _get(Uri uri) async {
  final r = await http.get(uri).timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) throw http.ClientException('Search failed (${r.statusCode})', uri);
  final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  return [for (final x in (d['results'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
}

/// Songs or albums matching [q]. Needs at least 2 letters.
Future<List<Track>> searchMusic(String q, {required bool albums}) async {
  final term = q.trim();
  if (term.length < 2) return const [];
  final rows = await _get(_apple('/search', {
    'term': term,
    'entity': albums ? 'album' : 'song',
    'limit': '25',
    'country': 'PK',
  }));
  final seen = <String>{};
  return [
    for (final r in rows)
      if (Track.fromJson(r, album: albums) case final t?)
        if (t.art != null && (albums || t.preview != null) && seen.add('${t.title}|${t.artist}'.toLowerCase())) t,
  ];
}

/// A 30 second preview for an album: its title track if it has one, otherwise its first song.
/// Some albums list no songs in Pakistan's store, so the US store is the fallback.
Future<String?> albumPreview(Track album) async {
  for (final country in const ['PK', 'US']) {
    try {
      final rows = await _get(_apple('/lookup', {
        'id': '${album.id}',
        'entity': 'song',
        'limit': '20',
        'country': country,
      }));
      final songs = [
        for (final r in rows)
          if (r['wrapperType'] == 'track' && applePreviewOrNull(r['previewUrl']) != null) r,
      ];
      if (songs.isEmpty) continue;
      final named = songs.where((r) => (r['trackName'] as String? ?? '').toLowerCase() == album.title.toLowerCase());
      return (named.isNotEmpty ? named.first : songs.first)['previewUrl'] as String;
    } catch (_) {
      // try the next store
    }
  }
  return null;
}

/// Search results for the screen, cached while the screen shows them.
final musicSearchProvider =
    FutureProvider.autoDispose.family<List<Track>, ({String q, bool albums})>((ref, k) {
  return searchMusic(k.q, albums: k.albums);
});
