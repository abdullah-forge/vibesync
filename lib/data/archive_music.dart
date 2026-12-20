import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'free_music.dart';
import 'player.dart';

/// Music on the Internet Archive that its uploaders released under a Creative Commons licence,
/// found by search. Only works we may play and must credit: no licence means no row, and the
/// "non-commercial" licences are left out because the app asks for coffee money.
///
/// Listen only: file names are not ids the database could rebuild a link from, so these songs
/// cannot be liked, put in a playlist or battled. Every failure here ends as "no results".
/// Set ARCHIVE_OFF=true in env.json to switch the source off without a new build of the code.
const _archiveOff = bool.fromEnvironment('ARCHIVE_OFF');

bool get archiveOn => !_archiveOff;

final _archiveId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$');

/// What plays for [FreeTrack]: Audius and Jamendo songs as battle sides, Internet Archive songs
/// by their own link, with the credit that goes with them.
extension FreeTrackSong on FreeTrack {
  Song toSong() => savable
      ? Song(toSide())
      : Song(
          toSide(),
          url: streamUrl,
          fullLength: true,
          credit: '$artist · ${licenseLabel ?? 'Creative Commons'} · Internet Archive',
        );
}

const _operators = {'and', 'or', 'not'};

/// The search the Internet Archive runs for [raw]: the words typed, music collections only
/// (not audiobooks or podcasts), openly licensed. Null when there is nothing to look for.
@visibleForTesting
String? archiveQuery(String raw) {
  final words = [
    for (final w in raw.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)))
      if (w.length > 1 && !_operators.contains(w)) w,
  ].take(6).toList();
  if (words.isEmpty) return null;
  return '(${words.join(' AND ')}) AND mediatype:audio AND licenseurl:(*creativecommons*) '
      'AND -licenseurl:(*-nc*) AND (collection:netlabels OR collection:audio_music OR collection:freemusicarchive) '
      'AND -collection:(librivoxaudio OR audio_bookspoetry OR podcasts)';
}

const _mp3Rank = {
  '128Kbps MP3': 0,
  'VBR MP3': 1,
  '192Kbps MP3': 2,
  '256Kbps MP3': 3,
  '320Kbps MP3': 4,
  'MP3': 5,
  '64Kbps MP3': 20,
};

/// The file to play from an item's file list: the first track, as a 128 kbps (or best other) MP3.
@visibleForTesting
Map<String, dynamic>? pickArchiveFile(List<Map<String, dynamic>> files) {
  final c = <({Map<String, dynamic> file, int rank, int track})>[];
  for (final f in files) {
    final name = f['name'], format = f['format'];
    if (name is! String || format is! String || !name.toLowerCase().endsWith('.mp3')) continue;
    final rank = _mp3Rank[format] ?? (format.toLowerCase().contains('mp3') ? 9 : null);
    if (rank == null) continue;
    final track = int.tryParse(RegExp(r'^\d+').stringMatch('${f['track'] ?? ''}') ?? '') ?? 9999;
    c.add((file: f, rank: rank, track: track));
  }
  if (c.isEmpty) return null;
  c.sort((a, b) {
    final t = a.track.compareTo(b.track);
    if (t != 0) return t;
    final r = a.rank.compareTo(b.rank);
    return r != 0 ? r : (a.file['name'] as String).compareTo(b.file['name'] as String);
  });
  return c.first.file;
}

String? _text(Object? v) {
  final parts = switch (v) {
    String s => [s],
    List l => [for (final x in l) if (x is String) x],
    _ => const <String>[],
  };
  final t = parts.map((p) => p.trim()).where((p) => p.isNotEmpty).take(2).join(', ');
  return t.isEmpty ? null : t;
}

/// "2583.31" or "3:12" as whole seconds.
int? _seconds(Object? v) {
  final s = '$v'.trim();
  if (s.contains(':')) {
    final parts = s.split(':').map(int.tryParse).toList();
    return parts.any((p) => p == null) ? null : parts.fold<int>(0, (a, p) => a * 60 + p!);
  }
  return double.tryParse(s)?.round();
}

/// One playable, creditable track from an Internet Archive search hit [doc] and its chosen [file],
/// or null when we cannot play it freely or cannot credit it.
@visibleForTesting
FreeTrack? archiveTrack(Map<String, dynamic> doc, Map<String, dynamic>? file) {
  final id = doc['identifier'], license = doc['licenseurl'];
  if (file == null || id is! String || !_archiveId.hasMatch(id) || license is! String) return null;
  if (ccLabel(license) == null || ccNonCommercial(license)) return null;
  final artist = _text(file['creator']) ?? _text(doc['creator']);
  final name = file['name'];
  final seconds = _seconds(file['length']) ?? 0;
  if (artist == null || name is! String || seconds < 30) return null;
  final parts = name.split('/');
  if (parts.any((p) => p.isEmpty || p == '.' || p == '..')) return null;
  final title = (_text(file['title']) ?? _text(doc['title']) ?? '').replaceFirst(RegExp(r'^\s*\d{1,3}\s*[-.:)]\s*'), '').trim();
  if (title.isEmpty) return null;
  return FreeTrack(
    source: FreeSource.archive,
    id: id,
    title: title,
    artist: artist,
    seconds: seconds,
    art: 'https://archive.org/services/img/$id',
    license: license,
    url: Uri(scheme: 'https', host: 'archive.org', pathSegments: ['download', id, ...parts]).toString(),
    pageUrl: 'https://archive.org/details/$id',
  );
}

Future<FreeTrack?> _trackFor(http.Client c, Map<String, dynamic> doc) async {
  final id = doc['identifier'], license = '${doc['licenseurl']}';
  // Skip the second request for what we would drop anyway.
  if (id is! String || !_archiveId.hasMatch(id) || ccLabel(license) == null || ccNonCommercial(license)) return null;
  try {
    final r = await c.get(Uri.https('archive.org', '/metadata/$id/files')).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return null;
    final result = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['result'];
    if (result is! List) return null;
    return archiveTrack(doc, pickArchiveFile([for (final f in result) if (f is Map) Map<String, dynamic>.from(f)]));
  } catch (_) {
    return null;
  }
}

/// Up to ten tracks for [q], most downloaded first. Never throws: any failure is "no results".
Future<List<FreeTrack>> archiveSearch(String q, {http.Client? client}) async {
  final query = archiveOn ? archiveQuery(q) : null;
  if (query == null) return const [];
  final c = client ?? http.Client();
  try {
    final r = await c.get(Uri.https('archive.org', '/advancedsearch.php', {
      'q': query,
      'rows': '10',
      'output': 'json',
      'sort[]': 'downloads desc',
      'fl[]': ['identifier', 'title', 'creator', 'licenseurl'],
    })).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return const [];
    final response = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['response'];
    final docs = response is Map ? response['docs'] : null;
    if (docs is! List) return const [];
    final found = await Future.wait([
      for (final d in docs.whereType<Map>().take(10)) _trackFor(c, Map<String, dynamic>.from(d)),
    ]);
    return [for (final t in found) ?t];
  } catch (_) {
    return const [];
  } finally {
    if (client == null) c.close();
  }
}

final archiveSearchProvider = FutureProvider.autoDispose.family<List<FreeTrack>, String>((ref, q) => archiveSearch(q));
