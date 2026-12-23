@TestOn('browser')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_web/just_audio_web.dart';

/// A silent WAV of [seconds], so each "song" is recognised by how long it lasts.
AudioSource _song(int seconds) {
  const rate = 8000;
  final size = rate * seconds;
  final b = ByteData(44 + size);
  void text(int at, String s) => [for (var i = 0; i < s.length; i++) b.setUint8(at + i, s.codeUnitAt(i))];
  text(0, 'RIFF');
  b.setUint32(4, 36 + size, Endian.little);
  text(8, 'WAVEfmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate, Endian.little);
  b.setUint16(32, 1, Endian.little);
  b.setUint16(34, 8, Endian.little);
  text(36, 'data');
  b.setUint32(40, size, Endian.little);
  for (var i = 0; i < size; i++) {
    b.setUint8(44 + i, 128);
  }
  return AudioSource.uri(Uri.parse('data:audio/wav;base64,${base64Encode(b.buffer.asUint8List())}'));
}

// The phone-call and headphone handling needs a plugin that browser tests do not have.
AudioPlayer _player() =>
    AudioPlayer(handleInterruptions: false, handleAudioSessionActivation: false, androidApplyAudioAttributes: false);

void main() {
  setUpAll(() => JustAudioPlugin.registerWith(webPluginRegistrar)); // browser tests do not register plugins

  test('a second playlist really replaces the first one', () async {
    final p = _player();
    addTearDown(p.dispose);
    expect((await p.setAudioSources([_song(1), _song(2)]))?.inSeconds, 1);
    expect((await p.setAudioSources([_song(5), _song(6)]))?.inSeconds, 5, reason: 'the newly tapped song, not the old one');
  });

  test('a clip can be swapped for the full song in place', () async {
    final p = _player();
    addTearDown(p.dispose);
    await p.setAudioSources([_song(1), _song(2)], initialIndex: 0);
    final full = await p.setAudioSources([_song(7), _song(2)], initialIndex: 0, initialPosition: const Duration(milliseconds: 500));
    expect(full?.inSeconds, 7);
    expect(p.position.inMilliseconds, greaterThanOrEqualTo(500));
  });
}
