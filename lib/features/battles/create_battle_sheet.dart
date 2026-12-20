import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../core/theme.dart';
import '../../data/cities.dart';
import '../../data/mock.dart';
import '../../data/free_music.dart';
import '../../data/models.dart';
import '../../data/music.dart';
import '../../data/player.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/preview_button.dart';

/// Start a battle. Songs and albums come from Apple's search (anything, including Pakistani
/// music); artists and genres from the built-in list. [preset] fills the first side.
Future<void> showCreateBattle(
  BuildContext context, {
  Side? preset,
  BattleKind? kind,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (_) => _CreateBattleSheet(preset: preset, kind: kind),
  ).whenComplete(() {
    // Never leave a preview playing after the sheet is gone.
    if (context.mounted) {
      ProviderScope.containerOf(context, listen: false).read(previewPlayerProvider.notifier).stop();
    }
  });
}

const _kinds = [
  BattleKind.song,
  BattleKind.album,
  BattleKind.artist,
  BattleKind.genre,
];

List<Side> _catalogue(BattleKind k) => switch (k) {
  BattleKind.artist => [
    for (final a in kArtists) Side(a.name, a.genre, a.art, preview: a.preview),
  ],
  BattleKind.genre => [
    for (final g in kGenres) Side(g, 'Genre', ArtSpec.fromId('genre-$g')),
  ],
  _ => const [],
};

class _CreateBattleSheet extends ConsumerStatefulWidget {
  const _CreateBattleSheet({this.preset, this.kind});
  final Side? preset;
  final BattleKind? kind;

  @override
  ConsumerState<_CreateBattleSheet> createState() => _CreateBattleSheetState();
}

class _CreateBattleSheetState extends ConsumerState<_CreateBattleSheet> {
  late BattleKind _kind = widget.kind ?? BattleKind.song;
  final _sides = <Side?>[null, null];
  int _slot = 0; // which side the next pick fills
  bool _cityOnly = false;
  bool _busy = false;

  final _query = TextEditingController();
  Timer? _debounce;
  String _q = '';
  final _albumPreviews = <int, Future<String?>>{};

  bool get _searching => _kind == BattleKind.song || _kind == BattleKind.album;

