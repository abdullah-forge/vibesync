import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/archive_music.dart';
import '../../data/mock.dart';
import '../../data/free_music.dart';
import '../../data/models.dart';
import '../../data/music.dart';
import '../../data/player.dart';
import '../../data/providers.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/full_song_sheet.dart';
import '../../ui/preview_button.dart';
import '../../ui/responsive.dart';
import '../battles/battle_widgets.dart';
import '../battles/create_battle_sheet.dart';
import '../donate/donate.dart';
import '../library/library_ui.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});
  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String? _genre;
  Timer? _debounce;
  String _remote = ''; // what Apple's search is asked, after a pause in typing
  late final _trendingQueue = _albumQueue([for (final id in kTrending) album(id)]);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _searching => _ctrl.text.trim().isNotEmpty || _genre != null;

  @override
  Widget build(BuildContext context) {
    final q = _ctrl.text.trim().toLowerCase();
    bool hit(String s) => q.isEmpty || s.toLowerCase().contains(q);

    final albums = [
      for (final a in kAlbums)
        if ((_genre == null || a.genre == _genre) && (hit(a.title) || hit(a.artist) || hit(a.genre))) a,
    ];
    final artists = [
      for (final a in kArtists)
        if ((_genre == null || a.genre == _genre) && (hit(a.name) || hit(a.genre))) a,
    ];

    return SafeArea(
      bottom: false,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 18),
            child: Row(
              children: [
                Expanded(child: Text('Discover', style: T.display(33))),
                const CoffeeCupButton(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 40,
              padding: const EdgeInsets.only(left: 10, right: 2),
              decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 22, color: C.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      onChanged: (v) {
                        setState(() {});
                        _debounce?.cancel();
                        _debounce = Timer(const Duration(milliseconds: 450), () {
                          if (mounted) setState(() => _remote = v.trim());
                        });
                      },
                      cursorColor: C.accent,
                      style: T.body(17),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Artists, songs, albums',
                        hintStyle: T.body(16, color: C.muted, w: FontWeight.w500),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_ctrl.text.isNotEmpty)
                    Pressable(
                      onTap: () => setState(() {
                        _ctrl.clear();
                        _remote = '';
                      }),
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(Icons.cancel_rounded, size: 18, color: C.muted),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_searching)
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: S.pad),
                itemCount: kGenres.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Tag(
                  kGenres[i],
                  selected: _genre == kGenres[i],
                  onTap: () => setState(() => _genre = _genre == kGenres[i] ? null : kGenres[i]),
                ),
              ),
            ),
          if (!_searching) ..._browse() else ..._results(albums, artists),
          const SizedBox(height: 20),
          const CoffeeFooter(),
        ],
      ),
    );
  }

  // ---- default view

  List<Widget> _browse() => [
    _GenreGrid(onPick: (g) => setState(() => _genre = g)),
    if (Config.live)
      ..._inBattles()
    else ...[
      const SectionHead('Trending this week'),
      for (var i = 0; i < kTrending.length; i++)
        ...[_AlbumRow(album: album(kTrending[i]), rank: i + 1, queue: _trendingQueue)],
    ],
    _freeSection('Trending full songs', ref.watch(audiusTrendingProvider), 6),
    if (jamendoOn) _freeSection('Free indie this week', ref.watch(jamendoPopularProvider), 6),
    const SectionHead('Artists to know', meta: 'Tap to start a battle'),
    SizedBox(
      height: 128,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        itemCount: kArtists.length,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemBuilder: (_, i) => Pressable(
          dim: true,
          onTap: () => showCreateBattle(
            context,
            kind: BattleKind.artist,
            preset: Side(kArtists[i].name, kArtists[i].genre, kArtists[i].art, preview: kArtists[i].preview),
          ),
          child: SizedBox(
            width: 86,
            child: Column(
              children: [
                CoverArt(spec: kArtists[i].art, size: 86, circle: true),
                const SizedBox(height: 9),
                Text(
                  kArtists[i].name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(13, w: FontWeight.w600, h: 1.15),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    const SectionHead('From the vault', meta: 'Before 2005'),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad),
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 20,
        crossAxisSpacing: 14,
        childAspectRatio: 0.82,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [for (final a in kAlbums.where((a) => a.year < 2005)) _AlbumTile(album: a)],
      ),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(S.pad, 36, S.pad, 0),
      child: Text(
        'Cover art from the Cover Art Archive and Apple. Previews and search from Apple Music.',
        style: T.body(12, color: C.faint),
      ),
    ),
  ];

  // ---- search view

  /// Covers that are in open battles right now, real data only.
  List<Widget> _inBattles() {
    final now = DateTime.now();
    final open = ref.watch(battlesProvider).where((b) => b.endsAt.isAfter(now)).take(8).toList();
    if (open.isEmpty) return const [];
    return [
      const SectionHead('In battles now'),
      CardGrid(children: [for (final b in open) BattleTile(id: b.id)]),
    ];
  }

  List<Widget> _appleResults() {
    if (_remote.length < 2 || _genre != null) return const [];
    final songs = ref.watch(musicSearchProvider((q: _remote, albums: false)));
    final albums = ref.watch(musicSearchProvider((q: _remote, albums: true)));
    Widget section(String title, AsyncValue<List<Track>> v, int max) => v.when(
      loading: () => Padding(
        padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 0),
        child: Row(
          children: [
            const EqBars(height: 14),
            const SizedBox(width: 10),
            Text('Searching $title', style: T.body(14, color: C.muted)),
          ],
        ),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 0),
        child: Text('Search is not answering. Check your connection.', style: T.body(14, color: C.muted)),
      ),
      data: (list) => list.isEmpty
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHead(title == 'songs' ? 'Songs' : 'Albums'),
                CardGrid(
                  minCardWidth: 520,
                  children: [
                    for (final t in list.take(max))
                      _TrackRow(
                        track: t,
                        queue: [for (final x in list.take(max)) if (x.preview != null) Song(x.toSide(), seconds: x.seconds)],
                      ),
                  ],
                ),
              ],
            ),
    );
    return [
      section('songs', songs, 8),
      _freeSection('Full songs on Audius', ref.watch(audiusSearchProvider(_remote)), 8),
      if (jamendoOn) _freeSection('Free indie on Jamendo', ref.watch(jamendoSearchProvider(_remote)), 6),
      if (archiveOn) _freeSection('Creative Commons on Internet Archive', ref.watch(archiveSearchProvider(_remote)), 5),
      section('albums', albums, 6),
    ];
  }

  Widget _freeSection(String title, AsyncValue<List<FreeTrack>> v, int max) {
    return v.maybeWhen(
      data: (list) => list.isEmpty
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHead(title),
                CardGrid(
                  minCardWidth: 520,
                  children: [
                    for (final t in list.take(max))
                      FreeTrackRow(track: t, queue: [for (final x in list.take(max)) x.toSong()]),
                  ],
                ),
              ],
            ),
      orElse: () => const SizedBox.shrink(),
    );
  }

  List<Widget> _results(List<Album> albums, List<Artist> artists) {
    final remote = _appleResults();
    if (remote.isNotEmpty) {
      return [
        ...remote,
        if (albums.isNotEmpty) ...[
          const SectionHead('In VibeSync'),
          CardGrid(minCardWidth: 520, children: [for (final a in albums) _AlbumRow(album: a, queue: _albumQueue(albums))]),
        ],
      ];
    }
    if (albums.isEmpty && artists.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 70, S.pad, 0),
          child: Column(
            children: [
              Text('Nothing by that name.', style: T.display(26), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Text(
                'Try an artist, an album, or tap a genre.',
                style: T.body(15, color: C.muted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ];
    }
    return [
      if (albums.isNotEmpty) ...[
        SectionHead('Albums', meta: '${albums.length}'),
        CardGrid(minCardWidth: 520, children: [for (final a in albums) _AlbumRow(album: a, queue: _albumQueue(albums))]),
      ],
      if (artists.isNotEmpty) ...[
        SectionHead('Artists', meta: '${artists.length}'),
        CardGrid(
          minCardWidth: 520,
          children: [
            for (final a in artists)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
                child: Row(
                  children: [
                    CoverArt(spec: a.art, size: 52, circle: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(a.name, style: T.body(17, w: FontWeight.w600)),
                    ),
                    Text(a.genre, style: T.body(13, color: C.muted)),
                  ],
                ),
              ),
          ],
        ),
      ],
    ];
  }
}

// ------------------------------------------------------------------ rows

/// The previews of [albums] in list order, so playing one row plays on through the rest.
List<Song> _albumQueue(Iterable<Album> albums) => [
  for (final a in albums)
    if (a.preview != null) Song.loose(a.preview!, title: a.title, artist: a.artist, art: a.art),
];

class _AlbumRow extends ConsumerWidget {
  const _AlbumRow({required this.album, this.rank, this.queue});
  final Album album;
  final int? rank;

  /// The albums listed with this one; playing the row plays on through them.
  final List<Song>? queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedProvider.select((s) => s.contains(album.id)));
    final preview = album.preview;
    return Pressable(
      dim: true,
      onTap: () => showAlbumSheet(context, album),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 9),
        child: Row(
          children: [
            if (rank != null)
              SizedBox(
                width: 32,
                child: Text('$rank', style: T.display(22, color: rank! <= 3 ? C.ink : C.faint)),
              ),
            CoverArt(spec: album.art, size: 58),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.display(18, w: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${album.artist}  ·  ${album.year}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14, color: C.muted),
                  ),
                ],
              ),
            ),
            PreviewButton(
              url: preview,
              size: 34,
              title: album.title,
              artist: album.artist,
              art: album.art,
              song: preview == null ? null : Song.loose(preview, title: album.title, artist: album.artist, art: album.art),
              queue: queue,
            ),
            Pressable(
              haptic: true,
              onTap: () => ref.read(savedProvider.notifier).toggle(album.id),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(saved ? Icons.bookmark : Icons.bookmark_border, size: 22, color: saved ? C.ink : C.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({required this.album});
  final Album album;

  @override
  Widget build(BuildContext context) => Pressable(
    dim: true,
    onTap: () => showAlbumSheet(context, album),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CoverArt(spec: album.art, radius: 6),
        const SizedBox(height: 10),
        Text(
          album.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.display(16, w: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          '${album.artist}  ·  ${album.year}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.body(13, color: C.muted),
        ),
      ],
    ),
  );
}

