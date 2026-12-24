import 'dart:math';
import 'dart:typed_data';

/// Eine angeschlagene Saite zum Testen der Tonerkennung, näher an einer
/// echten Aufnahme als ein Sinus: viele Obertöne, die verschieden schnell
/// verklingen und leicht zu hoch sind, ein Anschlaggeräusch und Rauschen.
Float32List guitarString(
  double midi, {
  double seconds = 1,
  double loud = 0.2,

  /// Kleine Mikrofone hören tiefe Töne kaum: Unter dieser Frequenz wird es
  /// rasch leiser (0 = alles hören).
  double lowCut = 0,
  double noise = 0,

  /// Wo gezupft wird (0.5 = Mitte der Saite: gerade Obertöne fehlen).
  double pick = 0.18,
  int seed = 1,
}) {
  const rate = 44100;
  final f0 = 440 * pow(2, (midi - 69) / 12).toDouble();
  final rnd = Random(seed);
  final out = Float32List((rate * seconds).round());
  const inharmonic = 0.00006;
  for (var k = 1; k <= 24; k++) {
    final f = k * f0 * sqrt((1 + inharmonic * k * k) / (1 + inharmonic));
    if (f > 9000) break;
    var a = (sin(pi * k * pick)).abs() / pow(k, 1.1);
    if (lowCut > 0) a *= 1 / (1 + pow(lowCut / f, 4));
    final decay = 1.2 + 0.35 * k;
    final phase = rnd.nextDouble() * 2 * pi;
    for (var i = 0; i < out.length; i++) {
      final t = i / rate;
      out[i] += a * exp(-decay * t) * sin(2 * pi * f * t + phase);
    }
  }
  var peak = 0.0;
  for (final v in out) {
    peak = max(peak, v.abs());
  }
  for (var i = 0; i < out.length; i++) {
    final click = i < 400 ? (rnd.nextDouble() - 0.5) * 0.3 * (1 - i / 400) : 0;
    out[i] = (out[i] / peak + click) * loud + (rnd.nextDouble() - 0.5) * 2 * noise;
  }
  return out;
}

/// Mehrere Stücke hintereinander.
Float32List joined(List<Float32List> parts) {
  final out = Float32List(parts.fold(0, (a, p) => a + p.length));
  var at = 0;
  for (final p in parts) {
    out.setAll(at, p);
    at += p.length;
  }
  return out;
}

Float32List silence(double seconds) => Float32List((44100 * seconds).round());
