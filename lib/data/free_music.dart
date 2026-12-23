import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../ui/cover_art.dart';
import 'links.dart';
import 'models.dart';

/// Full-length music that is free to stream in an app:
/// - Audius: an open streaming network; artists upload their own songs. Works on phones and the web.
/// - Jamendo: Creative Commons music from independent artists. Needs a free client id
///   (JAMENDO_CLIENT_ID). Works on phones and the web. Its API terms allow non-commercial use only,
///   so it switches itself off once a way to pay is configured (see [jamendoOn]).
/// - Internet Archive: music its uploaders released under Creative Commons (see archive_music.dart).
///   Listen only: its file names are not ids the database could rebuild a link from.
enum FreeSource { audius, jamendo, archive }

const _jamendoClientId = String.fromEnvironment('JAMENDO_CLIENT_ID');

/// Jamendo's terms count any money an app takes (donations included) as commercial use, which
/// needs a licence from them. So the source runs only with a client id and while no coffee
/// payment details are set. Add DONATE_* to env.json and it goes off by itself.
@visibleForTesting
bool jamendoEnabled({required String clientId, required bool donationsConfigured}) =>
    clientId.isNotEmpty && !donationsConfigured;

bool get jamendoOn => jamendoEnabled(clientId: _jamendoClientId, donationsConfigured: Config.donateConfigured);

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
  final String? pageUrl; // Internet Archive, Jamendo: the track's own page, which the credit links to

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

const _stopWords = {'the', 'a', 'an', 'of', 'and', 'in', 'to', 'on', 'by', 'x', 'feat', 'ft'};
const _skipWords = {
  'remix', 'cover', 'slowed', 'reverb', 'nightcore', 'karaoke',
  'instrumental', 'mashup', 'flip', 'bootleg', 'lofi', '8d',
  'teaser', 'preview', 'beat', 'beats', 'spedup', 'speedup',
  // "Mash-Up" splits into two words; "The Weeknd vs A-Ha" is two songs; the rest are not the studio song.
  'mash', 'vs', 'versus', 'medley', 'tribute', 'live', 'acoustic', 'mix',
  // Real hit: "Rezz x The Weeknd - Someone Else x Blinding Lights (Edit)".
  'edit', 'rework', 'rmx', 'remake',
  // Real hit: "You Belong With Me (From The Eras Tour)" is a live recording, 14 seconds longer.
  'tour', 'concert',
};
const _skipPhrases = ['sped up', 'type beat'];

// A bracket that only labels the release: "(feat. X)", "(Deluxe)", and any "(... Version)" such as
// "(Taylor's Version)" or "(Radio Version)", which would otherwise leave extra words in the song's name.
final _extraTitleTag = RegExp(
  r'\s*[\(\[](?:(?:feat\.?|ft\.?|from\b|single|remaster|deluxe|bonus|version|edit|mp3)|[^\)\]]*\bversion\b)[^\)\]]*[\)\]]',
  caseSensitive: false,
);

String _stripTitle(String title, String lead) =>
    cleanTitle(title, lead).replaceAll(_extraTitleTag, '').trim();

List<String> _words(String s) => s
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.isNotEmpty)
    .toList();

Set<String> _keyWords(String s) {
  final all = _words(s);
  final main = all.where((w) => w.length > 1 && !_stopWords.contains(w)).toSet();
  return main.isNotEmpty ? main : all.toSet();
}

final _fullSongCache = <String, FreeTrack?>{};

String _cacheKey(String title, String artist) => '${_norm(title)}|${_norm(artist)}';

/// A cached full song match from an earlier lookup, if any.
FreeTrack? cachedFullSong(String title, String artist) => _fullSongCache[_cacheKey(title, artist)];

/// Words a re-upload adds to a title without changing the song.
const _noiseWords = {
  'official', 'audio', 'video', 'lyrics', 'lyric', 'hd', 'hq', 'full', 'song', 'music', 'mp3', 'kbps',
  'version', 'remastered', 'remaster', 'explicit', 'clean', 'single', 'album',
};
final _bitrateWord = RegExp(r'^(\d{3}k?(bps)?|\d{5,})$'); // 128, 320k, or a long id some rips end with

/// Whether an upload [seconds] long can be the whole song when Apple says it lasts [real] seconds:
/// within [slack] of it (a longer intro, a fade), so never a snippet, a partial upload or an extended mix.
bool _lengthFits(int seconds, int? real, {double slack = 0.06, int atLeast = 12}) {
  if (real == null || real <= 0) return true;
  final scaled = (real * slack).round();
  return (seconds - real).abs() <= (scaled < atLeast ? atLeast : scaled);
}

