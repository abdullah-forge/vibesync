import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';
import 'bits.dart';

/// Where to hear all of a song we can only play a clip of: a search for it on the big music
/// services. Nothing but the song's name goes in the link, and only when the person taps it.
@visibleForTesting
List<({String name, Uri url})> fullSongLinks(String title, String artist) {
  final q = '$title $artist'.replaceAll(RegExp(r'[/\\\s]+'), ' ').trim();
  return [
    (name: 'YouTube Music', url: Uri.https('music.youtube.com', '/search', {'q': q})),
    (name: 'Spotify', url: Uri.https('open.spotify.com', '/search/$q')),
    (name: 'Apple Music', url: Uri.https('music.apple.com', '/search', {'term': q})),
    (name: 'YouTube', url: Uri.https('www.youtube.com', '/results', {'search_query': q})),
  ];
}

/// "Hear the full song": the places that have all of it, for songs we can only play 30 seconds of.
Future<void> showFullSongSheet(BuildContext context, {required String title, required String artist}) =>
    showModalBottomSheet<void>(
      context: context,
      // A sheet is cut at 9/16 of the screen by default, which hides the last rows in a short window.
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (sheetContext) => SafeArea(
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
              const SizedBox(height: 18),
              Text('Hear the full song', style: T.display(22)),
              const SizedBox(height: 6),
              Text([title, artist].where((s) => s.isNotEmpty).join(' · '),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: T.body(15, color: C.muted)),
              const SizedBox(height: 6),
              Text(
                'VibeSync can only play a 30 second clip of this one. These open a search for it, where you can hear all of it.',
                style: T.body(13, color: C.faint),
              ),
              const SizedBox(height: 10),
              for (final l in fullSongLinks(title, artist))
                Semantics(
                  button: true,
                  label: 'Search for it on ${l.name}',
                  child: Pressable(
                    haptic: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(launchUrl(l.url, mode: LaunchMode.externalApplication));
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Expanded(child: Text(l.name, style: T.body(17, w: FontWeight.w600))),
                          Icon(Icons.open_in_new_rounded, size: 18, color: C.muted),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
