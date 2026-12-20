import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../data/player.dart';
import 'bits.dart';
import 'cover_art.dart';
import 'cover_tint.dart';

/// A round play button. Dark with a light arrow for a 30 second preview; accent for a full song.
/// Accent with dancing bars while it plays. Draws nothing when there is no audio.
class PreviewButton extends ConsumerWidget {
  const PreviewButton({
    super.key,
    required this.url,
    this.size = 38,
    this.title = '',
    this.artist = '',
    this.art,
    this.full = false,
    this.song,
    this.queue,
  });
  final String? url;
  final double size;
  final String title, artist;
  final ArtSpec? art;
  final bool full;

  /// The song itself, when known, so it can be liked; [queue] (holding [song]) plays on after it.
  final Song? song;
  final List<Song>? queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = url;
    if (u == null) return const SizedBox.shrink();
    final now = ref.watch(playerProvider);
    final playing = now != null && now.track.matchesUrl(u) && !now.paused;
    final lit = playing || full;
    return Semantics(
      button: true,
      label: playing ? 'Pause' : (full ? 'Play the full song' : 'Play a 30 second preview'),
      child: Pressable(
        haptic: true,
        scale: 0.9,
        onTap: () {
          final player = ref.read(playerProvider.notifier);
          final s = song;
          s != null && s.url == u
              ? player.toggleSong(s, queue: queue)
              : player.toggle(u, title: title, artist: artist, art: art, full: full);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: lit ? C.accent : kDarkInk.withValues(alpha: 0.82),
            shape: BoxShape.circle,
            border: Border.all(color: kLightInk.withValues(alpha: lit ? 0 : 0.5), width: 1.5),
          ),
          child: Center(
            child: playing
                ? EqBars(color: C.onAccent, height: size * 0.38)
                : Icon(Icons.play_arrow_rounded, color: lit ? C.onAccent : kLightInk, size: size * 0.62),
          ),
        ),
      ),
    );
  }
}

/// The play button for one side of a battle: the full song when a free source has it,
/// otherwise Apple's preview.
class SidePlayButton extends StatelessWidget {
  const SidePlayButton({super.key, required this.side, this.size = 38});
  final Side side;
  final double size;

  @override
  Widget build(BuildContext context) => PreviewButton(
        url: side.playUrl,
        size: size,
        title: side.name,
        artist: side.sub,
        art: side.art,
        full: side.fullUrl != null,
        song: side.playUrl == null ? null : Song(side),
      );
}

/// A small "Full song" tag for lists.
class FullSongTag extends StatelessWidget {
  const FullSongTag({super.key, this.source});
  final String? source;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(999)),
        child: Text(source == null ? 'Full song' : 'Full · $source',
            style: T.body(10.5, color: C.onAccent, w: FontWeight.w800, h: 1.2)),
      );
}
