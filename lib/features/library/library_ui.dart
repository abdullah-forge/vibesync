import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../data/library.dart';
import '../../data/player.dart';
import '../../ui/bits.dart';
import '../../ui/cover_art.dart';
import '../../ui/mini_player.dart';
import '../player/now_playing_screen.dart' show clock;

// ---------------------------------------------------------------- heart

/// The heart. Filled accent when the song is liked; a short pop when you tap it.
class LikeButton extends ConsumerStatefulWidget {
  const LikeButton({super.key, required this.song, this.size = 24, this.color});
  final Song song;
  final double size;

  /// The colour of the empty heart; the full one is always the accent.
  final Color? color;

  @override
  ConsumerState<LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends ConsumerState<LikeButton> {
  var _pop = false;

  Future<void> _tap() async {
    final wasLiked = ref.read(libraryProvider).likes(widget.song);
    final messenger = ScaffoldMessenger.of(context);
    if (!wasLiked) setState(() => _pop = true);
    final problem = await ref.read(libraryProvider.notifier).toggleLike(widget.song);
    if (problem != null) {
      toastOn(messenger, problem);
    } else if (!wasLiked) {
      final n = ref.read(libraryProvider).liked.length;
      toastOn(
        messenger,
        n == 1
            ? 'Your first liked song. Find it in You.'
            : n == 10
            ? 'Ten liked songs. That earns a badge in You.'
            : 'Added to Liked songs',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final liked = ref.watch(libraryProvider.select((l) => l.likes(widget.song)));
    if (!widget.song.savable) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: liked ? 'Remove from Liked songs' : 'Add to Liked songs',
      child: Pressable(
        haptic: true,
        onTap: _tap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: _pop ? 1.25 : 1),
            duration: const Duration(milliseconds: 140),
            onEnd: () {
              if (_pop && mounted) setState(() => _pop = false);
            },
            builder: (_, s, child) => Transform.scale(scale: s, child: child),
            child: Icon(
              liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: widget.size,
              color: liked ? C.accent : (widget.color ?? C.muted),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sheets

Widget _grabber() => Center(
  child: Container(
    width: 38,
    height: 4,
    decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
  ),
);

Future<R?> _sheet<R>(BuildContext context, Widget Function(BuildContext) body) => showModalBottomSheet<R>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  backgroundColor: C.surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
  builder: (c) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: body(c),
    ),
  ),
);

class _ActionRow extends StatelessWidget {
  const _ActionRow(this.icon, this.label, this.onTap, {this.color});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Pressable(
    dim: true,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 24, color: color ?? C.ink),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              label,
              style: T.body(16, color: color ?? C.ink, w: FontWeight.w500),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Copies a line about the song, with a link to the app, for pasting into a chat.
Future<void> copySongLink(BuildContext context, Song s) async {
  final url = Config.appUrl;
  final who = s.artist.isEmpty ? '' : ' by ${s.artist}';
  await Clipboard.setData(
    ClipboardData(text: 'Listening to "${s.title}"$who on VibeSync${url.isEmpty ? '' : ': $url'}'),
  );
  if (context.mounted) toast(context, 'Copied. Paste it in a chat.');
}

/// What you can do with one song: like it, put it in a playlist, play it next, share it.
/// From inside a playlist ([playlistId]), also take it out.
Future<void> showSongActions(BuildContext context, Song s, {String? playlistId}) => _sheet<void>(
  context,
  (sheet) => Consumer(
    builder: (_, ref, _) {
      final liked = ref.watch(libraryProvider.select((l) => l.likes(s)));
      final lib = ref.read(libraryProvider.notifier);
      final messenger = ScaffoldMessenger.of(context);
      void close() => Navigator.of(sheet).pop();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          _grabber(),
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 10),
            child: Row(
              children: [
                CoverArt(spec: s.art, size: 52, radius: 6),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(16, w: FontWeight.w600),
                      ),
                      Text(
                        s.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(14, color: C.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Rule(),
          if (s.savable) ...[
            _ActionRow(
              liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              liked ? 'Remove from Liked songs' : 'Add to Liked songs',
              () async {
                close();
                final problem = await lib.toggleLike(s);
                toastOn(messenger, problem ?? (liked ? 'Removed from Liked songs' : 'Added to Liked songs'));
              },
              color: liked ? C.accent : null,
            ),
            _ActionRow(Icons.playlist_add_rounded, 'Add to a playlist', () {
              close();
              showAddToPlaylist(context, s);
            }),
          ],
          _ActionRow(Icons.queue_music_rounded, 'Play next', () {
            close();
            ref.read(playerProvider.notifier).playNext(s);
            toastOn(messenger, 'Plays after this song');
          }),
          _ActionRow(Icons.ios_share_rounded, 'Share song', () {
            close();
            copySongLink(context, s);
          }),
          if (playlistId != null)
            _ActionRow(Icons.remove_circle_outline_rounded, 'Remove from this playlist', () async {
              close();
              final problem = await lib.remove(playlistId, s);
              if (problem != null) toastOn(messenger, problem);
            }, color: C.ember),
          const SizedBox(height: 8),
        ],
      );
    },
  ),
);

/// Pick a playlist for the song, or start a new one with it.
Future<void> showAddToPlaylist(BuildContext context, Song s) => _sheet<void>(
  context,
  (sheet) => Consumer(
    builder: (_, ref, _) {
      final lists = ref.watch(libraryProvider.select((l) => l.playlists));
      final lib = ref.read(libraryProvider.notifier);
      final messenger = ScaffoldMessenger.of(context);
      Future<void> addTo(String id, String name) async {
        Navigator.of(sheet).pop();
        final problem = await lib.add(id, s);
        toastOn(messenger, problem ?? 'Added to $name');
      }

      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            _grabber(),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 18, S.pad, 8),
              child: Text('Add to a playlist', style: T.display(20)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  _ActionRow(Icons.add_rounded, 'New playlist', () async {
                    final name = await askPlaylistName(sheet);
                    if (name == null) return;
                    final made = await lib.create(name);
                    if (made.id == null) {
                      toastOn(messenger, made.problem!);
                      return;
                    }
                    await addTo(made.id!, name.trim());
                  }, color: C.accent),
                  for (final p in lists)
                    Pressable(
                      dim: true,
                      onTap: p.has(s) ? null : () => addTo(p.id, p.name),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 8),
                        child: Row(
                          children: [
                            PlaylistCover(list: p, size: 48),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.body(16, w: FontWeight.w600),
                                  ),
                                  Text(
                                    p.has(s) ? 'Already in here' : songCount(p.songs.length),
                                    style: T.body(13, color: C.muted),
                                  ),
                                ],
                              ),
                            ),
                            if (p.has(s)) Icon(Icons.check_rounded, color: C.accent),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  ),
);

String songCount(int n) => n == 1 ? '1 song' : '$n songs';

/// Asks for a playlist name. Null when the person backs out.
Future<String?> askPlaylistName(BuildContext context, {String initial = '', String title = 'New playlist'}) =>
    showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (c) => _NameDialog(initial: initial, title: title),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial, required this.title});
  final String initial, title;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    if (_name.text.trim().isNotEmpty) Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c),
    );
    return AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(widget.title, style: T.display(19)),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: kMaxPlaylistName,
        textCapitalization: TextCapitalization.sentences,
        cursorColor: C.accent,
        style: T.body(16),
        onSubmitted: (_) => _done(),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Late night drives',
          hintStyle: T.body(16, color: C.faint),
          counterText: '',
          filled: true,
          fillColor: C.surface2,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          enabledBorder: border(C.line),
          focusedBorder: border(C.ink),
        ),
      ),
      actions: [
        Btn('Cancel', primary: false, small: true, onTap: () => Navigator.of(context).pop()),
        Btn('Save', small: true, onTap: _name.text.trim().isEmpty ? null : _done),
      ],
    );
  }
}

