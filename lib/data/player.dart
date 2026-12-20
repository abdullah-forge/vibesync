import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../ui/cover_art.dart';
import 'links.dart';
import 'local_store.dart';
import 'models.dart';

/// One song the player can play: a battle side (the shape the database already checks, so it
/// can be liked or put in a playlist) and the address actually streamed.
@immutable
class Song {
  Song(this.side, {String? url, this.credit, this.fullLength = false}) : url = url ?? side.playUrl ?? '';

  /// A song known only by its address and labels (a preview in a list, say).
  factory Song.loose(String url, {String title = '', String artist = '', ArtSpec? art}) =>
      Song(Side(title, artist, art ?? ArtSpec.fromId(url), preview: applePreviewOrNull(url)), url: url);

  final Side side;
  final String url;

  /// Who made it and under which licence, for songs that must be credited (Internet Archive).
  final String? credit;

  /// A whole song from a source the database does not know, so [side] has no link for it.
  final bool fullLength;

  String get title => side.name;
  String get artist => side.sub;
  ArtSpec get art => side.art;

  /// A whole song, not Apple's 30 second preview.
  bool get full => fullLength || (side.fullUrl != null && url == side.fullUrl);

  /// Whether it can be saved: only songs the database would accept.
  bool get savable => side.playUrl != null && side.playUrl == url;

  MediaItem get _media => MediaItem(
        id: url,
        title: title.isEmpty ? 'VibeSync' : title,
        artist: artist.isEmpty ? null : artist,
        album: full ? null : '30 second preview',
        artUri: art.imageAt(600) == null ? null : Uri.tryParse(art.imageAt(600)!),
      );

  Map<String, dynamic> toJson() => {'side': side.toJson(), 'url': url};

  static Song? fromJson(Object? j) {
    if (j is! Map) return null;
    final side = j['side'];
    final url = j['url'];
    if (side is! Map<String, dynamic> || url is! String) return null;
    final s = Side.fromJson(side);
    // Only addresses the side itself vouches for are played back after a restart.
    if (url != s.playUrl) return null;
    return Song(s, url: url);
  }

  @override
  bool operator ==(Object other) => other is Song && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

enum Repeat { off, all, one }

/// What is playing: the queue, where in it, and how it plays.
@immutable
class NowPlaying {
  const NowPlaying({
    required this.queue,
    this.index = 0,
    this.paused = false,
    this.shuffle = false,
    this.repeat = Repeat.off,
  });
  final List<Song> queue;
  final int index;
  final bool paused, shuffle;
  final Repeat repeat;

  Song get track => queue[index.clamp(0, queue.length - 1)];
  String get url => track.url;
  String get title => track.title;
  String get artist => track.artist;
  ArtSpec get art => track.art;
  bool get full => track.full;

