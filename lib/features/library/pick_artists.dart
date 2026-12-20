import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/local_store.dart';
import '../../data/music.dart';
import '../../data/player.dart';
import '../../ui/bits.dart';
import '../../ui/mini_player.dart' show IconTap;

const _doneKey = 'start.artists.done';
const kPickArtists = 3;

/// Artists people here are likely to know, local first. Only names: no logos or photos.
const kStarterArtists = [
  'Atif Aslam', 'Ali Sethi', 'Hasan Raheem', 'Talha Anjum', 'Young Stunners', 'Abdul Hannan',
  'Nusrat Fateh Ali Khan', 'Abida Parveen', 'Arijit Singh', 'AP Dhillon', 'Diljit Dosanjh',
  'The Weeknd', 'Taylor Swift', 'Drake', 'Billie Eilish', 'Arctic Monkeys', 'Kendrick Lamar', 'Coldplay',
];

/// Songs by these artists, taken in turns so the first minute already mixes all of them.
/// Apple's search also returns covers and features by other people; those are left out.
Future<List<Song>> starterQueue(List<String> artists, {int each = 4}) async {
  final lists = await Future.wait([
    for (final a in artists)
      searchMusic(a, albums: false).then(
        (ts) => [
          for (final t in ts)
            if (t.artist.toLowerCase().contains(a.toLowerCase())) Song(t.toSide(), seconds: t.seconds),
        ].where((s) => s.url.isNotEmpty).take(each).toList(),
        onError: (_) => <Song>[],
      ),
  ]);
  return takeTurns(lists);
}

/// One from each list in turn: a1, b1, c1, a2, b2, ... Shorter lists just run out.
List<E> takeTurns<E>(List<List<E>> lists) {
  final longest = lists.fold<int>(0, (m, l) => l.length > m ? l.length : m);
  return [
    for (var i = 0; i < longest; i++)
      for (final l in lists)
        if (i < l.length) l[i],
  ];
}

/// First run on Home: "Start with 3 artists". Closing it or finishing it hides it for good.
class StartWithArtists extends ConsumerStatefulWidget {
  const StartWithArtists({super.key});

  @override
  ConsumerState<StartWithArtists> createState() => _StartWithArtistsState();
}

class _StartWithArtistsState extends ConsumerState<StartWithArtists> {
  bool _hidden = false;

  void _hide() {
    ref.read(prefsProvider).setBool(_doneKey, true);
    setState(() => _hidden = true);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider);
    final played = ref.watch(recentSongsProvider).isNotEmpty;
    if (_hidden || played || (prefs.getBool(_doneKey) ?? false)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 6, 18),
        decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(8)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Start with 3 artists', style: T.display(20, color: C.onAccent)),
                  const SizedBox(height: 4),
                  Text(
                    'Pick three you love and their songs start playing.',
                    style: T.body(14, color: C.onAccent.withValues(alpha: 0.8)),
                  ),
                  const SizedBox(height: 14),
                  Btn(
                    'Pick artists',
                    haptic: true,
                    color: C.onAccent,
                    onColor: C.accent,
                    onTap: () async {
                      final done = await Navigator.of(context).push<bool>(modalRoute(const PickArtistsScreen()));
                      if (done == true && mounted) _hide();
                    },
                  ),
                ],
              ),
            ),
            IconTap(icon: Icons.close, label: 'Close', size: 18, color: C.onAccent, onTap: _hide),
          ],
        ),
      ),
    );
  }
}

class PickArtistsScreen extends ConsumerStatefulWidget {
  const PickArtistsScreen({super.key});

  @override
  ConsumerState<PickArtistsScreen> createState() => _PickArtistsScreenState();
}

class _PickArtistsScreenState extends ConsumerState<PickArtistsScreen> {
  final _picked = <String>[];
  bool _busy = false;
  String? _error;

  Future<void> _play() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final queue = await starterQueue(_picked);
    if (!mounted) return;
    if (queue.isEmpty) {
      setState(() {
        _busy = false;
        _error = 'Could not load songs. Check your connection and try again.';
      });
      return;
    }
    await ref.read(playerProvider.notifier).playList(queue);
    if (!mounted) return;
    toast(context, 'Playing ${_picked.length} artists. Tap the heart on songs you like.');
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _picked.length >= kPickArtists;
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconTap(icon: Icons.close, label: 'Close', onTap: () => Navigator.of(context).pop(false)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 4, S.pad, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pick 3 artists you love', style: T.display(30)),
                  const SizedBox(height: 6),
                  Text(
                    ready ? 'Ready. Pick more if you like.' : '${_picked.length} of $kPickArtists picked',
                    style: T.body(15, color: C.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 20),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final a in kStarterArtists)
                      _ArtistChip(
                        name: a,
                        on: _picked.contains(a),
                        onTap: _busy
                            ? null
                            : () => setState(() => _picked.contains(a) ? _picked.remove(a) : _picked.add(a)),
                      ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 10),
                child: Text(_error!, style: T.body(14, color: C.ember)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 16),
              child: Btn(
                _busy ? 'Finding songs...' : 'Play their songs',
                expand: true,
                haptic: true,
                onTap: ready && !_busy ? _play : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtistChip extends StatelessWidget {
  const _ArtistChip({required this.name, required this.on, required this.onTap});
  final String name;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: name,
      child: Pressable(
        dim: true,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          decoration: BoxDecoration(
            color: on ? C.accent : C.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? C.accent : C.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: on ? C.onAccent : C.surface2,
                child: on
                    ? Icon(Icons.check_rounded, size: 18, color: C.accent)
                    : Text(name[0], style: T.body(14, w: FontWeight.w700, color: C.muted)),
              ),
              const SizedBox(width: 10),
              Text(name, style: T.body(15, w: FontWeight.w600, color: on ? C.onAccent : C.ink)),
            ],
          ),
        ),
      ),
    );
  }
}
