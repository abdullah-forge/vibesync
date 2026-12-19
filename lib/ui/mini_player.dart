import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../data/player.dart';
import '../features/player/now_playing_screen.dart';
import 'bits.dart';
import 'cover_art.dart';

/// The bar above the tab bar that shows what is playing. Tap it for the full player.
/// Hidden when nothing plays.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final np = ref.watch(playerProvider);
    if (np == null) return const SizedBox.shrink();
    final player = ref.read(playerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Pressable(
        dim: true,
        onTap: () => openNowPlaying(context),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: C.line, width: 0.5),
            boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 16, offset: Offset(0, 4))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                child: Row(
                  children: [
                    CoverArt(spec: np.art, size: 44, radius: 6),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(np.title.isEmpty ? 'Now playing' : np.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(14, w: FontWeight.w600, h: 1.2)),
                          Text(
                            [if (np.artist.isNotEmpty) np.artist, if (!np.full) 'Preview'].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.body(13, color: C.muted, h: 1.2),
                          ),
                        ],
                      ),
                    ),
                    IconTap(
                      icon: np.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      size: 30,
                      label: np.paused ? 'Play' : 'Pause',
                      onTap: () => np.paused ? player.resume() : player.pause(),
                    ),
                    if (np.queue.length > 1)
                      IconTap(icon: Icons.fast_forward_rounded, size: 28, label: 'Next song', onTap: player.next)
                    else
                      IconTap(icon: Icons.close_rounded, size: 22, label: 'Stop', color: C.muted, onTap: player.stop),
                  ],
                ),
              ),
              StreamBuilder<Duration>(
                stream: player.positions,
                builder: (_, snap) {
                  final total = player.duration;
                  final pos = snap.data ?? Duration.zero;
                  final frac = total.inMilliseconds <= 0 ? 0.0 : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: frac,
                      child: Container(height: 2, color: C.accent),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round 44 px tap target around an icon, with a spoken label.
class IconTap extends StatelessWidget {
  const IconTap({
    super.key,
    required this.icon,
    required this.onTap,
    required this.label,
    this.size = 28,
    this.color,
    this.box = 44,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String label;
  final double size, box;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Pressable(
          haptic: true,
          onTap: onTap,
          child: SizedBox(
            width: box,
            height: box,
            child: Icon(icon, size: size, color: color ?? C.ink),
          ),
        ),
      );
}