  NowPlaying copyWith({List<Song>? queue, int? index, bool? paused, bool? shuffle, Repeat? repeat}) => NowPlaying(
        queue: queue ?? this.queue,
        index: index ?? this.index,
        paused: paused ?? this.paused,
        shuffle: shuffle ?? this.shuffle,
        repeat: repeat ?? this.repeat,
      );
}

/// The queue that follows [start] in play order, given the shuffle order when shuffle is on.
List<int> upNextIndices({required int length, required int start, List<int>? order}) {
  final seq = order ?? [for (var i = 0; i < length; i++) i];
  final at = seq.indexOf(start);
  if (at < 0) return const [];
  return seq.sublist(at + 1);
}

const _recentKey = 'player.recent';
const _resumeKey = 'player.resume';
const recentLimit = 20;

/// Puts [t] at the front of the recently played list, without repeats, capped at [recentLimit].
List<Song> pushRecent(List<Song> list, Song t) => [t, ...list.where((x) => x != t)].take(recentLimit).toList();

/// The app's one music player. Plays a queue, keeps going when the app is in the background or
/// the screen is locked, and shows the song on the lock screen and in the notification shade.
final playerProvider = NotifierProvider<MusicPlayer, NowPlaying?>(MusicPlayer.new);

/// The older name, kept so preview buttons and sheets need no change.
final previewPlayerProvider = playerProvider;

/// Songs you played lately, newest first (Home's "Jump back in").
final recentSongsProvider = NotifierProvider<RecentSongs, List<Song>>(RecentSongs.new);

class RecentSongs extends Notifier<List<Song>> {
  @override
  List<Song> build() {
    final raw = ref.read(prefsProvider).getString(_recentKey);
    if (raw == null) return const [];
    try {
      return [for (final j in jsonDecode(raw) as List) ?Song.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  void add(Song t) {
    if (!t.savable) return;
    state = pushRecent(state, t);
    ref.read(prefsProvider).setString(_recentKey, jsonEncode([for (final x in state) x.toJson()]));
  }
}

class MusicPlayer extends Notifier<NowPlaying?> {
  AudioPlayer? _player;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _save;

  @override
  NowPlaying? build() {
    ref.onDispose(() {
      _save?.cancel();
      for (final s in _subs) {
        s.cancel();
      }
      _player?.dispose();
    });
    return null;
  }

  AudioPlayer get _p => _player ??= _make();

  AudioPlayer _make() {
    final p = AudioPlayer();
    _subs.add(p.currentIndexStream.listen((i) {
      final s = state;
      if (s == null || i == null || i >= s.queue.length || i == s.index) return;
      state = s.copyWith(index: i);
      ref.read(recentSongsProvider.notifier).add(s.queue[i]);
      _remember();
    }));
    _subs.add(p.playerStateStream.listen((ps) {
      final s = state;
      if (s == null) return;
      if (ps.processingState == ProcessingState.completed) {
        // A lone preview simply ends; a list rests on its last song, ready to play again.
        if (s.queue.length == 1 && !s.full) {
          state = null;
        } else if (!s.paused) {
          state = s.copyWith(paused: true);
        }
        return;
      }
      if (s.paused == ps.playing) state = s.copyWith(paused: !ps.playing);
    }));
    return p;
  }

  /// How far into the song, for the progress bar.
  Stream<Duration> get positions => _p.positionStream;

  /// The song's length once known (zero until then).
  Duration get duration => _player?.duration ?? Duration.zero;

  /// The song's length as it becomes known.
  Stream<Duration?> get durations => _p.durationStream;

  /// Where in the song we are right now.
  Duration get position => _player?.position ?? Duration.zero;

  /// What plays after the current song, in the order it will play.
  List<Song> get upNext {
    final s = state;
    final p = _player;
    if (s == null) return const [];
    final order = s.shuffle && p != null ? p.effectiveIndices : null;
    return [for (final i in upNextIndices(length: s.queue.length, start: s.index, order: order)) s.queue[i]];
  }

  bool isPlaying(String? url) {
    final s = state;
    return url != null && s != null && s.url == url && !s.paused;
  }

  /// Plays [tracks] from [start], replacing whatever was queued.
  Future<void> playList(List<Song> tracks, {int start = 0, Duration at = Duration.zero}) async {
    final list = tracks.where((t) => t.url.isNotEmpty).toList();
    if (list.isEmpty) return;
    final i = start.clamp(0, list.length - 1);
    final keep = state;
    state = NowPlaying(queue: list, index: i, shuffle: keep?.shuffle ?? false, repeat: keep?.repeat ?? Repeat.off);
    ref.read(recentSongsProvider.notifier).add(list[i]);
    try {
      await _p.setAudioSources(
        [for (final t in list) AudioSource.uri(Uri.parse(t.url), tag: t._media)],
        initialIndex: i,
        initialPosition: at,
      );
      unawaited(_p.play());
      _remember();
    } catch (_) {
      if (identical(state?.queue, list)) state = null;
    }
  }

  /// Plays [url]; on the one already playing, pauses a full song or stops a preview.
  Future<void> toggle(String url, {String title = '', String artist = '', ArtSpec? art, bool full = false}) =>
      toggleSong(Song.loose(url, title: title, artist: artist, art: art));

  /// Plays [t], with [queue] (which holds [t]) lined up after it.
  Future<void> toggleSong(Song t, {List<Song>? queue}) async {
    final now = state;
    if (now != null && now.url == t.url) {
      if (now.paused) return resume();
      return now.full || now.queue.length > 1 ? pause() : stop();
    }
    final q = queue ?? [t];
    final at = q.indexOf(t);
    return at < 0 ? playList([t]) : playList(q, start: at);
  }

  Future<void> pause() async {
    final s = state;
    if (s == null || s.paused) return;
    state = s.copyWith(paused: true);
    _remember();
    try {
      await _player?.pause();
    } catch (_) {}
  }

  Future<void> resume() async {
    final s = state;
    if (s == null || !s.paused) return;
    state = s.copyWith(paused: false);
    final p = _player;
    if (p == null) return;
    try {
      if (p.processingState == ProcessingState.completed) {
        await p.seek(Duration.zero, index: p.effectiveIndices.firstOrNull ?? 0);
      }
      unawaited(p.play());
    } catch (_) {}
  }

  Future<void> seek(Duration to) async {
    try {
      await _player?.seek(to);
    } catch (_) {}
  }

  Future<void> next() async {
    final p = _player;
    if (p == null || !p.hasNext) return;
    try {
      await p.seekToNext();
      if (state?.paused ?? false) await resume();
    } catch (_) {}
  }

  /// Back to the start of the song, or to the one before when we are already near the start.
  Future<void> previous() async {
    final p = _player;
    if (p == null) return;
    try {
      if (p.position > const Duration(seconds: 3) || !p.hasPrevious) {
        await p.seek(Duration.zero);
      } else {
        await p.seekToPrevious();
      }
    } catch (_) {}
  }

  /// Jumps to song [i] of the queue.
  Future<void> jumpTo(int i) async {
    final s = state;
    if (s == null || i < 0 || i >= s.queue.length) return;
    try {
      await _p.seek(Duration.zero, index: i);
      if (s.paused) await resume();
    } catch (_) {}
  }

  Future<void> toggleShuffle() async {
    final s = state;
    if (s == null) return;
    final on = !s.shuffle;
    state = s.copyWith(shuffle: on);
    try {
      if (on) await _p.shuffle();
      await _p.setShuffleModeEnabled(on);
    } catch (_) {}
  }

  /// Off, then the whole queue, then just this song.
  Future<void> cycleRepeat() async {
    final s = state;
    if (s == null) return;
    final r = Repeat.values[(s.repeat.index + 1) % Repeat.values.length];
    state = s.copyWith(repeat: r);
    try {
      await _p.setLoopMode(switch (r) {
        Repeat.off => LoopMode.off,
        Repeat.all => LoopMode.all,
        Repeat.one => LoopMode.one,
      });
    } catch (_) {}
  }

  /// Puts [t] right after the current song.
  Future<void> playNext(Song t) async {
    final s = state;
    if (s == null) return playList([t]);
    final at = s.index + 1;
    state = s.copyWith(queue: [...s.queue]..insert(at, t));
    try {
      await _p.insertAudioSource(at, AudioSource.uri(Uri.parse(t.url), tag: t._media));
    } catch (_) {}
  }

  Future<void> stop() async {
    if (state == null) return;
    state = null;
    ref.read(prefsProvider).remove(_resumeKey);
    try {
      await _player?.stop();
    } catch (_) {}
  }

  // ------------------------------------------------------------- resume after a restart

  /// Saves the queue and the spot, a moment after the latest change.
  void _remember() {
    _save?.cancel();
    _save = Timer(const Duration(seconds: 2), () {
      final s = state;
      if (s == null || !s.track.savable) return;
      final keep = s.queue.where((t) => t.savable).take(100).toList();
      final at = keep.indexOf(s.track);
      if (at < 0) return;
      ref.read(prefsProvider).setString(
            _resumeKey,
            jsonEncode({
              'queue': [for (final t in keep) t.toJson()],
              'index': at,
              'ms': position.inMilliseconds,
            }),
          );
    });
  }

  /// The queue saved last time, for "Continue listening". Null when there is none.
  ({List<Song> queue, int index, Duration at})? get saved {
    final raw = ref.read(prefsProvider).getString(_resumeKey);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final q = [for (final t in j['queue'] as List) ?Song.fromJson(t)];
      if (q.isEmpty) return null;
      final i = ((j['index'] as num?)?.toInt() ?? 0).clamp(0, q.length - 1);
      return (queue: q, index: i, at: Duration(milliseconds: (j['ms'] as num?)?.toInt() ?? 0));
    } catch (_) {
      return null;
    }
  }

  /// Picks up where the last session stopped.
  Future<void> resumeSaved() async {
    final s = saved;
    if (s != null) await playList(s.queue, start: s.index, at: s.at);
  }
}