  @override
  void initState() {
    super.initState();
    if (widget.preset != null) {
      _sides[0] = widget.preset;
      _slot = 1;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _setKind(int i) => setState(() {
    _kind = _kinds[i];
    _sides[0] = null;
    _sides[1] = null;
    _slot = 0;
    _query.clear();
    _q = '';
  });

  void _onType(String v) {
    _debounce?.cancel();
    // Wait for a pause in typing so the free search is not called on every letter.
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _q = v.trim());
    });
  }

  void _pick(Side s, {Track? track}) {
    final other = _sides[1 - _slot];
    if (other != null && other.name == s.name && other.sub == s.sub) {
      toast(context, 'Pick something different for the other side.');
      return;
    }
    if (track != null && track.isAlbum) {
      _albumPreviews[track.id] ??= albumPreview(track);
    }
    if (track != null && !track.isAlbum && s.fullUrl == null) _attachFullSong(track);
    setState(() {
      _sides[_slot] = s;
      if (_sides[1 - _slot] == null) {
        _slot = 1 - _slot;
      } else {
        // Both sides are set: put the results away so Start is right there.
        _query.clear();
        _q = '';
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  /// If the artist put this song on Audius themselves, the battle plays it in full.
  Future<void> _attachFullSong(Track t) async {
    final full = await findFullSong(t.title, t.artist, seconds: t.seconds);
    if (full == null || !mounted) return;
    final i = _sides.indexWhere((x) => x?.itunes == t.id);
    if (i < 0) return;
    setState(() => _sides[i] = _sides[i]!.withFull('audius', full.id));
    toast(context, 'Full song found on Audius for ${t.title}.');
  }

  /// Albums from search get their preview just before the battle starts.
  Future<Side> _withPreview(Side s) async {
    if (s.preview != null || s.itunes == null || _kind != BattleKind.album) {
      return s;
    }
    final url = await (_albumPreviews[s.itunes!] ??= albumPreview(
      Track(id: s.itunes!, title: s.name, artist: s.sub, isAlbum: true),
    )).timeout(const Duration(seconds: 8), onTimeout: () => null);
    return url == null
        ? s
        : Side(s.name, s.sub, s.art, preview: url, itunes: s.itunes);
  }

  Future<void> _start() async {
    if (_busy) return;
    final a = _sides[0], b = _sides[1];
    if (a == null || b == null) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final city = ref.read(myCityProvider);
    try {
      final sa = await _withPreview(a), sb = await _withPreview(b);
      await ref
          .read(battlesProvider.notifier)
          .add(
            Battle(
              id: 'u${DateTime.now().millisecondsSinceEpoch}',
              kind: _kind,
              a: sa,
              b: sb,
              votesA: 0,
              votesB: 0,
              endsAt: DateTime.now().add(const Duration(hours: 24)),
              createdAt: DateTime.now(),
              createdBy: ref.read(personProvider).id,
              city: _cityOnly && city != null ? city : null,
            ),
          );
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _busy = false);
      toastOn(
        messenger,
        e.code == 'P0001'
            ? e.message // a rate limit, worded by the database
            : e.code == '42501'
                ? 'You can start up to 10 battles a day. Try again tomorrow.'
                : 'Could not start the battle. Try again.',
      );
      return;
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      toastOn(messenger, 'Could not start the battle. Check your connection.');
      return;
    }
    navigator.pop();
    toastOn(messenger, 'Battle started. It runs for 24 hours.');
  }

  @override
  Widget build(BuildContext context) {
    final ready = _sides[0] != null && _sides[1] != null;
    final myCity = ref.watch(myCityProvider);
    final canCityOnly = myCity != null && kBattleCities.contains(myCity);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.92,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 10, bottom: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: C.faint,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: S.pad),
                  child: Text('New battle', style: T.display(30)),
                ),
                const SizedBox(height: 18),
                Tabs(
                  labels: const ['Song', 'Album', 'Artist', 'Genre'],
                  index: _kinds.indexOf(_kind),
                  onChanged: _setKind,
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: S.pad),
                  child: Row(
                    children: [
                      Expanded(child: _slotBox(0, C.ember)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text('VS', style: T.display(14, color: C.muted)),
                      ),
                      Expanded(child: _slotBox(1, C.cobalt)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (_searching) ..._searchArea() else _catalogueRow(),
                if (canCityOnly) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: S.pad),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Only $myCity votes',
                                style: T.body(15, w: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Everyone can still see the result.',
                                style: T.body(13, color: C.muted),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _cityOnly,
                          onChanged: (v) => setState(() => _cityOnly = v),
                          activeTrackColor: C.accent,
                          activeThumbColor: C.onAccent,
                          inactiveTrackColor: C.surface2,
                          inactiveThumbColor: C.muted,
                          trackOutlineColor: WidgetStateProperty.all(C.line),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: S.pad),
                  child: Opacity(
                    opacity: ready && !_busy ? 1 : 0.35,
                    child: Btn(
                      _busy ? 'Starting…' : 'Start the battle',
                      expand: true,
                      haptic: true,
                      onTap: ready && !_busy ? _start : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One side of the battle: tap to make it the one the next pick fills.
  Widget _slotBox(int i, Color color) {
    final s = _sides[i];
    final active = _slot == i;
    return Pressable(
      onTap: () => setState(() => _slot = i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 76,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: C.bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? color : C.line,
            width: active ? 2 : 1,
          ),
        ),
        child: s == null
            ? Center(
                child: Text(
                  i == 0 ? 'First side' : 'Second side',
                  style: T.body(
                    14,
                    color: active ? color : C.muted,
                    w: FontWeight.w700,
                  ),
                ),
              )
            : Row(
                children: [
                  CoverArt(spec: s.art, size: 58, radius: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(13, w: FontWeight.w700, h: 1.15),
                        ),
                        Text(
                          s.sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(12, color: C.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  List<Widget> _searchArea() {
    final albums = _kind == BattleKind.album;
    final results = _q.length < 2
        ? null
        : ref.watch(musicSearchProvider((q: _q, albums: albums)));
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c),
    );
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        child: TextField(
          controller: _query,
          onChanged: _onType,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => setState(() => _q = v.trim()),
          cursorColor: C.accent,
          style: T.body(16),
          decoration: InputDecoration(
            hintText: albums
                ? 'Search albums: Coke Studio, Talha Anjum…'
                : 'Search songs: Pasoori, Atif Aslam…',
            hintStyle: T.body(15, color: C.faint),
            prefixIcon: Icon(Icons.search, color: C.muted),
            filled: true,
            fillColor: C.bg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            enabledBorder: border(C.line),
            focusedBorder: border(C.ink),
          ),
        ),
      ),
      const SizedBox(height: 6),
      if (results == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(S.pad, 8, S.pad, 0),
          child: Text(
            'Type a name, then tap a result to put it on the ${_slot == 0 ? 'first' : 'second'} side. '
            'Tap play to hear 30 seconds.',
            style: T.body(13, color: C.muted),
          ),
        )
      else
        results.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: EqBars(height: 18)),
          ),
          error: (_, _) => Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 12, S.pad, 0),
            child: Text(
              'Search is not answering. Check your connection.',
              style: T.body(14, color: C.muted),
            ),
          ),
          data: (list) => list.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(S.pad, 12, S.pad, 0),
                  child: Text(
                    'Nothing found for "$_q". Try another spelling.',
                    style: T.body(14, color: C.muted),
                  ),
                )
              : Column(
                  children: [for (final t in list.take(15)) _resultRow(t)],
                ),
        ),
      if (results != null && _kind == BattleKind.song) ..._freeArea(),
    ];
  }

  /// Full songs that are free to play: Audius everywhere, Jamendo in the phone app.
  List<Widget> _freeArea() {
    Widget section(String title, AsyncValue<List<FreeTrack>> v) => v.maybeWhen(
          data: (list) => list.isEmpty
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(S.pad, 16, S.pad, 4),
                      child: Text(title, style: T.body(14, w: FontWeight.w700)),
                    ),
                    for (final t in list.take(8)) _freeRow(t),
                  ],
                ),
          orElse: () => const SizedBox.shrink(),
        );
    return [
      section('Full songs on Audius', ref.watch(audiusSearchProvider(_q))),
      if (jamendoOn) section('Free indie on Jamendo', ref.watch(jamendoSearchProvider(_q))),
    ];
  }

  Widget _freeRow(FreeTrack t) {
    final side = t.toSide();
    final chosen = _sides.any((s) => s?.src == side.src && s?.sid == side.sid);
    return Pressable(
      dim: true,
      onTap: () => _pick(side),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
        child: Row(
          children: [
            CoverArt(spec: side.art, size: 50, radius: 7),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.body(15, w: FontWeight.w700, color: chosen ? C.accent : C.ink)),
                  Row(
                    children: [
                      Flexible(
                        child: Text('${t.artist}${t.verified ? ' ✓' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(13, color: C.muted)),
                      ),
                      const SizedBox(width: 6),
                      FullSongTag(source: t.sourceLabel),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PreviewButton(
              url: t.streamUrl,
              size: 36,
              title: t.title,
              artist: t.artist,
              art: side.art,
              full: true,
              song: Song(side),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultRow(Track t) {
    final side = t.toSide();
    final chosen = _sides.any((s) => s?.itunes == t.id);
    return Pressable(
      dim: true,
      onTap: () => _pick(side, track: t),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
        child: Row(
          children: [
            CoverArt(spec: side.art, size: 50, radius: 7),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(
                      15,
                      w: FontWeight.w700,
                      color: chosen ? C.accent : C.ink,
                    ),
                  ),
                  Text(
                    [t.artist, if (t.year != null) '${t.year}'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(13, color: C.muted),
                  ),
                ],
              ),
            ),
            if (t.preview != null) ...[
              const SizedBox(width: 8),
              PreviewButton(url: t.preview, size: 36, title: t.title, artist: t.artist, art: side.art),
            ],
          ],
        ),
      ),
    );
  }

  Widget _catalogueRow() {
    final items = _catalogue(_kind);
    return SizedBox(
      height: 118,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: S.pad),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final s = items[i];
          final on = _sides.any((x) => x?.name == s.name);
          return Pressable(
            onTap: () => _pick(s),
            child: SizedBox(
              width: 78,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: on ? C.accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: CoverArt(spec: s.art, size: 70),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(12, color: on ? C.ink : C.muted, h: 1.15),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
