import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../data/player.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/cover_tint.dart';
import '../../ui/full_song_sheet.dart';
import '../../ui/mini_player.dart' show IconTap;
import '../library/library_ui.dart';

/// Opens the full player over everything else.
void openNowPlaying(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(modalRoute(const NowPlayingScreen()));

String clock(Duration d) {
  final s = d.inSeconds.abs();
  return '${d.isNegative ? '-' : ''}${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// The full player: the cover large, a seek bar you can drag, the transport buttons and the queue.
/// The page takes on the colour of the cover, darkened so white type always reads.
class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key});

  static const _ink = Colors.white;
  static const _soft = Color(0xB3FFFFFF);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final np = ref.watch(playerProvider);
    if (np == null) {
      // The queue was stopped elsewhere: close.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
      return Scaffold(backgroundColor: C.bg);
    }
    final player = ref.read(playerProvider.notifier);
    final tint = tintOf(ref, np.art);
    final top = Color.lerp(tint, Colors.black, 0.3)!;
    final bottom = Color.lerp(tint, Colors.black, 0.78)!;
    final upNext = player.upNext;

    return Scaffold(
      backgroundColor: bottom,
      body: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: top),
        duration: const Duration(milliseconds: 500),
        builder: (context, c, child) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c ?? top, bottom],
              stops: const [0, 0.75],
            ),
          ),
          child: child,
        ),
        child: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            final cover = (box.maxWidth - 56).clamp(160.0, 420.0);
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                IconTap(
                                  icon: Icons.keyboard_arrow_down_rounded,
                                  size: 32,
                                  color: _ink,
                                  label: 'Close player',
                                  onTap: () => Navigator.of(context).pop(),
                                ),
                                Expanded(
                                  child: Text(
                                    np.full ? 'Full song' : '30 second preview',
                                    textAlign: TextAlign.center,
                                    style: T.body(13, color: _soft, w: FontWeight.w600),
                                  ),
                                ),
                                const SizedBox(width: 44),
                              ],
                            ),
                            const SizedBox(height: 18),
                            AnimatedScale(
                              scale: np.paused ? 0.86 : 1,
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeOutBack,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: np.paused ? 0.2 : 0.45),
                                      blurRadius: 36,
                                      offset: const Offset(0, 16),
                                    ),
                                  ],
                                ),
                                child: CoverArt(spec: np.art, size: cover, radius: 12),
                              ),
                            ),
                            const SizedBox(height: 30),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(np.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: T.display(22, color: _ink)),
                                      const SizedBox(height: 3),
                                      Text(np.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: T.body(18, color: _soft)),
                                      if (np.track.credit != null) ...[
                                        const SizedBox(height: 4),
                                        Text(np.track.credit!, maxLines: 2, overflow: TextOverflow.ellipsis,
                                            style: T.body(13, color: _soft)),
                                      ],
                                      // Jamendo's terms ask for a link from every song to its page there.
                                      if (np.track.side.src == 'jamendo' && np.track.side.sid != null) ...[
                                        const SizedBox(height: 4),
                                        Pressable(
                                          onTap: () => unawaited(launchUrl(
                                              Uri.https('www.jamendo.com', '/track/${np.track.side.sid}'),
                                              mode: LaunchMode.externalApplication)),
                                          child: Text('Music from Jamendo · open the track page ›',
                                              style: T.body(13, color: _soft).copyWith(decoration: TextDecoration.underline)),
                                        ),
                                      ],
                                      if (!np.full) ...[
                                        const SizedBox(height: 6),
                                        Pressable(
                                          onTap: () => showFullSongSheet(context, title: np.title, artist: np.artist),
                                          child: Text('Hear the full song ›',
                                              style: T.body(14, color: _ink, w: FontWeight.w700)
                                                  .copyWith(decoration: TextDecoration.underline)),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                LikeButton(song: np.track, size: 26, color: _soft),
                                IconTap(
                                  icon: Icons.more_horiz_rounded,
                                  size: 26,
                                  color: _soft,
                                  label: 'More for this song',
                                  onTap: () => showSongActions(context, np.track),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            const _SeekBar(ink: _ink, soft: _soft),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconTap(
                                  icon: Icons.shuffle_rounded,
                                  size: 22,
                                  color: np.shuffle ? _ink : _soft.withValues(alpha: 0.5),
                                  label: np.shuffle ? 'Shuffle on' : 'Shuffle off',
                                  onTap: np.queue.length > 1 ? player.toggleShuffle : null,
                                ),
                                IconTap(
                                  icon: Icons.skip_previous_rounded,
                                  size: 42,
                                  box: 60,
                                  color: _ink,
                                  label: 'Previous song',
                                  onTap: player.previous,
                                ),
                                IconTap(
                                  icon: np.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                  size: 64,
                                  box: 76,
                                  color: _ink,
                                  label: np.paused ? 'Play' : 'Pause',
                                  onTap: () => np.paused ? player.resume() : player.pause(),
                                ),
                                IconTap(
                                  icon: Icons.skip_next_rounded,
                                  size: 42,
                                  box: 60,
                                  color: np.index < np.queue.length - 1 || np.shuffle || np.repeat == Repeat.all
                                      ? _ink
                                      : _soft.withValues(alpha: 0.4),
                                  label: 'Next song',
                                  onTap: player.next,
                                ),
                                IconTap(
                                  icon: np.repeat == Repeat.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                                  size: 22,
                                  color: np.repeat == Repeat.off ? _soft.withValues(alpha: 0.5) : _ink,
                                  label: switch (np.repeat) {
                                    Repeat.off => 'Repeat off',
                                    Repeat.all => 'Repeat all',
                                    Repeat.one => 'Repeat this song',
                                  },
                                  onTap: player.cycleRepeat,
                                ),
                              ],
                            ),
                            const SizedBox(height: 28),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (upNext.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 4, 28, 8),
                          child: Row(
                            children: [
                              Text('Playing next', style: T.display(18, color: _ink)),
                              const Spacer(),
                              Text('${upNext.length} ${upNext.length == 1 ? 'song' : 'songs'}',
                                  style: T.body(13, color: _soft)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: upNext.length,
                    itemBuilder: (context, i) {
                      final s = upNext[i];
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Pressable(
                            dim: true,
                            onTap: () => player.jumpTo(np.queue.indexOf(s)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 7),
                              child: Row(
                                children: [
                                  CoverArt(spec: s.art, size: 44, radius: 6),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: T.body(15, color: _ink, w: FontWeight.w500)),
                                        Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: T.body(13, color: _soft)),
                                      ],
                                    ),
                                  ),
                                  if (!s.full) Text('Preview', style: T.body(12, color: _soft)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// The song's progress. Drag it to jump; the times show where you are and what is left.
class _SeekBar extends ConsumerStatefulWidget {
  const _SeekBar({required this.ink, required this.soft});
  final Color ink, soft;

  @override
  ConsumerState<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<_SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final player = ref.read(playerProvider.notifier);
    return StreamBuilder<Duration>(
      stream: player.positions,
      builder: (context, snap) {
        final total = player.duration;
        final pos = snap.data ?? Duration.zero;
        final max = total.inMilliseconds.toDouble();
        final value = (_drag ?? pos.inMilliseconds.toDouble()).clamp(0.0, max <= 0 ? 1.0 : max);
        final shown = Duration(milliseconds: value.round());
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: _drag == null ? 4 : 8,
                activeTrackColor: widget.ink,
                inactiveTrackColor: widget.ink.withValues(alpha: 0.22),
                thumbColor: widget.ink,
                thumbShape: RoundSliderThumbShape(enabledThumbRadius: _drag == null ? 0 : 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
                overlayColor: Colors.transparent,
                trackShape: const RoundedRectSliderTrackShape(),
              ),
              child: Semantics(
                label: 'Song position',
                child: Slider(
                  value: value,
                  max: max <= 0 ? 1 : max,
                  onChanged: max <= 0 ? null : (v) => setState(() => _drag = v),
                  onChangeEnd: max <= 0
                      ? null
                      : (v) {
                          player.seek(Duration(milliseconds: v.round()));
                          setState(() => _drag = null);
                        },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Text(clock(shown), style: T.mono(12, color: widget.soft)),
                  const Spacer(),
                  Text(total > Duration.zero ? clock(shown - total) : '--:--', style: T.mono(12, color: widget.soft)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
