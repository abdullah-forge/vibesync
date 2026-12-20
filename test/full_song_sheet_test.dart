import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vibesync/ui/full_song_sheet.dart';

void main() {
  group('links', () {
    test('search for the song on four services, with only its name in the link', () {
      final links = fullSongLinks('Tere Bina', 'Atif Aslam');
      expect([for (final l in links) l.name], ['YouTube Music', 'Spotify', 'Apple Music', 'YouTube']);
      expect([for (final l in links) l.url.toString()], [
        'https://music.youtube.com/search?q=Tere+Bina+Atif+Aslam',
        'https://open.spotify.com/search/Tere%20Bina%20Atif%20Aslam',
        'https://music.apple.com/search?term=Tere+Bina+Atif+Aslam',
        'https://www.youtube.com/results?search_query=Tere+Bina+Atif+Aslam',
      ]);
    });

    test('odd characters in a name cannot change where the link goes', () {
      final links = fullSongLinks('AC/DC? Back #1 & more', 'A\\B');
      expect([for (final l in links) l.url.host], ['music.youtube.com', 'open.spotify.com', 'music.apple.com', 'www.youtube.com']);
      for (final l in links) {
        expect(l.url.scheme, 'https');
        expect(l.url.fragment, isEmpty, reason: '# must not start a fragment: ${l.url}');
      }
      final spotify = links[1].url;
      expect(spotify.pathSegments, hasLength(2), reason: 'the song name is one path piece: ${spotify.path}');
      expect(links[0].url.queryParameters['q'], 'AC DC? Back #1 & more A B');
    });
  });

  testWidgets('the sheet names the song and lists the four places', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFullSongSheet(context, title: 'Tere Bina', artist: 'Atif Aslam'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Hear the full song'), findsOneWidget);
    expect(find.text('Tere Bina · Atif Aslam'), findsOneWidget);
    for (final n in ['YouTube Music', 'Spotify', 'Apple Music', 'YouTube']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
  });
}
