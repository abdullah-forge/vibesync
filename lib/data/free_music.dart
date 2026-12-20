import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../ui/cover_art.dart';
import 'links.dart';
import 'models.dart';

/// Full-length music that is free to stream in an app:
/// - Audius: an open streaming network; artists upload their own songs. Works on phones and the web.
/// - Jamendo: Creative Commons music from independent artists. Needs a free client id
///   (JAMENDO_CLIENT_ID), and its API refuses browser calls, so it is on for the phone app only.
/// - Internet Archive: music its uploaders released under Creative Commons (see archive_music.dart).
///   Listen only: its file names are not ids the database could rebuild a link from.
enum FreeSource { audius, jamendo, archive }

const _jamendoClientId = String.fromEnvironment('JAMENDO_CLIENT_ID');

bool get jamendoOn => _jamendoClientId.isNotEmpty && !kIsWeb;

@immutable
class FreeTrack {
  const FreeTrack({
    required this.source,
    required this.id,
    required this.title,
    required this.artist,
    required this.seconds,
    this.art,
    this.verified = false,
    this.license,
    this.url,
    this.pageUrl,
  });

  final FreeSource source;
  final String id, title, artist;
  final int seconds;
  final String? art; // cover URL
  final bool verified; // Audius checked this artist
  final String? license; // Jamendo, Internet Archive: the Creative Commons licence link to credit
  final String? url; // Internet Archive: the file to stream
  final String? pageUrl; // Internet Archive: the item's page, where the credit and licence are

  String get streamUrl => url ?? fullSongUrl(source.name, id)!;

  String get sourceLabel => switch (source) {
        FreeSource.audius => 'Audius',
        FreeSource.jamendo => 'Jamendo',
        FreeSource.archive => 'Archive',
      };

  /// "CC BY 4.0", for the credit line under the song.
  String? get licenseLabel => ccLabel(license);

  /// Audius and Jamendo songs are known to the database, so they can be liked, put in a playlist
  /// or battled. Internet Archive songs are listen only.
  bool get savable => source != FreeSource.archive;

  /// A battle side that plays this full song.
  Side toSide() {
    final look = ArtSpec.fromId('${source.name}-$id');
    final art = ArtSpec(look.style, look.pal, look.seed, null, this.art);
    return savable ? Side(_cut(title), _cut(artist), art, src: source.name, sid: id) : Side(_cut(title), _cut(artist), art);
  }

  static String _cut(String s) => s.length <= 80 ? s : '${s.substring(0, 79)}…';
}

final _ccUrl = RegExp(
  r'^https?://creativecommons\.org/(licenses|publicdomain)/([a-z-]+)(?:/(\d\.\d))?(?:/[a-z]{2,3})?/?$',
);

/// "CC BY-SA 3.0", "CC0" or "Public domain" for a Creative Commons link, or null for anything else.
String? ccLabel(String? url) {
  final m = url == null ? null : _ccUrl.firstMatch(url.trim());
  if (m == null) return null;
  final type = m.group(2)!, version = m.group(3);
  if (m.group(1) == 'publicdomain') {
    return switch (type) { 'zero' => 'CC0', 'mark' => 'Public domain', _ => null };
  }
  if (type == 'publicdomain') return 'Public domain';
  if (!const {'by', 'by-sa', 'by-nd', 'by-nc', 'by-nc-sa', 'by-nc-nd', 'by-nd-nc'}.contains(type)) return null;
  return 'CC ${type.toUpperCase()}${version == null ? '' : ' $version'}';
}

/// Whether the licence forbids commercial use. The app is free, but it asks for coffee money.
bool ccNonCommercial(String? url) {
  final m = url == null ? null : _ccUrl.firstMatch(url.trim());
  return m != null && m.group(2)!.split('-').contains('nc');
}