// ---------------------------------------------------------------- covers

/// The Liked songs tile: a heart on the accent.
class LikedCover extends StatelessWidget {
  const LikedCover({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size > 100 ? 12 : 6),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF9D85FF), C.accent, Color(0xFF4B2FC9)],
      ),
    ),
    child: Icon(Icons.favorite_rounded, color: Colors.white, size: size * 0.44),
  );
}

/// A playlist's tile: its first four covers, or one, or a note when it is empty.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover({super.key, required this.list, this.size = 56});
  final Playlist list;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(size > 100 ? 12 : 6);
    final arts = {for (final s in list.songs) s.art}.take(4).toList();
    if (arts.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: C.surface2, borderRadius: r),
        child: Icon(Icons.music_note_rounded, color: C.faint, size: size * 0.42),
      );
    }
    if (arts.length < 4) return CoverArt(spec: arts.first, size: size, radius: r.topLeft.x);
    final half = size / 2;
    return ClipRRect(
      borderRadius: r,
      child: SizedBox(
        width: size,
        height: size,
        child: Wrap(
          children: [for (final a in arts) CoverArt(spec: a, size: half, radius: 0)],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- lists

/// One song in a list. Tap plays the list from here; the dots open the song's actions.
class SongRow extends ConsumerWidget {
  const SongRow({super.key, required this.song, required this.queue, this.playlistId});
  final Song song;
  final List<Song> queue;
  final String? playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(playerProvider.select((p) => p != null && p.track.matchesUrl(song.url)));
    return Pressable(
      dim: true,
      onTap: () => ref.read(playerProvider.notifier).toggleSong(song, queue: queue),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(S.pad, 6, 4, 6),
        child: Row(
          children: [
            CoverArt(spec: song.art, size: 50, radius: 6),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(16, w: FontWeight.w600, color: playing ? C.accent : C.ink),
                  ),
                  Text(
                    [if (song.artist.isNotEmpty) song.artist, if (!song.full) 'Preview'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14, color: C.muted),
                  ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: 'More for ${song.title}',
              child: Pressable(
                dim: true,
                onTap: () => showSongActions(context, song, playlistId: playlistId),
                child: SizedBox(width: 44, height: 44, child: Icon(Icons.more_horiz_rounded, color: C.muted)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Liked songs (no [playlistId]) or one playlist: play, shuffle, and the songs.
class SongListScreen extends ConsumerWidget {
  const SongListScreen({super.key, this.playlistId});
  final String? playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final list = playlistId == null ? null : lib.playlist(playlistId!);
    if (playlistId != null && list == null) {
      // Deleted: go back.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
      return Scaffold(backgroundColor: C.bg);
    }
    final songs = list?.songs ?? lib.liked;
    final name = list?.name ?? 'Liked songs';
    final player = ref.read(playerProvider.notifier);

    Future<void> menu() async {
      final pick = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        backgroundColor: C.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              _grabber(),
              const SizedBox(height: 8),
              _ActionRow(Icons.edit_rounded, 'Rename', () => Navigator.of(c).pop('rename')),
              _ActionRow(
                Icons.delete_outline_rounded,
                'Delete playlist',
                () => Navigator.of(c).pop('delete'),
                color: C.ember,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (!context.mounted || list == null) return;
      final messenger = ScaffoldMessenger.of(context);
      if (pick == 'rename') {
        final n = await askPlaylistName(context, initial: list.name, title: 'Rename playlist');
        if (n == null) return;
        final problem = await ref.read(libraryProvider.notifier).rename(list.id, n);
        if (problem != null) toastOn(messenger, problem);
      } else if (pick == 'delete') {
        final sure = await showDialog<bool>(
          context: context,
          useRootNavigator: true,
          builder: (c) => AlertDialog(
            backgroundColor: C.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Text('Delete ${list.name}?', style: T.display(19)),
            content: Text('The songs stay in VibeSync; only this list goes.', style: T.body(15, color: C.muted)),
            actions: [
              Btn('Keep', primary: false, small: true, onTap: () => Navigator.of(c).pop(false)),
              Btn('Delete', small: true, color: C.ember, onColor: Colors.white, onTap: () => Navigator.of(c).pop(true)),
            ],
          ),
        );
        if (sure != true) return;
        final problem = await ref.read(libraryProvider.notifier).delete(list.id);
        toastOn(messenger, problem ?? 'Deleted ${list.name}');
      }
    }

    return Scaffold(
      backgroundColor: C.bg,
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
      appBar: AppBar(
        backgroundColor: C.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: C.accent),
        actions: [
          if (list != null)
            IconButton(
              tooltip: 'Playlist options',
              icon: Icon(Icons.more_horiz_rounded, color: C.accent),
              onPressed: menu,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          const SizedBox(height: 4),
          Center(child: list == null ? const LikedCover(size: 200) : PlaylistCover(list: list, size: 200)),
          const SizedBox(height: 18),
          Center(
            child: Text(name, textAlign: TextAlign.center, style: T.display(24)),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(songCount(songs.length), style: T.body(15, color: C.muted)),
          ),
          const SizedBox(height: 18),
          if (songs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              child: Row(
                children: [
                  Expanded(
                    child: Btn('Play', primary: false, expand: true, haptic: true, onTap: () => player.playList(songs)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Btn(
                      'Shuffle',
                      primary: false,
                      expand: true,
                      haptic: true,
                      onTap: () async {
                        final mixed = [...songs]..shuffle();
                        await player.playList(mixed);
                      },
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (songs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
              child: Text(
                list == null
                    ? 'Tap the heart on any song and it lands here.'
                    : 'Open any song\'s menu and pick "Add to a playlist".',
                textAlign: TextAlign.center,
                style: T.body(15, color: C.muted),
              ),
            )
          else
            for (final s in songs) SongRow(song: s, queue: songs, playlistId: playlistId),
        ],
      ),
    );
  }
}

/// Your music, for the You screen: Liked songs, your playlists and a way to start one.
class LibraryShelf extends ConsumerWidget {
  const LibraryShelf({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    Widget row(Widget cover, String title, String sub, VoidCallback onTap) => Pressable(
      dim: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
        child: Row(
          children: [
            cover,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(16, w: FontWeight.w600),
                  ),
                  Text(sub, style: T.body(14, color: C.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: C.faint),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHead('Your music'),
        row(
          const LikedCover(size: 56),
          'Liked songs',
          songCount(lib.liked.length),
          () => Navigator.of(context).push(pushRoute(const SongListScreen())),
        ),
        for (final p in lib.playlists)
          row(
            PlaylistCover(list: p, size: 56),
            p.name,
            songCount(p.songs.length),
            () => Navigator.of(context).push(pushRoute(SongListScreen(playlistId: p.id))),
          ),
        Pressable(
          dim: true,
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            final name = await askPlaylistName(context);
            if (name == null) return;
            final made = await ref.read(libraryProvider.notifier).create(name);
            if (made.problem != null) toastOn(messenger, made.problem!);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(6)),
                  child: Icon(Icons.add_rounded, color: C.accent, size: 28),
                ),
                const SizedBox(width: 14),
                Text(
                  'New playlist',
                  style: T.body(16, w: FontWeight.w600, color: C.accent),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Home's "Jump back in": the songs you played last, newest first, and the queue you left
/// last time, ready to pick up where it stopped. Hidden until you have played something.
class JumpBackIn extends ConsumerWidget {
  const JumpBackIn({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentSongsProvider);
    final player = ref.read(playerProvider.notifier);
    final playingNow = ref.watch(playerProvider.select((p) => p != null));
    final left = playingNow ? null : player.saved;
    if (recent.isEmpty && left == null) return const SizedBox.shrink();
    final leftSong = left?.queue[left.index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHead('Jump back in'),
        if (left != null && leftSong != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 14),
            child: Pressable(
              dim: true,
              onTap: player.resumeSaved,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: C.line),
                ),
                child: Row(
                  children: [
                    CoverArt(spec: leftSong.art, size: 48, radius: 6),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Continue ${leftSong.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.body(15, w: FontWeight.w700),
                          ),
                          Text(
                            [
                              if (leftSong.artist.isNotEmpty) leftSong.artist,
                              if (left.at > const Duration(seconds: 5)) 'from ${clock(left.at)}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.body(13, color: C.muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.play_circle_fill_rounded, size: 36, color: C.accent),
                  ],
                ),
              ),
            ),
          ),
        if (recent.isNotEmpty)
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: S.pad),
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final s = recent[i];
                return Pressable(
                  dim: true,
                  onTap: () => player.playList(recent, start: i),
                  child: SizedBox(
                    width: 140,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CoverArt(spec: s.art, size: 140, radius: 8),
                        const SizedBox(height: 8),
                        Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(14, w: FontWeight.w600)),
                        Text(
                          s.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(13, color: C.muted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
