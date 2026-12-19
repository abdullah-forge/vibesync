import '../ui/cover_art.dart';
import 'cities.dart';
import 'models.dart';

/// Demo data for the UI. Everything here is replaced by Supabase and
/// MusicBrainz responses once the backend exists. The shapes in
/// `models.dart` are the contract.

const kGenres = ['Alternative', 'Hip-Hop', 'Indie', 'Pop', 'R&B', 'Electronic', 'Rock', 'Desi'];

const kAlbums = <Album>[
  Album('after-hours', 'After Hours', 'The Weeknd', 'R&B', 2020, ArtSpec(0, 0, 3, '78570bea-2a26-467c-a3db-c52723ceb394'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/77/c1/c7/77c1c7dd-0a25-932e-a15e-e73e333e9672/mzaf_5894519604259432400.plus.aac.p.m4a'),
  Album('future-nostalgia', 'Future Nostalgia', 'Dua Lipa', 'Pop', 2020, ArtSpec(5, 6, 5, 'aa366795-92d7-4d67-91fa-6741f82a4858'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/a2/2e/fc/a22efc79-1416-9d37-0d19-eb0acd0fb971/mzaf_10360098703540032316.plus.aac.p.m4a'),
  Album('midnights', 'Midnights', 'Taylor Swift', 'Pop', 2022, ArtSpec(2, 7, 2, '0dcc84fb-c592-46e9-ba92-a52bb44dd553'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/e8/3d/a6/e83da665-dc67-5d12-1bcb-92b2cbff0eb2/mzaf_8022777830254348609.plus.aac.p.m4a'),
  Album('happier-than-ever', 'Happier Than Ever', 'Billie Eilish', 'Alternative', 2021, ArtSpec(1, 3, 4, '3ac5236a-3bd8-44c6-ab60-69b013594ae6'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/0a/57/c9/0a57c9db-8368-ad4b-1648-49a621650822/mzaf_6359646670728179887.plus.aac.p.m4a'),
  Album('currents', 'Currents', 'Tame Impala', 'Indie', 2015, ArtSpec(5, 9, 8, '08aa7a6c-3e43-4459-87b2-e47faf3a088a'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/ac/a5/07/aca5073f-d9c2-65a3-c71e-c6f32634908d/mzaf_8278254939935458321.plus.aac.p.m4a'),
  Album('am', 'AM', 'Arctic Monkeys', 'Indie', 2013, ArtSpec(7, 4, 6, 'a348ba2f-f8b3-4686-b928-e63d8d94d543'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/71/cb/ba/71cbbaa1-016b-0e73-dfc2-9f4ede9ddfc0/mzaf_16266777024198047150.plus.aac.p.m4a'),
  Album('igor', 'IGOR', 'Tyler, the Creator', 'Hip-Hop', 2019, ArtSpec(6, 6, 9, '0f1b9e07-b38b-4bba-9794-55e0924d7177')),
  Album('damn', 'DAMN.', 'Kendrick Lamar', 'Hip-Hop', 2017, ArtSpec(3, 0, 1, 'b88655ba-7469-48b8-a296-b9011ab73ef3'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/78/4c/b8/784cb89d-504b-c0ed-06c9-283aeb2a5c15/mzaf_11389245269113098382.plus.aac.p.m4a'),
  Album('tpab', 'To Pimp a Butterfly', 'Kendrick Lamar', 'Hip-Hop', 2015, ArtSpec(4, 2, 12, 'd9103c72-3807-4378-9ce7-b6f3e8fdd547'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/e5/5e/d0/e55ed0d4-7322-6e62-5628-2dd1bf9ecb1e/mzaf_14797433044280126864.plus.aac.p.m4a'),
  Album('blonde', 'Blonde', 'Frank Ocean', 'R&B', 2016, ArtSpec(6, 3, 7, '0da340a0-6ad7-4fc2-a272-6f94393a7831')),
  Album('ok-computer', 'OK Computer', 'Radiohead', 'Alternative', 1997, ArtSpec(3, 5, 3, 'b1392450-e666-3926-a536-22c65f834433'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/f1/ed/05/f1ed0562-876c-a84a-c4ff-70613135b818/mzaf_18061085714629562351.plus.aac.p.m4a'),
  Album('in-rainbows', 'In Rainbows', 'Radiohead', 'Alternative', 2007, ArtSpec(4, 1, 21, '6e335887-60ba-38f0-95af-fae7774336bf'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/a5/79/90/a579906e-5bc2-24a8-43b6-81d2a042eb18/mzaf_14665977354765177718.plus.aac.p.m4a'),
  Album('ram', 'Random Access Memories', 'Daft Punk', 'Electronic', 2013, ArtSpec(0, 4, 5, 'aa997ea0-2936-40bd-884d-3af8a0e064dc'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/f1/20/87/f12087fe-44df-d6fa-9fc6-5cd87d56cfef/mzaf_17737854447914578103.plus.aac.p.m4a'),
  Album('discovery', 'Discovery', 'Daft Punk', 'Electronic', 2001, ArtSpec(7, 1, 14, '48117b90-a16e-34ca-a514-19c702df1158'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/5d/93/d8/5d93d83f-ad1e-da4d-1d79-9937bdff24ec/mzaf_14396932211949300852.plus.aac.p.m4a'),
  Album('rumours', 'Rumours', 'Fleetwood Mac', 'Rock', 1977, ArtSpec(1, 8, 2, '416bb5e5-c7d1-3977-8fd7-7c9daf6c2be6'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/4f/69/e6/4f69e68c-224c-39ce-e80c-6015940fb338/mzaf_8292619002307513028.plus.aac.p.m4a'),
  Album('abbey-road', 'Abbey Road', 'The Beatles', 'Rock', 1969, ArtSpec(7, 8, 31, '9162580e-5df4-32de-80cc-f45a8d8a9b1d'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/97/b5/e4/97b5e459-d7e7-9806-2a87-96a760eca8ea/mzaf_16460868857902969803.plus.aac.p.m4a'),
  Album('mustt-mustt', 'Mustt Mustt', 'Nusrat Fateh Ali Khan', 'Desi', 1990, ArtSpec(2, 2, 6, 'eb722fee-1372-3ee2-8797-7cd0044a236e'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/a6/98/d0/a698d08b-cf9b-9df5-5962-fed484908d76/mzaf_6305023838369330767.plus.aac.p.m4a'),
  Album('chromakopia', 'CHROMAKOPIA', 'Tyler, the Creator', 'Hip-Hop', 2024, ArtSpec(6, 8, 4, 'ae229bdd-2179-440c-bc78-acf0952914d4'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/a4/88/d7/a488d754-dd83-7ae2-3163-5b878af0e7ce/mzaf_11646963309078405717.plus.aac.p.m4a'),
];

Album album(String id) => kAlbums.firstWhere((a) => a.id == id);

const kArtists = <Artist>[
  Artist('weeknd', 'The Weeknd', 'R&B', ArtSpec(0, 0, 11, '78570bea-2a26-467c-a3db-c52723ceb394'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/6f/c5/9e/6fc59e77-0a10-afce-f915-dae1016374a9/mzaf_15376176356786194413.plus.aac.p.m4a'),
  Artist('dua', 'Dua Lipa', 'Pop', ArtSpec(5, 6, 12, 'aa366795-92d7-4d67-91fa-6741f82a4858'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/b2/e6/65/b2e6650d-f69b-4516-b001-971260f588a1/mzaf_5174736518170331568.plus.aac.p.m4a'),
  Artist('taylor', 'Taylor Swift', 'Pop', ArtSpec(2, 7, 13, '0dcc84fb-c592-46e9-ba92-a52bb44dd553'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/db/e7/50/dbe750f6-2ca3-d653-06cc-d610343c8ccf/mzaf_2287096821380446766.plus.aac.p.m4a'),
  Artist('billie', 'Billie Eilish', 'Alternative', ArtSpec(1, 3, 14, '3ac5236a-3bd8-44c6-ab60-69b013594ae6'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/de/c3/e8/dec3e884-7237-9622-718a-12c5f48c5ca2/mzaf_3134455671785145822.plus.aac.p.m4a'),
  Artist('tame', 'Tame Impala', 'Indie', ArtSpec(5, 9, 15, '08aa7a6c-3e43-4459-87b2-e47faf3a088a'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/5a/fa/ee/5afaeef8-19c0-ee84-a424-c19940bd662b/mzaf_17695264061239760056.plus.aac.p.m4a'),
  Artist('arctic', 'Arctic Monkeys', 'Indie', ArtSpec(7, 4, 16, 'a348ba2f-f8b3-4686-b928-e63d8d94d543'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/71/cb/ba/71cbbaa1-016b-0e73-dfc2-9f4ede9ddfc0/mzaf_16266777024198047150.plus.aac.p.m4a'),
  Artist('tyler', 'Tyler, the Creator', 'Hip-Hop', ArtSpec(6, 6, 17, '0f1b9e07-b38b-4bba-9794-55e0924d7177'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/3a/be/21/3abe214f-5e59-6690-37c6-720b5bec0945/mzaf_9415324263871079281.plus.aac.p.m4a'),
  Artist('kendrick', 'Kendrick Lamar', 'Hip-Hop', ArtSpec(3, 0, 18, 'b88655ba-7469-48b8-a296-b9011ab73ef3'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/e0/1d/98/e01d9881-0953-f0ed-b03d-3a4bd6f3c769/mzaf_8283505998481315852.plus.aac.p.m4a'),
  Artist('frank', 'Frank Ocean', 'R&B', ArtSpec(6, 3, 19, '0da340a0-6ad7-4fc2-a272-6f94393a7831'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/7e/a3/11/7ea311f5-790a-84ec-3cae-940f89599e62/mzaf_14067239133136508975.plus.aac.p.m4a'),
  Artist('radiohead', 'Radiohead', 'Alternative', ArtSpec(3, 5, 20, 'b1392450-e666-3926-a536-22c65f834433'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/cd/65/58/cd6558df-2ba2-6f8e-25a0-d2db94494f74/mzaf_5583409847288875892.plus.aac.p.m4a'),
  Artist('daft', 'Daft Punk', 'Electronic', ArtSpec(0, 4, 22, 'aa997ea0-2936-40bd-884d-3af8a0e064dc'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/5d/93/d8/5d93d83f-ad1e-da4d-1d79-9937bdff24ec/mzaf_14396932211949300852.plus.aac.p.m4a'),
  Artist('nusrat', 'Nusrat Fateh Ali Khan', 'Desi', ArtSpec(2, 2, 23, 'eb722fee-1372-3ee2-8797-7cd0044a236e'), preview: 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/9b/c2/5f/9bc25f32-6142-91fc-97be-390edce1d03c/mzaf_16939188796824679141.plus.aac.p.m4a'),
];

Artist artist(String name) => kArtists.firstWhere((a) => a.name == name,
    orElse: () => Artist(name, name, '', ArtSpec.fromId(name)));

/// Album ids, most played this week first.
const kTrending = [
  'chromakopia', 'blonde', 'currents', 'after-hours', 'ok-computer',
  'mustt-mustt', 'am', 'future-nostalgia',
];

// ------------------------------------------------------------------ people

const me = Person('me', 'Abdullah', 'abdullah', 'The Night Listener', 0);
const ammad = Person('ammad', 'Ammad', 'ammad', 'The Beat Hunter', 4);
const hira = Person('hira', 'Hira', 'hira.m', 'The Old Soul', 3);
const zain = Person('zain', 'Zain', 'zainu', 'The Explorer', 1);
const mahnoor = Person('mahnoor', 'Mahnoor', 'mahnoor', 'The Crate Digger', 2);
const bilal = Person('bilal', 'Bilal', 'bilal.k', 'The Old Soul', 5);

/// What I'm listening to, as a share candidate.
final myNowPlaying = (album: album('blonde'), track: 'Nights');

// ------------------------------------------------------------------ my soundprint

const myGenres = {
  'Alternative': 34,
  'Hip-Hop': 27,
  'Indie': 21,
  'R&B': 11,
  'Electronic': 7,
};

/// Plays per hour of day, 00 to 23. Peaks late at night.
const myHours = [
  62, 40, 22, 9, 4, 3, 6, 10, 14, 16, 18, 20,
  24, 22, 21, 23, 27, 30, 34, 41, 52, 66, 78, 72,
];

const myTopArtists = ['Tame Impala', 'Kendrick Lamar', 'Radiohead', 'Frank Ocean', 'Arctic Monkeys'];
const myTopTracks = [
  ('The Less I Know the Better', 'Tame Impala', 'currents'),
  ('Nights', 'Frank Ocean', 'blonde'),
  ('Do I Wanna Know?', 'Arctic Monkeys', 'am'),
  ('Reckoner', 'Radiohead', 'in-rainbows'),
  ('HUMBLE.', 'Kendrick Lamar', 'damn'),
];

// ------------------------------------------------------------------ friends listening

typedef Listening = ({Person who, String track, String artist, Album album, bool live, String ago});

final friendsListening = <Listening>[
  (who: ammad, track: 'Maroon', artist: 'Taylor Swift', album: album('midnights'), live: true, ago: 'now'),
  (who: hira, track: 'Self Control', artist: 'Frank Ocean', album: album('blonde'), live: true, ago: 'now'),
  (who: zain, track: 'Do I Wanna Know?', artist: 'Arctic Monkeys', album: album('am'), live: false, ago: '4m'),
  (who: mahnoor, track: 'The Less I Know the Better', artist: 'Tame Impala', album: album('currents'), live: false, ago: '12m'),
  (who: bilal, track: 'Mustt Mustt', artist: 'Nusrat Fateh Ali Khan', album: album('mustt-mustt'), live: false, ago: '1h'),
];

// ------------------------------------------------------------------ battles

List<Battle> seedBattles() {
  final now = DateTime.now();
  Side al(String id) {
    final a = album(id);
    return Side(a.title, a.artist, a.art, preview: a.preview);
  }

  Side ar(String name) {
    final a = artist(name);
    return Side(a.name, a.genre, a.art, preview: a.preview);
  }

  return [
    Battle(
      id: 'b1',
      kind: BattleKind.album,
      a: al('after-hours'),
      b: al('future-nostalgia'),
      votesA: 1842,
      votesB: 1610,
      endsAt: now.add(const Duration(hours: 6, minutes: 42, seconds: 10)),
    ),
    Battle(
      id: 'b2',
      kind: BattleKind.artist,
      a: ar('Kendrick Lamar'),
      b: ar('Tyler, the Creator'),
      votesA: 2310,
      votesB: 2044,
      endsAt: now.add(const Duration(days: 1, hours: 3)),
    ),
    Battle(
      id: 'b3',
      kind: BattleKind.genre,
      a: const Side('Hip-Hop', 'Genre', ArtSpec(3, 0, 40)),
      b: const Side('Pop', 'Genre', ArtSpec(5, 6, 41)),
      votesA: 5120,
      votesB: 4873,
      endsAt: now.add(const Duration(days: 2, hours: 9)),
    ),
    Battle(
      id: 'b4',
      kind: BattleKind.album,
      a: al('ok-computer'),
      b: al('in-rainbows'),
      votesA: 980,
      votesB: 1204,
      endsAt: now.add(const Duration(days: 3, hours: 1)),
    ),
    // A full song (Talha Anjum's own Audius upload) against an Apple preview.
    Battle(
      id: 'b7',
      kind: BattleKind.song,
      a: const Side(
        'Desperation',
        'Talha Anjum',
        ArtSpec(3, 4, 71, null, 'https://creatornode.audius.co/content/QmQhvHHQn6PDWkm4qyRn6L6gC6rvztVtR5fUrhzBuJqQWb/480x480.jpg'),
        src: 'audius',
        sid: '0dm5kK6',
      ),
      b: const Side(
        'Rangeen',
        'Hasan Raheem, Izzchughtai & Umair',
        ArtSpec(5, 1, 72, null,
            'https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/7e/dc/91/7edc91ed-ab70-a075-c06c-825ac5386f46/1200220101269.jpg/600x600bb.jpg'),
        preview:
            'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/de/a2/0f/dea20f9a-cf1e-2dc4-0a69-ce8e4aa53255/mzaf_2701985876787534159.plus.aac.p.m4a',
        itunes: 6810991366,
      ),
      votesA: 132,
      votesB: 141,
      endsAt: now.add(const Duration(days: 2, hours: 9)),
    ),
    Battle(
      id: 'b6',
      kind: BattleKind.album,
      a: al('mustt-mustt'),
      b: al('rumours'),
      votesA: 214,
      votesB: 97,
      endsAt: now.add(const Duration(days: 5, hours: 3)),
      city: 'Lahore',
    ),
    Battle(
      id: 'b5',
      kind: BattleKind.album,
      a: al('currents'),
      b: al('am'),
      votesA: 1511,
      votesB: 1390,
      endsAt: now.add(const Duration(days: 4, hours: 14)),
    ),
  ];
}

typedef Voter = ({int rank, String name, int votes, int tone, bool me});

const weeklyVoters = <Voter>[
  (rank: 1, name: 'Mahnoor', votes: 128, tone: 2, me: false),
  (rank: 2, name: 'Ammad', votes: 117, tone: 4, me: false),
  (rank: 3, name: 'Abdullah', votes: 96, tone: 0, me: true),
  (rank: 4, name: 'Hira', votes: 88, tone: 3, me: false),
  (rank: 5, name: 'Zain', votes: 71, tone: 1, me: false),
  (rank: 6, name: 'Bilal', votes: 54, tone: 5, me: false),
];

// ------------------------------------------------------------------ feed

List<Post> seedFeed() => [
      Post(
        id: 'p1',
        author: hira,
        kind: PostKind.nowPlaying,
        album: album('blonde'),
        track: 'Self Control',
        text: 'That last minute, every time.',
        ago: '2m',
        live: true,
        reactions: const {'Fire': 12, 'Repeat': 8, 'Skip': 0},
      ),
      Post(
        id: 'p2',
        author: ammad,
        kind: PostKind.recommend,
        album: album('mustt-mustt'),
        text: 'Headphones, lights off. You will thank me.',
        ago: '38m',
        reactions: const {'Fire': 6, 'Repeat': 3, 'Skip': 1},
      ),
      Post(
        id: 'p3',
        author: mahnoor,
        kind: PostKind.discussion,
        text: 'Best opening track on an album. One answer each, no \u201cit depends\u201d.',
        ago: '1h',
        replies: 24,
        reactions: const {'Fire': 9, 'Repeat': 0, 'Skip': 0},
      ),
      Post(
        id: 'p4',
        author: zain,
        kind: PostKind.vote,
        text: 'Kendrick Lamar over Tyler, the Creator',
        ago: '2h',
        reactions: const {'Fire': 2, 'Repeat': 0, 'Skip': 4},
      ),
      Post(
        id: 'p5',
        author: bilal,
        kind: PostKind.recommend,
        album: album('in-rainbows'),
        text: 'Played it start to finish on the bus. Zero skips.',
        ago: '3h',
        reactions: const {'Fire': 14, 'Repeat': 5, 'Skip': 0},
      ),
    ];

// ------------------------------------------------------------------ matches

final matches = <Match>[
  Match(ammad, 87, 8, 5, 12,
      ['Tame Impala', 'Arctic Monkeys', 'Kendrick Lamar', 'Frank Ocean', 'Radiohead', 'Tyler, the Creator'],
      const {'Alternative': 30, 'Hip-Hop': 29, 'Indie': 22, 'R&B': 12, 'Electronic': 7}),
  Match(mahnoor, 79, 7, 5, 10,
      ['Tame Impala', 'Radiohead', 'Frank Ocean', 'Arctic Monkeys', 'Daft Punk'],
      const {'Alternative': 31, 'Indie': 26, 'Hip-Hop': 22, 'R&B': 13, 'Electronic': 8}),
  Match(hira, 74, 6, 4, 8,
      ['Frank Ocean', 'Radiohead', 'The Weeknd', 'Tame Impala'],
      const {'R&B': 33, 'Alternative': 28, 'Pop': 20, 'Indie': 12, 'Rock': 7}),
  Match(zain, 63, 5, 3, 6,
      ['Arctic Monkeys', 'Tyler, the Creator', 'Kendrick Lamar'],
      const {'Indie': 38, 'Hip-Hop': 30, 'Rock': 17, 'Alternative': 10, 'Pop': 5}),
  Match(bilal, 41, 2, 2, 3,
      ['Radiohead', 'Daft Punk'],
      const {'Desi': 36, 'Rock': 28, 'Alternative': 14, 'Electronic': 12, 'Pop': 10}),
];

// ------------------------------------------------------------------ cities (demo)

const demoCityWar = <CityWar>[
  (city: 'Lahore', votes: 412, voters: 38),
  (city: 'Karachi', votes: 388, voters: 41),
  (city: 'Islamabad', votes: 241, voters: 22),
  (city: 'Faisalabad', votes: 96, voters: 9),
  (city: 'Multan', votes: 61, voters: 7),
];

/// Made-up but steady city split for a demo battle: the same battle always shows the same numbers.
List<CitySplit> demoCitySplit(String battleId, int total) {
  var h = 7;
  for (final c in battleId.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  final shares = {'Lahore': 0.38, 'Karachi': 0.32, 'Islamabad': 0.18, 'Faisalabad': 0.12};
  final leaning = [0.62, 0.44, 0.55, 0.38];
  var i = 0;
  final rows = <CitySplit>[];
  for (final e in shares.entries) {
    final n = (total * e.value).round();
    if (n < 3) {
      i++;
      continue;
    }
    final flip = (h >> i) & 1 == 1;
    final a = (n * (flip ? 1 - leaning[i] : leaning[i])).round();
    rows.add((city: e.key, votesA: a, votesB: n - a));
    i++;
  }
  return rows;
}
