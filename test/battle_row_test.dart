import 'package:flutter_test/flutter_test.dart';
import 'package:vibesync/data/models.dart';

void main() {
  test('a battles row from Supabase parses sides, counts and my vote', () {
    final row = {
      'id': '00000000-0000-0000-0000-000000000001',
      'kind': 'album',
      'a': {'name': 'After Hours', 'sub': 'The Weeknd', 'style': 0, 'pal': 0, 'seed': 3, 'mbid': 'abc'},
      'b': {'name': 'Future Nostalgia', 'sub': 'Dua Lipa', 'style': 5, 'pal': 6, 'seed': 5},
      'votes_a': 3,
      'votes_b': 1,
      'ends_at': '2026-12-20T10:00:00+00:00',
      'created_by': 'u1',
    };
    final b = Battle.fromRow(row, myVote: 1);
    expect(b.kind, BattleKind.album);
    expect(b.a.name, 'After Hours');
    expect(b.a.art.mbid, 'abc');
    expect(b.b.art.mbid, isNull);
    expect(b.total, 4);
    expect(b.fracA, 0.75);
    expect(b.myVote, 1);
    expect(b.voted, isTrue);
    expect(b.createdBy, 'u1');
  });

  test('a side survives a JSON round trip', () {
    final json = {'name': 'Hip-Hop', 'sub': 'Genre', 'style': 3, 'pal': 0, 'seed': 40};
    expect(Side.fromJson(json).toJson(), json);
  });

  test('a row without a vote leaves the battle open for me', () {
    final b = Battle.fromRow({
      'id': 'x',
      'kind': 'artist',
      'a': {'name': 'A', 'sub': '', 'style': 0, 'pal': 0, 'seed': 1},
      'b': {'name': 'B', 'sub': '', 'style': 0, 'pal': 0, 'seed': 1},
      'votes_a': 0,
      'votes_b': 0,
      'ends_at': '2026-12-20T10:00:00Z',
    });
    expect(b.voted, isFalse);
    expect(b.fracA, 0.5);
  });

  test('a city-only battle can be voted in only from that city', () {
    final b = Battle.fromRow({
      'id': 'c',
      'kind': 'album',
      'city': 'Lahore',
      'a': {'name': 'A', 'sub': '', 'style': 0, 'pal': 0, 'seed': 1},
      'b': {'name': 'B', 'sub': '', 'style': 0, 'pal': 0, 'seed': 1},
      'votes_a': 0,
      'votes_b': 0,
      'ends_at': '2026-12-20T10:00:00Z',
    });
    expect(b.canVote('Lahore'), isTrue);
    expect(b.canVote('Karachi'), isFalse);
    expect(b.canVote(null), isFalse);
    expect(b.tag, 'Album vs album · Lahore only');
  });

  test('an open battle can be voted in from anywhere', () {
    final b = Battle.fromRow({
      'id': 'o',
      'kind': 'artist',
      'a': {'name': 'A', 'sub': '', 'style': 0, 'pal': 0, 'seed': 1},
      'b': {'name': 'B', 'sub': '', 'style': 0, 'pal': 0, 'seed': 1},
      'votes_a': 0,
      'votes_b': 0,
      'ends_at': '2026-12-20T10:00:00Z',
    });
    expect(b.canVote('Karachi'), isTrue);
    expect(b.canVote(null), isTrue);
    expect(b.tag, 'Artist vs artist');
  });
}
