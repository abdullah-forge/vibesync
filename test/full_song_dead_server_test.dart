import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vibesync/data/free_music.dart';

Map<String, dynamic> _upload(String id, String title) => {
  'id': id,
  'title': title,
  'duration': 187,
  'user': {'name': 'uploader $id', 'handle': id},
};

/// Audius with three uploads of "[song] - Linkin Park"; [stream] decides how each one's server behaves.
http.Client _audius(String song, FutureOr<http.Response> Function(String id) stream, List<String> asked) =>
    MockClient((req) async {
      if (req.url.path.endsWith('/search')) {
        return http.Response(jsonEncode({'data': [for (final id in ['up1', 'up2', 'up3']) _upload(id, '$song - Linkin Park')]}), 200);
      }
      final id = req.url.pathSegments[req.url.pathSegments.length - 2];
      asked.add('$id ${req.headers['Range']}'); // the range: the check must not download the song
      return stream(id);
    });

void main() {
  test('an upload whose server says no is passed over for the next one, and the good one is remembered', () async {
    final asked = <String>[];
    final client = _audius('Numb', (id) => http.Response('', id == 'up1' ? 503 : 206), asked);
    final full = await http.runWithClient(() => findFullSong('Numb', 'LINKIN PARK', seconds: 187), () => client);
    expect(full?.id, 'up2');
    expect(asked, ['up1 bytes=0-1', 'up2 bytes=0-1']);
    expect(cachedFullSong('Numb', 'LINKIN PARK')?.id, 'up2');
  });

  testWidgets('servers that never answer leave the clip alone, and the next tap tries again', (tester) async {
    final asked = <String>[];
    final client = _audius('Faint', (_) => Completer<http.Response>().future, asked);
    FreeTrack? full = const FreeTrack(source: FreeSource.audius, id: 'x', title: 'x', artist: 'x', seconds: 1);
    unawaited(http.runWithClient(() => findFullSong('Faint', 'LINKIN PARK', seconds: 187), () => client).then((v) => full = v));
    await tester.pump(const Duration(seconds: 1));
    expect(asked, ['up1 bytes=0-1'], reason: 'one at a time, still waiting for the first');
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    expect(full, isNull);
    expect(asked, ['up1 bytes=0-1', 'up2 bytes=0-1', 'up3 bytes=0-1']);

    final back = _audius('Faint', (_) => http.Response('', 206), asked);
    unawaited(http.runWithClient(() => findFullSong('Faint', 'LINKIN PARK', seconds: 187), () => back).then((v) => full = v));
    await tester.pump(const Duration(seconds: 1));
    expect(full?.id, 'up1');
  });
}
