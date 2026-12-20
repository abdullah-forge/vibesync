import 'package:flutter_test/flutter_test.dart';
import 'package:vibesync/data/free_music.dart';
import 'package:vibesync/data/links.dart';
import 'package:vibesync/data/models.dart';

Map<String, dynamic> audiusRow({
  String id = '0dm5kK6',
  String title = 'Talha Anjum - Desperation | Prod. by UMAIR (Official Audio)\r\n',
  String user = 'Talha Anjum',
  int duration = 258,
  bool streamable = true,
  bool gated = false,
}) =>
    {
      'id': id,
      'title': title,
      'duration': duration,
      'is_streamable': streamable,
      'is_stream_gated': gated,
      'artwork': {'480x480': 'https://val014.open-audio-validator.com/content/QmQhvHHQn6PDWkm4qyRn6L6gC6rvztVtR5fUrhzBuJqQWb/480x480.jpg'},
      'user': {'name': user, 'is_verified': false},
    };

void main() {
  group('titles', () {
    test('the uploader name and production notes are trimmed off', () {
      expect(cleanTitle('Talha Anjum - Desperation | Prod. by UMAIR (Official Audio)\r\n', 'Talha Anjum'), 'Desperation');
      expect(cleanTitle('Maand (Lyrics)', 'Someone'), 'Maand');
      expect(cleanTitle('   ', 'X'), '');
    });
  });

  group('Audius', () {
    test('a streamable track becomes a full song with a gateway cover', () {
      final t = audiusTrack(audiusRow())!;
      expect((t.title, t.artist, t.seconds), ('Desperation', 'Talha Anjum', 258));
      expect(t.art, 'https://creatornode.audius.co/content/QmQhvHHQn6PDWkm4qyRn6L6gC6rvztVtR5fUrhzBuJqQWb/480x480.jpg');
      expect(t.streamUrl, 'https://api.audius.co/v1/tracks/0dm5kK6/stream?app_name=VibeSync');
    });

    test('paid, hidden, tiny or broken tracks are left out', () {
      expect(audiusTrack(audiusRow(gated: true)), isNull);
      expect(audiusTrack(audiusRow(streamable: false)), isNull);
      expect(audiusTrack(audiusRow(duration: 12)), isNull);
      expect(audiusTrack(audiusRow(id: '../x')), isNull);
      expect(audiusTrack({'id': 'abc'}), isNull);
    });

    test('a battle side keeps the full song through a save and load', () {
      final side = audiusTrack(audiusRow())!.toSide();
      final back = Side.fromJson(side.toJson());
      expect((back.src, back.sid), ('audius', '0dm5kK6'));
      expect(back.fullUrl, 'https://api.audius.co/v1/tracks/0dm5kK6/stream?app_name=VibeSync');
      expect(back.playUrl, back.fullUrl);
      expect(back.art.url, side.art.url);
    });
  });

  group('Jamendo', () {
    test('a track row keeps its licence for the credit', () {
      final t = jamendoTrack({
        'id': '1532771',
        'name': 'Indie Song',
        'artist_name': 'Some Band',
        'duration': 201,
        'image': 'https://usercontent.jamendo.com/?type=album&id=123&width=300',
        'license_ccurl': 'http://creativecommons.org/licenses/by-nc-nd/3.0/',
      })!;
      expect(t.streamUrl, 'https://prod-1.storage.jamendo.com/?trackid=1532771&format=mp32');
      expect(t.art, isNotNull);
      expect(t.license, contains('creativecommons'));
    });

    test('Jamendo stays off without a client id', () {
      expect(jamendoOn, isFalse);
    });
  });

  group('sides from the server', () {
    test('an unknown source or a bad id is dropped, leaving the preview', () {
      final s = Side.fromJson({'name': 'A', 'src': 'spotify', 'sid': 'abc'});
      expect((s.src, s.sid, s.fullUrl), (null, null, null));
      final t = Side.fromJson({'name': 'A', 'src': 'audius', 'sid': '../../etc'});
      expect(t.fullUrl, isNull);
    });

    test('covers are accepted only from the three known hosts', () {
      expect(coverArtOrNull('https://creatornode.audius.co/content/QmAbc/480x480.jpg'), isNotNull);
      expect(coverArtOrNull('https://evil.example/x.jpg'), isNull);
      expect(coverArtOrNull('https://usercontent.jamendo.com/?type=album&id=1'), isNotNull);
    });
  });

  test('the same song uploaded again under the same name shows once', () {
    final a = audiusTrack(audiusRow(id: 'aaa1'))!;
    final b = audiusTrack(audiusRow(id: 'bbb2'))!;
    final c = audiusTrack(audiusRow(id: 'ccc3', title: 'Talha Anjum - Open Letter'))!;
    expect(dedupeTracks([a, b, c]).map((t) => t.id), ['aaa1', 'ccc3']);
  });

  group('full song matching', () {
    test('extracts Audius and Jamendo ids back from stream URLs', () {
      expect(fullSourceFromUrl(fullSongUrl('audius', '0dm5kK6')!), (src: 'audius', sid: '0dm5kK6'));
      expect(fullSourceFromUrl(fullSongUrl('jamendo', '1532771')!), (src: 'jamendo', sid: '1532771'));
      expect(fullSourceFromUrl('https://evil.example/v1/tracks/abc/stream'), isNull);
    });

    test('prefers the artist upload over a community upload', () {
      final community = audiusTrack(audiusRow(id: 'comm1', title: 'Talha Anjum - Desperation', user: 'FanPage'))!;
      final official = audiusTrack(audiusRow(id: 'off1', title: 'Desperation', user: 'Talha Anjum'))!;
      expect(pickFullSongMatch([community, official], 'Desperation', 'Talha Anjum')?.id, 'off1');
    });

    test('matches full community uploads while skipping remixes, covers, beats and short clips', () {
      final remix = audiusTrack(audiusRow(id: 'rmx1', title: 'The Weeknd - Blinding Lights (Remix)', user: 'DJ'))!;
      final cover = audiusTrack(audiusRow(id: 'cov1', title: 'The Weeknd - Blinding Lights [COVER]', user: 'S', duration: 200))!;
      final beat = audiusTrack(audiusRow(id: 'bt1', title: 'Beat Estilo After Hours #theweeknd', user: 'B', duration: 170))!;
      final pasoori = audiusTrack(audiusRow(
        id: 'pas1',
        title: 'Coke Studio _ Season 14 _ Pasoori _ Ali Sethi x Shae Gill(MP3_320K)',
        user: 'Shiva',
        duration: 276,
      ))!;
      final shortClip = audiusTrack(audiusRow(id: 'shr1', title: 'Pasoori Ali Sethi', user: 'U', duration: 40))!;

      expect(pickFullSongMatch([remix, cover], 'Blinding Lights', 'The Weeknd'), isNull);
      expect(pickFullSongMatch([beat], 'After Hours', 'The Weeknd'), isNull);
      expect(pickFullSongMatch([shortClip, pasoori], 'Pasoori', 'Ali Sethi & Shae Gill')?.id, 'pas1');
    });

    test('skips mash-ups, versus tracks and live versions that real Audius search returned', () {
      // Real hit for "Blinding Lights" by The Weeknd: two songs in one, not the song.
      final mashup = audiusTrack(audiusRow(
        id: 'msh1',
        title: 'Blinding Lights Take On Me (Retrofonik Mash-Up) - The Weeknd vs A-Ha',
        user: 'Clif Hunter',
        duration: 346,
      ))!;
      final live = audiusTrack(audiusRow(id: 'liv1', title: 'The Weeknd - Blinding Lights (Live)', user: 'X', duration: 250))!;
      final studio = audiusTrack(audiusRow(id: 'std1', title: 'The Weeknd - Blinding Lights', user: 'Y', duration: 200))!;
      expect(pickFullSongMatch([mashup, live], 'Blinding Lights', 'The Weeknd'), isNull);
      expect(pickFullSongMatch([mashup, live, studio], 'Blinding Lights', 'The Weeknd')?.id, 'std1');
    });

    test('skips an "(Edit)" that blends in another artist, a real hit for Blinding Lights', () {
      final edit = audiusTrack(audiusRow(
        id: 'edt1',
        title: 'Rezz x The Weeknd - Someone Else x Blinding Lights (Edit)',
        user: 'HaveBlue',
        duration: 260,
      ))!;
      expect(pickFullSongMatch([edit], 'Blinding Lights', 'The Weeknd'), isNull);
    });

    test('a word the song itself contains is not a reason to skip it', () {
      final forever = audiusTrack(audiusRow(id: 'lf1', title: 'Oasis - Live Forever', user: 'Z', duration: 280))!;
      expect(pickFullSongMatch([forever], 'Live Forever', 'Oasis')?.id, 'lf1');
    });

    // Real Audius hits for popular English songs, with the real length Apple gives for each.
    FreeTrack up(String id, String title, String user, int seconds) =>
        audiusTrack(audiusRow(id: id, title: title, user: user, duration: seconds))!;

    test('rejects an upload that is much shorter or longer than the real song', () {
      final partial = up('b1', 'Believer - Imagine Dragons', 'Moujii Parinda', 92);
      final hello = up('h1', 'Hello Adele', 'Jupiter Jayne', 164);
      final love = up('l1', 'Taylor Swift - Love Story', 'Adrian', 137);
      final african = up('s1', 'Taylor Swift - Shake It Off - (African Version) ft. Alex Boye', 'Student Radio', 238);
      expect(pickFullSongMatch([partial], 'Believer', 'Imagine Dragons', seconds: 204), isNull);
      expect(pickFullSongMatch([hello], 'Hello', 'Adele', seconds: 295), isNull);
      expect(pickFullSongMatch([love], 'Love Story', 'Taylor Swift', seconds: 235), isNull);
      expect(pickFullSongMatch([african], 'Shake It Off', 'Taylor Swift', seconds: 219), isNull);
    });

    test('without a known length the old behaviour stays (the length cannot be checked)', () {
      final partial = up('b1', 'Believer - Imagine Dragons', 'Moujii Parinda', 92);
      expect(pickFullSongMatch([partial], 'Believer', 'Imagine Dragons')?.id, 'b1');
    });

    test('rejects a title with many words the song does not have', () {
      final drums = up('q1', 'Queen Bohemian Rhapsody kikechacin (Bateria) & Chupetas de Boroncafon (2)', 'kikechacin', 349);
      final stay = up('t1', 'STAY WITH MY TRAGEDIES (Kid Laroi x Panic! at the Disco)', 'noodles', 137);
      expect(pickFullSongMatch([drums], 'Bohemian Rhapsody', 'Queen', seconds: 354), isNull);
      expect(pickFullSongMatch([stay], 'Stay', 'The Kid LAROI & Justin Bieber', seconds: 141), isNull);
    });

    test('still takes the right upload when length and title fit', () {
      final anti = up('a1', 'Anti-Hero - Taylor Swift', 'Arif Project', 200);
      final rolling = up('r1', 'Adele - Rolling In The Deep', 'mertpirlo', 234);
      final humble = up('u1', 'Kendrick Lamar - HUMBLE', 'Brotherswagg', 185);
      final pasoori = up('p1', 'Coke Studio _ Season 14 _ Pasoori _ Ali Sethi x Shae Gill(MP3_320K)', 'Shiva', 276);
      expect(pickFullSongMatch([anti], 'Anti-Hero', 'Taylor Swift', seconds: 200)?.id, 'a1');
      expect(pickFullSongMatch([rolling], 'Rolling in the Deep', 'Adele', seconds: 228)?.id, 'r1');
      expect(pickFullSongMatch([humble], 'HUMBLE.', 'Kendrick Lamar', seconds: 177)?.id, 'u1');
      expect(pickFullSongMatch([pasoori], 'Pasoori', 'Ali Sethi & Shae Gill', seconds: 284)?.id, 'p1');
    });

    test('skips a live tour recording that is only a few seconds longer than the studio song', () {
      final tour = up('tr1', 'Taylor Swift - You Belong With Me (From The Eras Tour)', 'Adrian', 245);
      final studio = up('tr2', 'Taylor Swift - You Belong With Me', 'Other', 232);
      expect(pickFullSongMatch([tour], 'You Belong With Me', 'Taylor Swift', seconds: 231), isNull);
      expect(pickFullSongMatch([tour, studio], 'You Belong With Me', 'Taylor Swift', seconds: 231)?.id, 'tr2');
    });

    test('a "(... Version)" label on the Apple title does not stop the match', () {
      // Real: Apple's first row for "shake it off" is "Shake It Off (Taylor's Version)".
      final shake = up('s2', '01. Taylor Swift - Shake It Off', 'Destiny7905', 221);
      expect(
        pickFullSongMatch([shake], "Shake It Off (Taylor's Version)", 'Taylor Swift', seconds: 219)?.id,
        's2',
      );
      expect(pickFullSongMatch([shake], 'Shake It Off (Radio Version) [feat. X]', 'Taylor Swift', seconds: 219)?.id, 's2');
    });

    test("the artist's own upload may differ in length a little more, but never be a snippet", () {
      final own = up('o1', 'Desperation', 'Talha Anjum', 270);
      final snippet = up('o2', 'Desperation', 'Talha Anjum', 45);
      expect(pickFullSongMatch([own], 'Desperation', 'Talha Anjum', seconds: 258)?.id, 'o1');
      expect(pickFullSongMatch([snippet], 'Desperation', 'Talha Anjum', seconds: 258), isNull);
    });
  });
}
