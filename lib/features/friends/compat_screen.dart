import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';

String verdict(int score) => score >= 90
    ? 'Taste twins.'
    : score >= 80
        ? 'Nearly the same playlist.'
        : score >= 65
            ? 'Plenty in common.'
            : score >= 50
                ? 'Some overlap.'
                : 'Different worlds.';

class CompatScreen extends StatelessWidget {
  const CompatScreen({super.key, required this.match});
  final Match match;

  @override
  Widget build(BuildContext context) {
    final who = match.who;
    final genres = <String>{...myGenres.keys, ...match.theirGenres.keys}.toList()
      ..sort((a, b) => ((myGenres[b] ?? 0) + (match.theirGenres[b] ?? 0))
          .compareTo((myGenres[a] ?? 0) + (match.theirGenres[a] ?? 0)));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 48),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 6, S.pad, 0),
              child: Row(children: [
                Pressable(
                  dim: true,
                  onTap: () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(0, 10, 18, 10),
                    child: Icon(Icons.arrow_back_ios_new, size: 20, color: C.ink),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: Row(
                children: [
                  Avatar(me.name, size: 52, tone: me.tone),
                  Transform.translate(
                    offset: const Offset(-10, 0),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: C.bg, shape: BoxShape.circle),
                      child: Avatar(who.name, size: 52, tone: who.tone),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('${me.name} × ${who.name}', style: T.display(20, w: FontWeight.w700)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 30, S.pad, 0),
              child: CountUp(match.score,
                  suffix: '%', style: T.display(156, color: C.accent)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 14, S.pad, 0),
              child: Text('Music taste match', style: T.body(15, w: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 8, S.pad, 0),
              child: Text(verdict(match.score), style: T.display(30)),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 14),
              child: Text('What you share', style: T.body(15, w: FontWeight.w600)),
            ),
            const Rule(),
            IntrinsicHeight(
              child: Row(children: [
                _Stat(match.artists, 'Artists', first: true),
                _Stat(match.genres, 'Genres'),
                _Stat(match.albums, 'Albums', last: true),
              ]),
            ),
            const Rule(),
            SectionHead('You both play', meta: '${match.sharedArtists.length} of ${match.artists}'),
            for (final name in match.sharedArtists)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
                child: Row(
                  children: [
                    CoverArt(spec: artist(name).art, size: 44, circle: true),
                    const SizedBox(width: 14),
                    Expanded(child: Text(name, style: T.body(17, w: FontWeight.w600))),
                    Text(artist(name).genre, style: T.body(13, color: C.muted)),
                  ],
                ),
              ),
            const SectionHead('Where you split'),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 18),
              child: Row(children: [
                _dot(C.accent),
                const SizedBox(width: 6),
                Text(me.name, style: T.body(13, w: FontWeight.w600)),
                const SizedBox(width: 18),
                _dot(C.ink),
                const SizedBox(width: 6),
                Text(who.name, style: T.body(13, w: FontWeight.w600)),
              ]),
            ),
            for (final g in genres)
              _SplitRow(genre: g, mine: myGenres[g] ?? 0, theirs: match.theirGenres[g] ?? 0),
            const SizedBox(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: Btn('Share this match', expand: true, haptic: true, onTap: () {
                Clipboard.setData(ClipboardData(
                    text: '${me.name} × ${who.name}: ${match.score}% music taste match on VibeSync'));
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(SnackBar(
                    content: Text('Copied to clipboard',
                        style: T.body(14, color: C.onAccent, w: FontWeight.w600)),
                    backgroundColor: C.accent,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    margin: const EdgeInsets.fromLTRB(60, 0, 60, 24),
                  ));
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) =>
      Container(width: 9, height: 9, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.first = false, this.last = false});
  final int value;
  final String label;
  final bool first, last;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: EdgeInsets.fromLTRB(first ? S.pad : 16, 20, 0, 20),
          decoration: BoxDecoration(
            border: last ? null : Border(right: BorderSide(color: C.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$value', style: T.display(46)),
              const SizedBox(height: 8),
              Caption(label, size: 13),
            ],
          ),
        ),
      );
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({required this.genre, required this.mine, required this.theirs});
  final String genre;
  final int mine, theirs;

  @override
  Widget build(BuildContext context) {
    const maxV = 40.0;
    Widget bar(int v, Color c, {required bool left}) => Expanded(
          child: Align(
            alignment: left ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: (v / maxV).clamp(0.0, 1.0),
              child: Container(
                height: 10,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: left
                      ? const BorderRadius.horizontal(left: Radius.circular(3))
                      : const BorderRadius.horizontal(right: Radius.circular(3)),
                ),
              ),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 9),
      child: Column(
        children: [
          Row(children: [
            SizedBox(width: 30, child: Text('$mine', style: T.mono(12, color: C.accent))),
            Expanded(
              child: Text(genre,
                  textAlign: TextAlign.center, style: T.body(14, w: FontWeight.w600)),
            ),
            SizedBox(
              width: 30,
              child: Text('$theirs', textAlign: TextAlign.right, style: T.mono(12, color: C.ink)),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            bar(mine, C.accent, left: true),
            Container(width: 2, height: 14, color: C.bg),
            bar(theirs, C.ink, left: false),
          ]),
        ],
      ),
    );
  }
}
