import 'package:flutter_test/flutter_test.dart';
import 'package:vibesync/data/free_music.dart';
import 'package:vibesync/data/models.dart';
import 'package:vibesync/data/player.dart';
import 'package:vibesync/ui/cover_art.dart';

const _clip = 'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview/x.m4a';

Song _preview(String title, String artist) => Song(Side(title, artist, ArtSpec.fromId('$title$artist'), preview: _clip));

FreeTrack _full(String artist) =>
    FreeTrack(source: FreeSource.audius, id: 'abc123', title: 'T', artist: artist, seconds: 200);

void main() {
  test('a preview is a 30 second clip until its full song is attached', () {
    final p = _preview('Desperation', 'Talha Anjum');
    expect(p.full, isFalse);
    expect(p.url, _clip);

    final f = withFullSong(p, _full('Talha Anjum'));
    expect(f.full, isTrue);
    expect(f.url, 'https://api.audius.co/v1/tracks/abc123/stream?app_name=VibeSync');
    expect(f.title, 'Desperation');
    expect(f.savable, isTrue, reason: 'it is an Audius song the database knows');
  });

  test('the old preview address still names the same song, so its button keeps lighting up', () {
    final f = withFullSong(_preview('Desperation', 'Talha Anjum'), _full('Talha Anjum'));
    expect(f.matchesUrl(_clip), isTrue);
    expect(f.matchesUrl(f.url), isTrue);
    expect(f.matchesUrl('https://example.com/other.mp3'), isFalse);
  });

  test("the uploader is credited only when it is not the artist", () {
    final p = _preview('Desperation', 'Talha Anjum');
    expect(withFullSong(p, _full('Talha Anjum')).credit, isNull);
    expect(withFullSong(p, _full('  talha anjum ')).credit, isNull, reason: 'same name, other spelling of case');
    expect(withFullSong(p, _full('FanPage')).credit, 'Full song uploaded by FanPage on Audius');
  });
}
