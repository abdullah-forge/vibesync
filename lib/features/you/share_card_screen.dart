import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/mock.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';

/// The shareable identity card.
///
/// Exporting it as an image is the next step: wrap the card in a
/// RepaintBoundary, call toImage(), and hand the bytes to the share sheet.
class ShareCardScreen extends StatelessWidget {
  const ShareCardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final genres = myGenres.entries.take(3).toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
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
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
                    decoration: BoxDecoration(
                      color: C.paper,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Logo(size: 17, text: C.paperInk, mark: C.ember),
                            const Spacer(),
                            Text('Soundprint', style: T.body(13, color: C.paperMuted)),
                          ],
                        ),
                        const SizedBox(height: 34),
                        Text('The Night\nListener', style: T.display(62, color: C.paperInk, w: FontWeight.w900)),
                        const SizedBox(height: 20),
                        Container(height: 1, color: C.paperInk.withValues(alpha: 0.15)),
                        const SizedBox(height: 18),
                        for (final g in genres) ...[
                          Row(
                            children: [
                              SizedBox(
                                width: 100,
                                child: Text(g.key, style: T.body(14, color: C.paperInk, w: FontWeight.w600)),
                              ),
                              Expanded(
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: g.value / 40),
                                  duration: const Duration(milliseconds: 900),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, _) => Align(
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: v,
                                      child: Container(height: 8, color: C.paperInk),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text('${g.value}%', style: T.mono(11, color: C.paperMuted)),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 10),
                        Text('Most played', style: T.body(13, color: C.paperMuted)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            for (var i = 0; i < 4; i++) ...[
                              if (i > 0) const SizedBox(width: 10),
                              Expanded(child: CoverArt(spec: artist(myTopArtists[i]).art, circle: true)),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(myTopArtists.take(4).join(', '),
                            style: T.body(13, color: C.paperMuted, h: 1.3)),
                        const SizedBox(height: 28),
                        Row(
                          children: [
                            Text('@${me.handle}', style: T.mono(12, color: C.paperInk)),
                            const Spacer(),
                            Text('WEEK ${_week()}', style: T.mono(12, color: C.paperMuted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 8, S.pad, 18),
              child: Btn('Copy as text', expand: true, haptic: true, onTap: () {
                Clipboard.setData(ClipboardData(
                    text: 'I am The Night Listener on VibeSync. '
                        '${genres.map((g) => '${g.key} ${g.value}%').join(', ')}. @${me.handle}'));
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(SnackBar(
                    content: Text('Copied to clipboard',
                        style: T.body(14, color: C.onAccent, w: FontWeight.w600)),
                    backgroundColor: C.accent,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    margin: const EdgeInsets.fromLTRB(60, 0, 60, 80),
                  ));
              }),
            ),
          ],
        ),
      ),
    );
  }

  int _week() {
    final d = DateTime.now();
    final doy = d.difference(DateTime(d.year, 1, 1)).inDays + 1;
    return ((doy - d.weekday + 10) ~/ 7).clamp(1, 53);
  }
}