/// "Talha Anjum - Desperation | Prod. by UMAIR (Official Audio)" by Talha Anjum becomes "Desperation".
@visibleForTesting
String cleanTitle(String raw, String uploader) {
  var t = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  final lead = '${uploader.toLowerCase()} - ';
  if (t.toLowerCase().startsWith(lead)) t = t.substring(lead.length);
  t = t.split(' | ').first;
  t = t.replaceAll(
      RegExp(r'\s*[\(\[](official|lyric|lyrics|audio|video|visualizer|prod\.?)[^\)\]]*[\)\]]', caseSensitive: false), '');
  t = t.trim();
  return t.isEmpty ? raw.trim() : t;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

// ---------------------------------------------------------------- Audius

Uri _audius(String path, Map<String, String> q) =>
    Uri.https('api.audius.co', path, {...q, 'app_name': 'VibeSync'});

Future<List<Map<String, dynamic>>> _getList(Uri uri, String key) async {
  final r = await http.get(uri).timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) throw http.ClientException('Music search failed (${r.statusCode})', uri);
  final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  return [for (final x in (d[key] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
}

/// One Audius track, or null for anything that cannot be played for free in full.
@visibleForTesting
FreeTrack? audiusTrack(Map<String, dynamic> t) {
  final id = t['id'];
  final user = t['user'];
  if (id is! String || !validSourceId(id) || user is! Map) return null;
  if (t['is_streamable'] == false || t['is_stream_gated'] == true || t['is_unlisted'] == true || t['is_delete'] == true) {
    return null;
  }
  final seconds = (t['duration'] as num?)?.toInt() ?? 0;
  if (seconds < 30) return null;
  final name = (user['name'] as String?)?.trim() ?? '';
  if (name.isEmpty) return null;
  final art480 = ((t['artwork'] as Map?)?['480x480']) as String?;
  final cid = art480 == null ? null : RegExp(r'/content/([A-Za-z0-9]+)/').firstMatch(art480)?.group(1);
  return FreeTrack(
    source: FreeSource.audius,
    id: id,
    title: cleanTitle((t['title'] as String?) ?? '', name),
    artist: name,
    seconds: seconds,
    art: cid == null ? null : audiusArtUrl(cid),
    verified: user['is_verified'] == true,
  );
}

Future<List<FreeTrack>> audiusSearch(String q) async {
  final term = q.trim();
  if (term.length < 2) return const [];
  final rows = await _getList(_audius('/v1/tracks/search', {'query': term, 'limit': '20'}), 'data');
  return dedupeTracks([for (final r in rows) ?audiusTrack(r)]);
}

/// The same song uploaded again under the same name shows once: the first (most relevant) wins.
@visibleForTesting
List<FreeTrack> dedupeTracks(List<FreeTrack> tracks) {
  final seen = <String>{};
  return [
    for (final t in tracks)
      if (seen.add('${_norm(t.title)}|${_norm(t.artist)}')) t,
  ];
}

Future<List<FreeTrack>> audiusTrending() async {
  final rows = await _getList(_audius('/v1/tracks/trending', {'time': 'week', 'limit': '20'}), 'data');
  return [for (final r in rows) ?audiusTrack(r)];
}

/// The artist's own full upload of a song found on Apple, if they put it on Audius.
/// Only an upload by an account with the artist's name counts, never somebody else's copy.
Future<FreeTrack?> findFullSong(String title, String artist) async {
  final lead = artist.split(RegExp(r'\s*(,|&| x | feat\.?| ft\.?)\s*', caseSensitive: false)).first;
  final want = _norm(lead);
  final song = _norm(cleanTitle(title, lead));
  if (want.length < 3 || song.length < 2) return null;
  try {
    final found = await audiusSearch('$title $lead');
    for (final t in found) {
      if (_norm(t.artist) == want && _norm(t.title).startsWith(song)) return t;
    }
  } catch (_) {
    // No full song is fine: the preview still plays.
  }
  return null;
}

// ---------------------------------------------------------------- Jamendo

/// One Jamendo track, or null when the row is incomplete.
@visibleForTesting
FreeTrack? jamendoTrack(Map<String, dynamic> t) {
  final id = '${t['id'] ?? ''}';
  final name = (t['name'] as String?)?.trim() ?? '';
  final artist = (t['artist_name'] as String?)?.trim() ?? '';
  if (!validSourceId(id) || name.isEmpty || artist.isEmpty) return null;
  return FreeTrack(
    source: FreeSource.jamendo,
    id: id,
    title: name,
    artist: artist,
    seconds: (t['duration'] as num?)?.toInt() ?? 0,
    art: coverArtOrNull(t['image']),
    license: t['license_ccurl'] as String?,
  );
}

Future<List<FreeTrack>> _jamendo(Map<String, String> q) async {
  if (!jamendoOn) return const [];
  final rows = await _getList(
    Uri.https('api.jamendo.com', '/v3.0/tracks/', {
      'client_id': _jamendoClientId,
      'format': 'json',
      'limit': '20',
      'audioformat': 'mp32',
      ...q,
    }),
    'results',
  );
  return [for (final r in rows) ?jamendoTrack(r)];
}

Future<List<FreeTrack>> jamendoSearch(String q) =>
    q.trim().length < 2 ? Future.value(const []) : _jamendo({'search': q.trim()});

Future<List<FreeTrack>> jamendoPopular() => _jamendo({'order': 'popularity_week'});

// ---------------------------------------------------------------- providers

final audiusSearchProvider = FutureProvider.autoDispose.family<List<FreeTrack>, String>((ref, q) => audiusSearch(q));

/// This week's most played full songs on Audius. Kept for the whole session.
final audiusTrendingProvider = FutureProvider<List<FreeTrack>>((ref) => audiusTrending());

final jamendoSearchProvider = FutureProvider.autoDispose.family<List<FreeTrack>, String>((ref, q) => jamendoSearch(q));

final jamendoPopularProvider = FutureProvider<List<FreeTrack>>((ref) => jamendoPopular());
