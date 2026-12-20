import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibesync/data/archive_music.dart';
import 'package:vibesync/data/free_music.dart';
import 'package:vibesync/data/local_store.dart';
import 'package:vibesync/data/music.dart';
import 'package:vibesync/data/player.dart';
import 'package:vibesync/features/discover/discover_screen.dart';
import 'package:vibesync/features/library/library_ui.dart';
import 'package:vibesync/ui/preview_button.dart';

/// Records what the screen asks the player to play, so the test needs no audio device.
class _FakePlayer extends MusicPlayer {
  final asked = <({Song song, List<Song>? queue})>[];

  @override
  Future<void> toggleSong(Song t, {List<Song>? queue}) async => asked.add((song: t, queue: queue));
}

const _clip = 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview/';
Track _song(int id) => Track(id: id, title: 'Song $id', artist: 'Band', isAlbum: false, preview: '${_clip}p$id.m4a');

FreeTrack _archived(String id) => archiveTrack(
      {'identifier': id, 'title': 'Piece $id', 'creator': 'Ann', 'licenseurl': 'http://creativecommons.org/licenses/by/4.0/'},
      {'name': '$id.mp3', 'format': '128Kbps MP3', 'length': '200'},
    )!;

Future<_FakePlayer> _open(
  WidgetTester tester, {
  List<Track> found = const [],
  List<FreeTrack> archive = const [],
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view
    ..physicalSize = const Size(900, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        playerProvider.overrideWith(_FakePlayer.new),
        musicSearchProvider.overrideWith((ref, k) async => k.albums ? const <Track>[] : found),
        audiusSearchProvider.overrideWith((ref, q) async => const <FreeTrack>[]),
        audiusTrendingProvider.overrideWith((ref) async => const <FreeTrack>[]),
        archiveSearchProvider.overrideWith((ref, q) async => archive),
      ],
      child: const MaterialApp(home: Scaffold(body: DiscoverScreen())),
    ),
  );
  await tester.pump();
  final c = ProviderScope.containerOf(tester.element(find.byType(DiscoverScreen)));
  return c.read(playerProvider.notifier) as _FakePlayer;
}

List<PreviewButton> _buttons(WidgetTester tester) =>
    tester.widgetList<PreviewButton>(find.byType(PreviewButton)).where((b) => b.song != null).toList();

void main() {
  testWidgets('a song found by Apple search plays on through the songs listed with it', (tester) async {
    final player = await _open(tester, found: [_song(1), _song(2), _song(3)]);

    await tester.enterText(find.byType(TextField), 'band');
    await tester.pump(const Duration(milliseconds: 600)); // the 450 ms typing pause
    await tester.pump(); // the search answers

    final rows = _buttons(tester);
    expect(rows, hasLength(3));
    for (final b in rows) {
      expect([for (final s in b.queue!) s.url], ['${_clip}p1.m4a', '${_clip}p2.m4a', '${_clip}p3.m4a']);
    }

    await tester.tap(find.byWidget(rows[1]));
    await tester.pump();

    expect(player.asked, hasLength(1));
    expect(player.asked.single.song.url, '${_clip}p2.m4a');
    expect(player.asked.single.queue!.indexOf(player.asked.single.song), 1, reason: 'it starts at the tapped row');
  });

  testWidgets('Trending albums play on through the albums listed with them', (tester) async {
    final player = await _open(tester);

    final rows = _buttons(tester);
    expect(rows.length, greaterThan(1), reason: 'trending lists several albums with a preview');
    expect(rows.first.queue, hasLength(rows.length));

    await tester.tap(find.byWidget(rows.first));
    await tester.pump();

    expect(player.asked.single.queue, hasLength(rows.length));
  });

  testWidgets('Internet Archive songs show their credit, are listen only, and play on through the list', (tester) async {
    final player = await _open(tester, archive: [_archived('one'), _archived('two')]);

    await tester.enterText(find.byType(TextField), 'band');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('CC BY 4.0 · Internet Archive'), findsNWidgets(2), reason: 'who made it, under which licence');
    expect(find.text('Ann'), findsNWidgets(2));
    expect(find.byType(LikeButton), findsNothing, reason: 'the database cannot hold these songs');

    final rows = _buttons(tester);
    expect(rows, hasLength(2));
    expect(rows.every((b) => b.full), isTrue);

    await tester.tap(find.byWidget(rows.last));
    await tester.pump();

    final asked = player.asked.single;
    expect(asked.song.url, 'https://archive.org/download/two/two.mp3');
    expect(asked.song.full, isTrue);
    expect(asked.song.credit, 'Ann · CC BY 4.0 · Internet Archive');
    expect([for (final s in asked.queue!) s.url], ['https://archive.org/download/one/one.mp3', 'https://archive.org/download/two/two.mp3']);
  });

  testWidgets('with no Internet Archive results the section is not there', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'band');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.textContaining('Internet Archive'), findsNothing);
  });
}