/// Picks the best full-length Audius match for [title] by [artist], whose real length Apple gives as
/// [seconds]. Prefers the artist's own upload; falls back to full-length community uploads matching both
/// song title and artist, of about the right length and without much else in the title, while skipping
/// remixes, covers and beats.
@visibleForTesting
FreeTrack? pickFullSongMatch(List<FreeTrack> found, String title, String artist, {int? seconds}) {
  final lead = artist.split(RegExp(r'\s*(,|&| x | feat\.?| ft\.?)\s*', caseSensitive: false)).first;
  final want = _norm(lead);
  final cleaned = _stripTitle(title, lead);
  final song = _norm(cleaned);
  if (want.length < 3 || song.length < 2) return null;

  for (final t in found) {
    if (_norm(t.artist) == want &&
        _norm(t.title).startsWith(song) &&
        t.seconds >= 60 &&
        _lengthFits(t.seconds, seconds, slack: 0.25, atLeast: 20)) {
      return t;
    }
  }

  final wantTokens = _keyWords(lead);
  final songTokens = _keyWords(cleaned);
  if (wantTokens.isEmpty || songTokens.isEmpty) return null;
  final reqLower = title.toLowerCase();
  final reqWords = _words(title).toSet();
  final known = {..._words(cleaned), ..._words(artist), ..._stopWords, ..._noiseWords};

  FreeTrack? best;
  var bestScore = -1;
  for (final t in found) {
    if (t.seconds < 60 || !_lengthFits(t.seconds, seconds)) continue;
    final candLower = t.title.toLowerCase();
    final candTitleWords = _words(t.title).toSet();
    if (_skipWords.any((w) => candTitleWords.contains(w) && !reqWords.contains(w))) continue;
    if (_skipPhrases.any((p) => candLower.contains(p) && !reqLower.contains(p))) continue;
    // A title with many words the song does not have is another song, a mix or somebody's own take
    // ("Queen Bohemian Rhapsody ... (Bateria) & ...", "STAY WITH MY TRAGEDIES (Kid Laroi x ...)").
    if (candTitleWords.where((w) => !known.contains(w) && !_bitrateWord.hasMatch(w)).length > 4) continue;

    final hay = {...candTitleWords, ..._words(t.artist)};
    if (!songTokens.every(hay.contains) || !wantTokens.every(hay.contains)) continue;

    var score = 0;
    if (t.verified) score += 4;
    if (_norm(t.title).startsWith(song)) score += 3;
    if (t.seconds >= 120 && t.seconds <= 480) score += 2;
    if (score > bestScore) {
      best = t;
      bestScore = score;
    }
  }
  return best;
}

/// Whether the server holding [url] sends anything. Some Audius uploads sit on servers that take the request
/// and never answer; swapping such a file in would turn a playing clip into silence.
Future<bool> _answers(String url) async {
  final client = http.Client();
  try {
    final req = http.Request('GET', Uri.parse(url))..headers['Range'] = 'bytes=0-1';
    return (await client.send(req).timeout(const Duration(seconds: 5))).statusCode < 400;
  } catch (_) {
    return false;
  } finally {
    client.close();
  }
}

/// Finds a full-length upload of a song on Audius, preferring the artist's own upload. [seconds] is the
/// song's real length (Apple's `trackTimeMillis`): an upload that is much shorter or longer is not it.
Future<FreeTrack?> findFullSong(String title, String artist, {int? seconds}) async {
  final key = _cacheKey(title, artist);
  if (_fullSongCache.containsKey(key)) return _fullSongCache[key];

  final lead = artist.split(RegExp(r'\s*(,|&| x | feat\.?| ft\.?)\s*', caseSensitive: false)).first;
  final cleaned = _stripTitle(title, lead);
  if (_norm(lead).length < 3 || _norm(cleaned).length < 2) return null;
  try {
    final found = [...await audiusSearch('$cleaned $lead')];
    // One at a time and three at most: Audius turns away bursts of requests.
    for (var i = 0; i < 3; i++) {
      final match = pickFullSongMatch(found, title, artist, seconds: seconds);
      if (match == null) {
        if (i == 0) _fullSongCache[key] = null;
        return null;
      }
      if (await _answers(match.streamUrl)) return _fullSongCache[key] = match;
      found.remove(match);
    }
    return null; // not remembered: the servers may be back on the next tap
  } catch (_) {
    // No full song is fine: the preview still plays.
    return null;
  }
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
    pageUrl: 'https://www.jamendo.com/track/$id', // Jamendo's terms ask for a link from every song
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
