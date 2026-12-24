// Misst, wie genau und wie schnell die Tonerkennung ist, für alle Töne der
// Gitarre und unter schlechten Bedingungen.
//
//   flutter test tool/pitch_check_test.dart
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prova/core/audio/pitch_detector.dart';

import '../test/guitar_sound.dart';

void main() {
  test('Tonerkennung messen', () {
    final d = PitchDetector();
    for (final (name, cut, noise, loud, pick) in const [
      ('gutes Mikrofon', 0.0, 0.0, 0.2, 0.18),
      ('Handy (ohne Bässe)', 300.0, 0.002, 0.1, 0.18),
      ('Laptop, leise, Rauschen', 200.0, 0.004, 0.05, 0.12),
      ('am Hals gezupft', 0.0, 0.001, 0.2, 0.45),
      ('am Steg gezupft', 250.0, 0.001, 0.2, 0.06),
    ]) {
      var windows = 0, heard = 0, wrong = 0;
      final octave = <(int, int)>{}, bad = <(int, int)>{};
      var worst = 0.0, sum = 0.0;
      final clock = Stopwatch();
      for (var midi = 33; midi <= 88; midi++) {
        final x = guitarString(midi.toDouble(), lowCut: cut, noise: noise, loud: loud, pick: pick, seed: midi);
        for (var at = 2048; at + d.windowSize < x.length; at += 2048) {
          final w = Float32List.sublistView(x, at, at + d.windowSize);
          clock.start();
          final r = d.detect(w);
          clock.stop();
          windows++;
          if (!r.hasPitch || r.clarity < 0.85) continue;
          heard++;
          if (r.midi != midi) {
            wrong++;
            ((r.midi - midi) % 12 == 0 ? octave : bad).add((midi, r.midi));
            continue;
          }
          final c = r.cents.abs();
          sum += c;
          if (c > worst) worst = c;
        }
      }
      // ignore: avoid_print
      print(
        '$name: ${(100 * heard / windows).round()} % erkannt, falsch $wrong (Oktave $octave, sonst $bad), '
        'Cent im Mittel ${(sum / heard).toStringAsFixed(2)}, höchstens ${worst.toStringAsFixed(1)}, '
        '${(clock.elapsedMicroseconds / windows).round()} µs',
      );
    }
  });
}
