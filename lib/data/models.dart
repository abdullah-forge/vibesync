import 'package:flutter/foundation.dart';

import '../ui/cover_art.dart';
import 'links.dart';

@immutable
class Album {
  const Album(this.id, this.title, this.artist, this.genre, this.year, this.art, {this.preview});
  final String id, title, artist, genre;
  final int year;
  final ArtSpec art;
  final String? preview; // a 30 second Apple preview of one of its songs
}

@immutable
class Artist {
  const Artist(this.id, this.name, this.genre, this.art, {this.preview});
  final String id, name, genre;
  final ArtSpec art;
  final String? preview;
}

@immutable
class Person {
  const Person(this.id, this.name, this.handle, this.persona, this.tone);
  final String id, name, handle, persona;
  final int tone;
}

// ------------------------------------------------------------------ battles

enum BattleKind { album, song, artist, genre }

extension BattleKindX on BattleKind {
  String get label => switch (this) {
        BattleKind.album => 'Album vs album',
        BattleKind.song => 'Song vs song',
        BattleKind.artist => 'Artist vs artist',
        BattleKind.genre => 'Genre vs genre',
      };
}

@immutable
class Side {
  const Side(this.name, this.sub, this.art, {this.preview, this.itunes, this.src, this.sid});
  final String name, sub;
  final ArtSpec art;

  /// Apple's 30 second preview, so people can listen before they vote.
  final String? preview;

  /// Apple's id for the song or album, when it came from search.
  final int? itunes;

  /// Where the full song lives ('audius' or 'jamendo') and its id there.
  final String? src, sid;

  /// The full-length song, when one of the free sources has it.
  String? get fullUrl => fullSongUrl(src, sid);

  /// What the play button plays: the full song when there is one, otherwise the preview.
  String? get playUrl => fullUrl ?? preview;

  factory Side.fromJson(Map<String, dynamic> j) {
    final src = j['src'] == 'audius' || j['src'] == 'jamendo' ? j['src'] as String : null;
    final sid = src != null && validSourceId(j['sid']) ? j['sid'] as String : null;
    return Side(
      j['name'] as String? ?? '',
      j['sub'] as String? ?? '',
      ArtSpec.fromJson(j),
      preview: applePreviewOrNull(j['preview']),
      itunes: (j['itunes'] as num?)?.toInt(),
      src: sid == null ? null : src,
      sid: sid,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'sub': sub,
        ...art.toJson(),
        if (preview != null) 'preview': preview,
        if (itunes != null) 'itunes': itunes,
        if (src != null && sid != null) ...{'src': src, 'sid': sid},
      };

  /// The same side with a full song attached.
  Side withFull(String source, String id) =>
      Side(name, sub, art, preview: preview, itunes: itunes, src: source, sid: id);
}

@immutable
class Battle {
  const Battle({
    required this.id,
    required this.kind,
    required this.a,
    required this.b,
    required this.votesA,
    required this.votesB,
    required this.endsAt,
    this.myVote,
    this.createdBy,
    this.createdAt,
    this.city,
  });

  final String id;
  final BattleKind kind;
  final Side a, b;
  final int votesA, votesB;
  final DateTime endsAt;
  final int? myVote; // 0 = a, 1 = b
  final String? createdBy; // user id, live mode only
  final DateTime? createdAt;
  final String? city; // null: everyone votes. A name: only people in that city vote.

  /// A row of the `battles` table. [myVote] comes from the caller's own `votes` row.
  factory Battle.fromRow(Map<String, dynamic> r, {int? myVote}) => Battle(
        id: r['id'] as String,
        kind: BattleKind.values.firstWhere((k) => k.name == r['kind'], orElse: () => BattleKind.album),
        a: Side.fromJson(Map<String, dynamic>.from(r['a'] as Map)),
        b: Side.fromJson(Map<String, dynamic>.from(r['b'] as Map)),
        votesA: (r['votes_a'] as num).toInt(),
        votesB: (r['votes_b'] as num).toInt(),
        endsAt: DateTime.parse(r['ends_at'] as String).toLocal(),
        myVote: myVote,
        createdBy: r['created_by'] as String?,
        createdAt: DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal(),
        city: r['city'] as String?,
      );

  /// A row that does not parse (a broken or hostile row) is skipped instead of breaking the list.
  static Battle? tryFromRow(Map<String, dynamic> r, {int? myVote}) {
    try {
      return Battle.fromRow(r, myVote: myVote);
    } catch (_) {
      return null;
    }
  }

  /// Whether someone living in [myCity] may vote here. Everyone can read the result.
  bool canVote(String? myCity) => city == null || city == myCity;

  bool get ended => !endsAt.isAfter(DateTime.now());

  /// Still open, not voted yet, and you live where it counts.
  bool votableBy(String? myCity) => !voted && !ended && canVote(myCity);

  /// "Album vs album", or "Album vs album · Lahore only".
  String get tag => city == null ? kind.label : '${kind.label} · $city only';

  int get total => votesA + votesB;
  double get fracA => total == 0 ? 0.5 : votesA / total;
  bool get voted => myVote != null;

  Battle copyWith({int? votesA, int? votesB, int? myVote}) => Battle(
        id: id,
        kind: kind,
        a: a,
        b: b,
        votesA: votesA ?? this.votesA,
        votesB: votesB ?? this.votesB,
        endsAt: endsAt,
        myVote: myVote ?? this.myVote,
        createdBy: createdBy,
        createdAt: createdAt,
        city: city,
      );
}

// ------------------------------------------------------------------ social

enum PostKind { nowPlaying, recommend, discussion, vote }

@immutable
class Post {
  const Post({
    required this.id,
    required this.author,
    required this.kind,
    required this.text,
    required this.ago,
    this.album,
    this.track,
    this.live = false,
    this.replies = 0,
    this.reactions = const {'Fire': 0, 'Repeat': 0, 'Skip': 0},
    this.mine = const {},
  });

  final String id, text, ago;
  final Person author;
  final PostKind kind;
  final Album? album;
  final String? track;
  final bool live;
  final int replies;
  final Map<String, int> reactions;
  final Set<String> mine;

  Post toggle(String label) {
    final on = mine.contains(label);
    return Post(
      id: id,
      author: author,
      kind: kind,
      text: text,
      ago: ago,
      album: album,
      track: track,
      live: live,
      replies: replies,
      reactions: {...reactions, label: reactions[label]! + (on ? -1 : 1)},
      mine: on ? ({...mine}..remove(label)) : {...mine, label},
    );
  }
}

@immutable
class Match {
  const Match(this.who, this.score, this.artists, this.genres, this.albums,
      this.sharedArtists, this.theirGenres);
  final Person who;
  final int score, artists, genres, albums;
  final List<String> sharedArtists;
  final Map<String, int> theirGenres;
}
