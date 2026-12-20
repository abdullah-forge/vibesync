import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vibesync/data/music.dart';
import 'package:vibesync/features/discover/discover_screen.dart';

void main() {
  testWidgets('the song sheet fits a short window and offers the full song', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view
      ..physicalSize = const Size(900, 600) // a laptop browser window is often this short
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const track = Track(id: 1, title: 'Tere Bina', artist: 'Atif Aslam', isAlbum: false, year: 2009);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(onPressed: () => showTrackSheet(context, track), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // An overflow here would be reported as an error and fail the test.
    expect(find.text('Start a battle with this'), findsOneWidget);
    expect(find.text('Hear the full song'), findsOneWidget);

    await tester.tap(find.text('Hear the full song'));
    await tester.pumpAndSettle();
    expect(find.text('YouTube Music'), findsOneWidget);
    expect(find.text('Apple Music'), findsOneWidget);
  });
}