// ------------------------------------------------------------------ album sheet

Future<void> showAlbumSheet(BuildContext context, Album a) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: C.surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
  builder: (sheetContext) => Consumer(
    builder: (_, ref, _) {
      final saved = ref.watch(savedProvider.select((s) => s.contains(a.id)));
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 10, S.pad, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Stack(
                    children: [
                      CoverArt(spec: a.art, size: 132, radius: 6),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: PreviewButton(url: a.preview, size: 40, title: a.title, artist: a.artist, art: a.art),
                      ),
                    ],
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.title, style: T.display(28)),
                        const SizedBox(height: 8),
                        Text(a.artist, style: T.body(16, color: C.muted)),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Tag(a.genre),
                            const SizedBox(width: 8),
                            Text('${a.year}', style: T.body(14, color: C.muted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Btn(
                saved ? 'Saved to your library' : 'Save to library',
                primary: !saved,
                haptic: true,
                expand: true,
                onTap: () => ref.read(savedProvider.notifier).toggle(a.id),
              ),
              const SizedBox(height: 10),
              Btn(
                'Start a battle with this',
                primary: false,
                expand: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  showCreateBattle(
                    context,
                    kind: BattleKind.album,
                    preset: Side(a.title, a.artist, a.art, preview: a.preview),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  ),
);

// ------------------------------------------------------------------ Apple search results

class _TrackRow extends StatelessWidget {
  const _TrackRow({required this.track, this.queue});
  final Track track;

  /// The songs listed with this one; playing the row plays on through them.
  final List<Song>? queue;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final side = t.toSide();
    return Pressable(
      dim: true,
      onTap: () => showTrackSheet(context, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
        child: Row(
          children: [
            CoverArt(spec: side.art, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.display(17, w: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [t.artist, if (t.year != null) '${t.year}'].join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14, color: C.muted),
                  ),
                ],
              ),
            ),
            if (t.preview != null) ...[
              LikeButton(song: Song(side), size: 22),
              PreviewButton(
                url: t.preview,
                size: 36,
                title: t.title,
                artist: t.artist,
                art: side.art,
                song: Song(side, seconds: t.seconds),
                queue: queue,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A song or album from search: listen, then start a battle with it.
Future<void> showTrackSheet(BuildContext context, Track t) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true, // the default cut at 9/16 of the screen hides the last button in a short window
  backgroundColor: C.surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
  builder: (sheetContext) {
    final side = t.toSide();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(S.pad, 10, S.pad, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Stack(
                  children: [
                    CoverArt(spec: side.art, size: 140, radius: 8),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: PreviewButton(url: t.preview, size: 44, title: t.title, artist: t.artist, art: side.art),
                    ),
                  ],
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.display(26)),
                      const SizedBox(height: 8),
                      Text(t.artist, style: T.body(16, color: C.muted)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Tag(t.isAlbum ? 'Album' : 'Song'),
                          if (t.year != null) ...[
                            const SizedBox(width: 8),
                            Text('${t.year}', style: T.body(14, color: C.muted)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Btn(
              'Start a battle with this',
              expand: true,
              haptic: true,
              onTap: () {
                Navigator.of(sheetContext).pop();
                showCreateBattle(context, preset: side, kind: t.isAlbum ? BattleKind.album : BattleKind.song);
              },
            ),
            const SizedBox(height: 10),
            Btn(
              'Hear the full song',
              primary: false,
              expand: true,
              haptic: true,
              onTap: () => showFullSongSheet(sheetContext, title: t.title, artist: t.artist),
            ),
            const SizedBox(height: 10),
            Text('Preview and artwork from Apple Music.', style: T.body(12, color: C.faint)),
          ],
        ),
      ),
    );
  },
);

// ------------------------------------------------------------------ free full songs

/// A full song from Audius, Jamendo or the Internet Archive: tap play to listen, tap the row to
/// start a battle with it (not for the Archive: those songs are listen only).
class FreeTrackRow extends StatelessWidget {
  const FreeTrackRow({super.key, required this.track, this.queue});
  final FreeTrack track;

  /// The list this row sits in; playing the row plays on through it.
  final List<Song>? queue;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final side = t.toSide();
    final song = t.toSong();
    final page = t.pageUrl;
    return Pressable(
      dim: t.savable,
      onTap: t.savable ? () => showCreateBattle(context, preset: side, kind: BattleKind.song) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
        child: Row(
          children: [
            CoverArt(spec: side.art, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.display(17, w: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${t.artist}${t.verified ? ' ✓' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(14, color: C.muted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FullSongTag(source: t.sourceLabel),
                    ],
                  ),
                  // The credit a Creative Commons licence asks for: who made it, which licence, where from.
                  if (t.licenseLabel != null || page != null) ...[
                    const SizedBox(height: 3),
                    Pressable(
                      onTap: page == null ? null : () => unawaited(launchUrl(Uri.parse(page), mode: LaunchMode.externalApplication)),
                      child: Text(
                        [if (t.licenseLabel != null) t.licenseLabel!, t.source == FreeSource.archive ? 'Internet Archive' : t.sourceLabel]
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(12.5, color: C.muted).copyWith(
                          decoration: page == null ? null : TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (t.savable) LikeButton(song: song, size: 22),
            PreviewButton(
              url: t.streamUrl,
              size: 38,
              title: t.title,
              artist: t.artist,
              art: side.art,
              full: true,
              song: song,
              queue: queue,
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ browse by genre

const _genreColours = {
  'Alternative': Color(0xFFE8461E),
  'Hip-Hop': Color(0xFFB8590B),
  'Indie': Color(0xFF5E7F12),
  'Pop': Color(0xFF1E8A3A),
  'R&B': Color(0xFFD3237E),
  'Electronic': Color(0xFF1667D9),
  'Rock': Color(0xFFD9283A),
  'Desi': Color(0xFF1F7F6C),
};

/// A colour block per genre with one of its covers tipped into the corner. Tap to filter.
class _GenreGrid extends StatelessWidget {
  const _GenreGrid({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    Widget tile(String g) {
      final art = kAlbums.where((a) => a.genre == g).firstOrNull?.art;
      return Pressable(
        onTap: () => onPick(g),
        child: Container(
          height: 104,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: _genreColours[g] ?? C.surface2, borderRadius: BorderRadius.circular(10)),
          child: Stack(
            children: [
              Positioned(
                left: 12,
                bottom: 10,
                right: 44,
                child: Text(g, style: T.display(17, color: Colors.white)),
              ),
              if (art != null)
                Positioned(
                  right: -12,
                  top: -6,
                  child: Transform.rotate(
                    angle: 0.42,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4))],
                      ),
                      child: CoverArt(spec: art, size: 62, radius: 3),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHead('Browse categories'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.pad),
          child: TileGrid(minTileWidth: 230, maxColumns: 4, children: [for (final g in kGenres) tile(g)]),
        ),
      ],
    );
  }
}
