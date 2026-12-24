// Schreibt Hörproben der Band als WAV:
// flutter test tool/band_demo_test.dart --dart-define=OUT=/ordner
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prova/core/band/groove.dart';
import 'package:prova/core/band/progressions.dart';
import 'package:prova/core/band/renderer.dart';
import 'package:prova/core/music/scales.dart';

const _out = String.fromEnvironment('OUT');

void main() {
  for (final style in BandStyle.values) {
    for (final beats in const [4, 3]) {
      test('${style.name} $beats', () {
        const scales = {
          BandStyle.rock: 'mixolydian',
          BandStyle.funk: 'dorian',
          BandStyle.swing: 'altered',
          BandStyle.bossa: 'ionian',
          BandStyle.ballad: 'aeolian',
        };
        final type = Scales.byId(scales[style]);
        final p = Progressions.of(type).first;
        final mixer = BandMixer();
        final sw = Stopwatch()..start();
        final times = <int>[];
        final parts = <Map<Instrument, Uint8List>>[];
        BandPart? part;
        for (var i = 0; i < 2; i++) {
          part = BandPart(
            style: style,
            tempo: style.defaultTempo,
            beatsPerBar: beats,
            root: 7,
            bars: p.bars,
            next: (7, p.bars.first),
            crash: true,
            seed: i,
            extensions: {for (final v in type.intervals) (7 + v.semitones) % 12},
          );
          parts.add(mixer.render(part).tracks);
          times.add(sw.elapsedMilliseconds);
        }
        stdout.writeln('${style.name} $beats: $times ms');
        final step = (part!.seconds * 44100).round();
        for (final ins in Instrument.values) {
          final ch = ins == Instrument.bass ? 1 : 2;
          final total = Int16List(step * 4 + 80000);
          for (var i = 0; i < 2; i++) {
            final d = Int16List.sublistView(parts[i][ins]!, 44);
            for (var k = 0; k < d.length ~/ ch; k++) {
              final o = (step * i + k) * 2;
              if (o + 1 >= total.length) break;
              total[o] = (total[o] + d[k * ch]).clamp(-32768, 32767);
              total[o + 1] = (total[o + 1] + d[k * ch + ch - 1]).clamp(-32768, 32767);
            }
          }
          File('$_out/${style.name}_${beats}_${ins.name}.raw').writeAsBytesSync(total.buffer.asUint8List());
        }
      });
    }
  }
}
