// Prüft den Ablauf mit echter Tonausgabe. Braucht ein Tongerät, darum nicht
// bei den normalen Tests.
//
//   flutter test tool/band_live_test.dart
//
// „Raster“ spielt nur Klicks, einen pro Schlag: Im Mitschnitt lassen sich
// die Abstände auf den Abtastwert genau nachmessen. „Musik“ spielt die Band.
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/core/band/band_player.dart';
import 'package:prova/core/band/groove.dart';
import 'package:prova/core/band/progressions.dart';
import 'package:prova/core/band/renderer.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/scales.dart';

class _Clicks implements BandRenderer {
  Uint8List _wav(int beats, int tempo, bool on) {
    final n = (beats * 60 / tempo * 44100).round() + 22050;
    final d = ByteData(44 + n * 2);
    void text(int at, String t) => [for (var i = 0; i < 4; i++) d.setUint8(at + i, t.codeUnitAt(i))];
    text(0, 'RIFF');
    d.setUint32(4, 36 + n * 2, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    d.setUint32(16, 16, Endian.little);
    d.setUint16(20, 1, Endian.little);
    d.setUint16(22, 1, Endian.little);
    d.setUint32(24, 44100, Endian.little);
    d.setUint32(28, 88200, Endian.little);
    d.setUint16(32, 2, Endian.little);
    d.setUint16(34, 16, Endian.little);
    text(36, 'data');
    d.setUint32(40, n * 2, Endian.little);
    for (var b = 0; on && b < beats; b++) {
      final at = (b * 60 / tempo * 44100).round();
      for (var i = 0; i < 40; i++) {
        d.setInt16(44 + (at + i) * 2, 24000 - i * 600, Endian.little);
      }
    }
    return d.buffer.asUint8List();
  }

  @override
  Future<BandAudio> render(BandPart part) async => BandAudio({
    for (final i in Instrument.values) i: _wav(part.bars.length * part.beatsPerBar, part.tempo, i == Instrument.drums),
  });

  @override
  Future<Uint8List> countIn(int tempo, int beatsPerBar) async => _wav(beatsPerBar, tempo, true);
}

BandSpec _spec(BandStyle style, int tempo, {int rounds = 0, String scale = 'altered'}) => BandSpec(
  root: const Note(Letter.g),
  type: Scales.byId(scale),
  progression: Progressions.of(Scales.byId(scale)).first,
  style: style,
  tempo: tempo,
  beatsPerBar: 4,
  roundsPerKey: rounds,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => '/tmp',
  );
  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  test('Raster', () async {
    final p = BandPlayer(renderer: _Clicks());
    await p.start(_spec(BandStyle.rock, 180));
    await wait(9000);
    p.sync(_spec(BandStyle.rock, 150));
    await wait(9000);
    expect(p.isOn, isTrue);
    p.stop();
    await wait(600);
  });

  test('Musik', () async {
    final p = BandPlayer();
    await p.start(_spec(BandStyle.swing, 180, rounds: 1));
    await wait(9000);
    p.sync(_spec(BandStyle.funk, 100, rounds: 1));
    await wait(8000);
    expect(p.isOn, isTrue);
    p.stop();
    await wait(600);
  });
}
