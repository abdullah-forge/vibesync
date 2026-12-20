import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/free_music.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/features/discover/discover_screen.dart';
import 'package:vibesync/features/library/library_ui.dart';

// The shape of a row from api.jamendo.com/v3.0/tracks (checked against the real API).
Map<String, dynamic> _row({String license = 'http://creativecommons.org/licenses/by-sa/3.0/'}) => {
      'id': '538919',
      'name': 'jazz spring2010_90',
      'artist_name': 'Bellanger Jacques jb',
      'duration': 610,
      'image': 'https://usercontent.jamendo.com/?type=album&id=71258&width=300',
      'license_ccurl': license,
      'shareurl': 'https://www.jamendo.com/track/538919',
    };

void main() {
  group('the source is on only while the app takes no money', () {
    test('needs a client id', () {
      expect(jamendoEnabled(clientId: '', donationsConfigured: false), isFalse);
      expect(jamendoEnabled(clientId: 'c7e2e812', donationsConfigured: false), isTrue);
    });

    test("switches itself off when a way to pay is set, because Jamendo's terms forbid commercial use", () {
      expect(jamendoEnabled(clientId: 'c7e2e812', donationsConfigured: true), isFalse);
    });
  });

  group('a track', () {
    test('keeps its creator, licence label and a link to its page on Jamendo', () {
      final t = jamendoTrack(_row())!;
      expect(t.source, FreeSource.jamendo);
      expect(t.artist, 'Bellanger Jacques jb');
      expect(t.licenseLabel, 'CC BY-SA 3.0');
      expect(t.pageUrl, 'https://www.jamendo.com/track/538919');
      expect(t.streamUrl, 'https://prod-1.storage.jamendo.com/?trackid=538919&format=mp32');
      expect(t.savable, isTrue, reason: 'the database knows Jamendo ids, so it can be liked and battled');
    });

    test('keeps the non-commercial licences, which are most of Jamendo and fit a non-commercial app', () {
      final t = jamendoTrack(_row(license: 'http://creativecommons.org/licenses/by-nc-nd/3.0/'))!;
      expect(t.licenseLabel, 'CC BY-NC-ND 3.0');
    });

    test('a row with no id or creator is dropped', () {
      expect(jamendoTrack({..._row(), 'id': ''}), isNull);
      expect(jamendoTrack({..._row(), 'artist_name': ' '}), isNull);
    });
  });

  testWidgets('a Jamendo row credits the licence and Jamendo, and can still be liked', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view
      ..physicalSize = const Size(900, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: MaterialApp(home: Scaffold(body: FreeTrackRow(track: jamendoTrack(_row())!))),
      ),
    );
    await tester.pump();

    expect(find.text('CC BY-SA 3.0 · Jamendo'), findsOneWidget);
    expect(find.text('Bellanger Jacques jb'), findsOneWidget);
    expect(find.byType(LikeButton), findsOneWidget);
  });
}
