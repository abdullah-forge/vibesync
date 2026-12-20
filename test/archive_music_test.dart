import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vibesync/data/archive_music.dart';
import 'package:vibesync/data/free_music.dart';

const _by = 'http://creativecommons.org/licenses/by/4.0/';
const _nc = 'http://creativecommons.org/licenses/by-nc-sa/3.0/';

Map<String, dynamic> _doc(String id, {String? license = _by, Object? creator = 'Ann', String title = 'Song A'}) =>
    {'identifier': id, 'title': title, 'creator': creator, 'licenseurl': license};

Map<String, dynamic> _file(String name, String format, {String length = '200', String? track, String? title}) =>
    {'name': name, 'format': format, 'length': length, 'track': ?track, 'title': ?title};

void main() {
  group('licence labels', () {
    test('Creative Commons links become short credits', () {
      expect(ccLabel('http://creativecommons.org/licenses/by/4.0/'), 'CC BY 4.0');
      expect(ccLabel('https://creativecommons.org/licenses/by-sa/3.0/de/'), 'CC BY-SA 3.0');
      expect(ccLabel('http://creativecommons.org/licenses/by-nd/2.5/'), 'CC BY-ND 2.5');
      expect(ccLabel('http://creativecommons.org/publicdomain/zero/1.0/'), 'CC0');
      expect(ccLabel('http://creativecommons.org/publicdomain/mark/1.0/'), 'Public domain');
      expect(ccLabel('http://creativecommons.org/licenses/publicdomain/'), 'Public domain');
    });

    test('anything else has no label', () {
      expect(ccLabel(null), isNull);
      expect(ccLabel('All rights reserved'), isNull);
      expect(ccLabel('http://example.com/licenses/by/4.0/'), isNull);
      expect(ccLabel('http://creativecommons.org/licenses/made-up/4.0/'), isNull);
    });

    test('non-commercial licences are spotted whatever the order of the parts', () {
      expect(ccNonCommercial('http://creativecommons.org/licenses/by-nc/4.0/'), isTrue);
      expect(ccNonCommercial(_nc), isTrue);
      expect(ccNonCommercial('http://creativecommons.org/licenses/by-nd-nc/1.0/'), isTrue);
      expect(ccNonCommercial(_by), isFalse);
      expect(ccNonCommercial('http://creativecommons.org/licenses/by-sa/3.0/'), isFalse);
      expect(ccNonCommercial(null), isFalse);
    });
  });

  group('the search', () {
    test('keeps the words, drops operators and punctuation, and asks for open music only', () {
      final q = archiveQuery('Jazz AND "blue" (note) OR -x:y')!;
      expect(q.startsWith('(jazz AND blue AND note) AND mediatype:audio'), isTrue, reason: q);
      expect(q, contains('licenseurl:(*creativecommons*)'));
      expect(q, contains('-licenseurl:(*-nc*)'));
      expect(q, contains('collection:netlabels'));
      expect(q, contains('-collection:(librivoxaudio'));
    });

    test('nothing worth searching gives no query', () {
      expect(archiveQuery(''), isNull);
      expect(archiveQuery('a'), isNull);
      expect(archiveQuery('and or not'), isNull);
      expect(archiveQuery('"" ()'), isNull);
    });
  });

  group('picking the file', () {
    test('takes the first track, preferring 128 kbps, then VBR, never 64 kbps when there is better', () {
      final f = pickArchiveFile([
        _file('t2_128kb.mp3', '128Kbps MP3', track: '2'),
        _file('t1_64kb.mp3', '64Kbps MP3', track: '1'),
        _file('t1.mp3', 'VBR MP3', track: '1'),
        _file('t1_128kb.mp3', '128Kbps MP3', track: '1'),
        _file('cover.jpg', 'JPEG'),
      ]);
      expect(f!['name'], 't1_128kb.mp3');
    });

    test('falls back to VBR, then to 64 kbps, and ignores files that are not MP3', () {
      expect(pickArchiveFile([_file('a.mp3', 'VBR MP3'), _file('a_64kb.mp3', '64Kbps MP3')])!['name'], 'a.mp3');
      expect(pickArchiveFile([_file('a_64kb.mp3', '64Kbps MP3')])!['name'], 'a_64kb.mp3');
      expect(pickArchiveFile([_file('a.ogg', 'Ogg Vorbis'), _file('a.flac', 'Flac')]), isNull);
      expect(pickArchiveFile(const []), isNull);
    });

    test('a track number like 3/12 counts as 3', () {
      final f = pickArchiveFile([_file('b.mp3', '128Kbps MP3', track: '3/12'), _file('a.mp3', '128Kbps MP3', track: '2/12')]);
      expect(f!['name'], 'a.mp3');
    });
  });

  group('one track', () {
    test('is built with its credit, a link that survives spaces, and no database link', () {
      final t = archiveTrack(_doc('item_1'), _file('My Song (live).mp3', '128Kbps MP3', length: '3:12', title: '01 - Opening'))!;
      expect(t.source, FreeSource.archive);
      expect(t.title, 'Opening');
      expect(t.artist, 'Ann');
      expect(t.seconds, 192);
      expect(t.licenseLabel, 'CC BY 4.0');
      expect(t.streamUrl, 'https://archive.org/download/item_1/My%20Song%20(live).mp3');
      expect(t.pageUrl, 'https://archive.org/details/item_1');
      expect(t.savable, isFalse);
      final side = t.toSide();
      expect(side.src, isNull, reason: 'a battle side may only name Audius or Jamendo songs');
      expect(side.fullUrl, isNull);
    });

    test('plays as a whole song, credited, and cannot be saved', () {
      final s = archiveTrack(_doc('item_1'), _file('a.mp3', '128Kbps MP3'))!.toSong();
      expect(s.full, isTrue);
      expect(s.savable, isFalse);
      expect(s.url, 'https://archive.org/download/item_1/a.mp3');
      expect(s.credit, 'Ann · CC BY 4.0 · Internet Archive');
    });

    test('an Audius song still plays as before', () {
      const t = FreeTrack(source: FreeSource.audius, id: 'abc123', title: 'T', artist: 'A', seconds: 100);
      final s = t.toSong();
      expect(s.savable, isTrue);
      expect(s.credit, isNull);
      expect(s.url, 'https://api.audius.co/v1/tracks/abc123/stream?app_name=VibeSync');
    });

    test('the creator comes from the file, then the item, and a list is joined', () {
      expect(archiveTrack(_doc('i', creator: 'Item Artist'), _file('a.mp3', '128Kbps MP3'))!.artist, 'Item Artist');
      expect(archiveTrack(_doc('i', creator: ['A', 'B', 'C']), _file('a.mp3', '128Kbps MP3'))!.artist, 'A, B');
      final f = _file('a.mp3', '128Kbps MP3')..['creator'] = 'File Artist';
      expect(archiveTrack(_doc('i'), f)!.artist, 'File Artist');
    });

    test('is dropped when it cannot be played freely or credited', () {
      final ok = _file('a.mp3', '128Kbps MP3');
      expect(archiveTrack(_doc('i', creator: null), ok), isNull, reason: 'no creator to credit');
      expect(archiveTrack(_doc('i', license: null), ok), isNull, reason: 'no licence');
      expect(archiveTrack(_doc('i', license: 'All rights reserved'), ok), isNull);
      expect(archiveTrack(_doc('i', license: _nc), ok), isNull, reason: 'non-commercial');
      expect(archiveTrack(_doc('bad id!'), ok), isNull, reason: 'odd identifier');
      expect(archiveTrack(_doc('i'), null), isNull, reason: 'no MP3');
      expect(archiveTrack(_doc('i'), _file('a.mp3', '128Kbps MP3', length: '12')), isNull, reason: 'a clip, not a song');
      expect(archiveTrack(_doc('i'), _file('../a.mp3', '128Kbps MP3')), isNull, reason: 'path tricks');
      expect(archiveTrack(_doc('i', title: ' '), _file('a.mp3', '128Kbps MP3')), isNull, reason: 'no title');
    });
  });

  group('archiveSearch', () {
    final seen = <Uri>[];

    http.Client client({int searchStatus = 200, Object? throws}) => MockClient((req) async {
          seen.add(req.url);
          if (throws != null) throw throws;
          if (req.url.path == '/advancedsearch.php') {
            return http.Response(
              jsonEncode({
                'response': {
                  'docs': [
                    _doc('good1'),
                    _doc('nc1', license: _nc),
                    _doc('nocreator', creator: null),
                    _doc('broken'),
                    _doc('nofiles'),
                  ],
                },
              }),
              searchStatus,
            );
          }
          if (req.url.path == '/metadata/good1/files') {
            return http.Response(
              jsonEncode({
                'result': [
                  _file('a_64kb.mp3', '64Kbps MP3', track: '1', title: '01 - Song A'),
                  _file('a.mp3', '128Kbps MP3', track: '1', title: '01 - Song A'),
                  _file('cover.jpg', 'JPEG'),
                ],
              }),
              200,
            );
          }
          if (req.url.path == '/metadata/nofiles/files') return http.Response(jsonEncode({'result': <Object>[]}), 200);
          return http.Response('error', 500); // "broken", and anything unexpected
        });

    setUp(seen.clear);

    test('returns only what can be played and credited, and never asks about the rest', () async {
      final tracks = await archiveSearch('song a', client: client());
      expect(tracks.map((t) => t.id), ['good1']);
      expect(tracks.single.streamUrl, 'https://archive.org/download/good1/a.mp3');
      expect(seen.map((u) => u.path), isNot(contains('/metadata/nc1/files')), reason: 'no second request for a licence we refuse');
      // An item without a creator is still checked: the file may name one. Here it does not, so it goes.
      final q = seen.first.queryParameters['q']!;
      expect(q, contains('licenseurl:(*creativecommons*)'));
    });

    test('a server error, a network failure or a bad answer is simply no results', () async {
      expect(await archiveSearch('song a', client: client(searchStatus: 503)), isEmpty);
      expect(await archiveSearch('song a', client: client(throws: http.ClientException('offline'))), isEmpty);
      final garbage = MockClient((_) async => http.Response('<html>', 200));
      expect(await archiveSearch('song a', client: garbage), isEmpty);
    });

    test('a query with nothing to search makes no request', () async {
      expect(await archiveSearch(' a ', client: client()), isEmpty);
      expect(seen, isEmpty);
    });
  });
}
