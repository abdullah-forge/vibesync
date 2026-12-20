/// The only outside links a battle may carry: artwork from Apple, Audius or Jamendo, Apple's
/// 30 second previews, and full songs from Audius or Jamendo (built from their ids, never stored
/// as links). Keep in step with valid_side() in supabase/schema.sql.
final _appleArt = RegExp(r'^https://is[0-9]-ssl\.mzstatic\.com/[A-Za-z0-9/._%+-]+$');
final _applePreview = RegExp(r'^https://audio-ssl\.itunes\.apple\.com/[A-Za-z0-9/._%+-]+$');

String? appleArtOrNull(Object? v) =>
    v is String && v.length <= 400 && _appleArt.hasMatch(v) ? v : null;

String? applePreviewOrNull(Object? v) =>
    v is String && v.length <= 400 && _applePreview.hasMatch(v) ? v : null;

/// Apple artwork at a given size. Their URLs end in "100x100bb.jpg"; any square size works.
String appleArtAt(String url, int px) => url.replaceFirst(RegExp(r'\d+x\d+bb'), '${px}x${px}bb');

final _audiusArt = RegExp(r'^https://creatornode\.audius\.co/content/[A-Za-z0-9]+/(150x150|480x480|1000x1000)\.jpg$');
final _jamendoArt = RegExp(r'^https://usercontent\.jamendo\.com/\?[A-Za-z0-9=&._%-]+$');
final _sourceId = RegExp(r'^[A-Za-z0-9]{1,24}$');

/// Cover art from any of the three music sources we use, or null.
String? coverArtOrNull(Object? v) {
  if (v is! String || v.length > 400) return null;
  if (_appleArt.hasMatch(v) || _audiusArt.hasMatch(v) || _jamendoArt.hasMatch(v)) return v;
  return null;
}

/// Audius covers are content-addressed, so one gateway serves all of them.
String audiusArtUrl(String cid, [int px = 480]) {
  final size = px <= 150 ? 150 : (px <= 480 ? 480 : 1000);
  return 'https://creatornode.audius.co/content/$cid/${size}x$size.jpg';
}

/// A cover URL at about [px] pixels, for whichever source it came from.
String coverAt(String url, int px) {
  if (_appleArt.hasMatch(url)) return appleArtAt(url, px >= 400 ? 600 : 300);
  if (_audiusArt.hasMatch(url)) return url.replaceFirst(RegExp(r'\d+x\d+\.jpg$'), px <= 150 ? '150x150.jpg' : '480x480.jpg');
  return url;
}

/// Where a full-length free song plays from. [src] is 'audius' or 'jamendo'.
String? fullSongUrl(String? src, String? id) {
  if (id == null || !_sourceId.hasMatch(id)) return null;
  return switch (src) {
    'audius' => 'https://api.audius.co/v1/tracks/$id/stream?app_name=VibeSync',
    'jamendo' => 'https://prod-1.storage.jamendo.com/?trackid=$id&format=mp32',
    _ => null,
  };
}

final _audiusStream = RegExp(r'^https://api\.audius\.co/v1/tracks/([A-Za-z0-9]{1,24})/stream\?app_name=VibeSync$');
final _jamendoStream = RegExp(r'^https://prod-1\.storage\.jamendo\.com/\?trackid=([A-Za-z0-9]{1,24})&format=mp32$');

/// Extracts `(src, sid)` from a full-song URL built by [fullSongUrl], or null.
({String src, String sid})? fullSourceFromUrl(String url) {
  if (_audiusStream.firstMatch(url) case final m?) return (src: 'audius', sid: m.group(1)!);
  if (_jamendoStream.firstMatch(url) case final m?) return (src: 'jamendo', sid: m.group(1)!);
  return null;
}

bool validSourceId(Object? v) => v is String && _sourceId.hasMatch(v);
