import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../ui/bits.dart';
import '../donate/donate.dart';
import '../../ui/cover_art.dart';
import 'compat_screen.dart';
import 'friends_live.dart';

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});
  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    if (Config.live) return const LiveFriendsScreen();
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 18),
            child: Row(
              children: [
                Expanded(child: Text('Friends', style: T.display(33))),
                const CoffeeCupButton(),
              ],
            ),
          ),
          Tabs(labels: const ['Feed', 'Matches'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
          Expanded(
            child: _tab == 0 ? const _Feed(key: ValueKey('feed')) : const _Matches(key: ValueKey('matches')),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ feed

class _Feed extends ConsumerWidget {
  const _Feed({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = ref.watch(feedProvider);
    final np = myNowPlaying;
    final shared = posts.any((p) => p.author.id == 'me' && p.kind == PostKind.nowPlaying);

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        Padding(
          padding: const EdgeInsets.all(S.pad),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: C.line),
            ),
            child: Row(
              children: [
                CoverArt(spec: np.album.art, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Caption("You're playing", size: 12),
                      const SizedBox(height: 5),
                      Text(np.track, style: T.display(18, w: FontWeight.w700)),
                      Text(np.album.artist, style: T.body(13, color: C.muted)),
                    ],
                  ),
                ),
                Btn(shared ? 'Shared' : 'Share',
                    small: true,
                    haptic: true,
                    primary: !shared,
                    onTap: shared ? null : () => ref.read(feedProvider.notifier).shareNowPlaying()),
              ],
            ),
          ),
        ),
        for (final p in posts) ...[
          _PostView(key: ValueKey(p.id), post: p),
          const Rule(),
        ],
      ],
    );
  }
}

class _PostView extends ConsumerWidget {
  const _PostView({super.key, required this.post});
  final Post post;

  String get _verb => switch (post.kind) {
        PostKind.nowPlaying => post.live ? 'is playing' : 'played',
        PostKind.recommend => 'recommends',
        PostKind.discussion => 'started a thread',
        PostKind.vote => 'voted',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 20, S.pad, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(post.author.name, size: 38, tone: post.author.tone, live: post.live),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: post.author.name, style: T.body(16, w: FontWeight.w700)),
                  TextSpan(text: '  $_verb', style: T.body(15, color: C.muted)),
                ])),
              ),
              Text(post.ago, style: T.body(13, color: C.faint)),
            ],
          ),
          const SizedBox(height: 14),
          switch (post.kind) {
            PostKind.discussion => _Discussion(post: post),
            PostKind.vote => _VoteLine(post: post),
            _ => _AlbumPost(post: post),
          },
          if (post.kind != PostKind.vote) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                for (final label in post.reactions.keys) ...[
                  _Reaction(
                    label: label,
                    count: post.reactions[label]!,
                    on: post.mine.contains(label),
                    onTap: () => ref.read(feedProvider.notifier).react(post.id, label),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AlbumPost extends ConsumerWidget {
  const _AlbumPost({required this.post});
  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = post.album!;
    final saved = ref.watch(savedProvider.select((s) => s.contains(a.id)));
    final nowPlaying = post.kind == PostKind.nowPlaying;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (post.text.isNotEmpty) ...[
          Text(post.text, style: T.body(17, h: 1.35)),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            CoverArt(spec: a.art, size: 72),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    if (nowPlaying && post.live) ...[const EqBars(height: 11), const SizedBox(width: 8)],
                    Flexible(
                      child: Text(nowPlaying ? post.track! : a.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.display(19, w: FontWeight.w700)),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(nowPlaying ? '${a.artist}  ·  ${a.title}' : '${a.artist}  ·  ${a.year}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(14, color: C.muted)),
                ],
              ),
            ),
            Pressable(
              haptic: true,
              onTap: () => ref.read(savedProvider.notifier).toggle(a.id),
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Icon(saved ? Icons.bookmark : Icons.bookmark_border,
                    size: 22, color: saved ? C.ink : C.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Discussion extends StatelessWidget {
  const _Discussion({required this.post});
  final Post post;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(post.text, style: T.display(22, w: FontWeight.w700)),
          const SizedBox(height: 12),
          Text('${post.replies} replies', style: T.body(14, w: FontWeight.w700)),
        ],
      );
}

class _VoteLine extends StatelessWidget {
  const _VoteLine({required this.post});
  final Post post;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.line),
        ),
        child: Row(
          children: [
            Container(width: 8, height: 8, decoration: const BoxDecoration(color: C.ember, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Caption('Album Wars', size: 12),
                  const SizedBox(height: 4),
                  Text(post.text, style: T.body(16, w: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      );
}

class _Reaction extends StatelessWidget {
  const _Reaction({required this.label, required this.count, required this.on, required this.onTap});
  final String label;
  final int count;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        haptic: true,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? C.ink.withValues(alpha: 0.1) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? C.ink : C.line),
          ),
          child: Text(
            count > 0 ? '$label  $count' : label,
            style: T.body(13, color: on ? C.ink : C.muted, w: FontWeight.w600, h: 1.1),
          ),
        ),
      );
}

// ------------------------------------------------------------------ matches

class _Matches extends StatelessWidget {
  const _Matches({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 8),
          child: Text(
            'How close your taste runs to each friend, based on the artists, genres and albums you both play.',
            style: T.body(15, color: C.muted),
          ),
        ),
        for (final m in matches) ...[
          _MatchRow(m: m),
          const Rule(),
        ],
      ],
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({required this.m});
  final Match m;

  @override
  Widget build(BuildContext context) => Pressable(
        dim: true,
        onTap: () => Navigator.of(context).push(pushRoute(CompatScreen(match: m))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 18),
          child: Row(
            children: [
              Avatar(m.who.name, size: 50, tone: m.who.tone),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.who.name, style: T.display(21, w: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(m.who.persona, style: T.body(14, color: C.muted)),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: m.score / 100,
                        minHeight: 4,
                        backgroundColor: C.line,
                        valueColor: AlwaysStoppedAnimation(C.ink),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${m.score}', style: T.display(40)),
                  Padding(
                    padding: const EdgeInsets.only(top: 5, left: 2),
                    child: Text('%', style: T.body(14, color: C.muted, w: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}
