import 'dart:math';
import 'dart:typed_data';

/// Was in einem kurzen Stück Ton zu hören ist.
class PitchReading {
  const PitchReading({required this.frequency, required this.clarity, required this.level});

  /// Grundfrequenz in Hz (0 = kein Ton erkannt).
  final double frequency;

  /// Wie eindeutig der Ton ist (0 bis 1, ab etwa 0.85 verlässlich).
  final double clarity;

  /// Lautstärke (Effektivwert, 0 bis 1).
  final double level;

  bool get hasPitch => frequency > 0;

  /// Genaue MIDI-Zahl mit Nachkommastellen (69.0 = a' mit 440 Hz).
  double get midiExact => 69 + 12 * log(frequency / 440) / ln2;

  /// Nächster Halbton.
  int get midi => midiExact.round();

  /// Abweichung vom nächsten Halbton in Cent (−50 bis 50).
  double get cents => (midiExact - midi) * 100;

  static const silent = PitchReading(frequency: 0, clarity: 0, level: 0);
}

/// Erkennt die Tonhöhe eines einzelnen Tons nach dem YIN-Verfahren (de
/// Cheveigné und Kawahara, 2002). Es sucht den Abstand, in dem sich die
/// Welle wiederholt, und findet so den Grundton auch dann, wenn die Obertöne
/// lauter sind (kleine Mikrofone hören die tiefe E-Saite fast nur so).
///
/// In zwei Schritten: erst grob mit halber Auflösung, dann fein über mehrere
/// Wiederholungen. Das spart Rechenzeit und reicht fürs Stimmen.
class PitchDetector {
  PitchDetector({
    this.sampleRate = 44100,
    this.minFrequency = 55,
    this.maxFrequency = 1500,
    this.threshold = 0.15,
    this.silenceLevel = 0.002,
  });

  final int sampleRate;
  final double minFrequency;
  final double maxFrequency;
  final double threshold;

  /// Darunter gilt es als Stille.
  final double silenceLevel;

  /// Über so viele Werte wird verglichen (gut 45 ms).
  static const _span = 2048;

  /// Längster Abstand, der noch untersucht wird (gerade Zahl).
  late final int _maxLag = (sampleRate / minFrequency / 2).ceil() * 2;

  /// So viele Werte braucht [detect].
  late final int windowSize = _span + _maxLag + 8;

  late final Float32List _half = Float32List(windowSize ~/ 2);
  late final Float64List _norm = Float64List(_maxLag ~/ 2 + 1);

  PitchReading detect(Float32List x) {
    assert(x.length >= windowSize);
    var sum = 0.0, mean = 0.0;
    for (var i = 0; i < windowSize; i++) {
      mean += x[i];
    }
    mean /= windowSize;
    for (var i = 0; i < windowSize; i++) {
      final v = x[i] - mean;
      sum += v * v;
    }
    final level = sqrt(sum / windowSize);
    PitchReading nothing([double clarity = 0]) => PitchReading(frequency: 0, clarity: clarity, level: level);
    if (level < silenceLevel) return nothing();

    // Grob: halbe Auflösung.
    final h = _half;
    for (var i = 0; i < h.length; i++) {
      h[i] = (x[2 * i] + x[2 * i + 1]) * 0.5;
    }
    const span = _span ~/ 2;
    final maxTau = _maxLag ~/ 2;
    final minTau = max(2, sampleRate ~/ 2 ~/ maxFrequency);
    final n = _norm..[0] = 1;
    var running = 0.0;
    for (var tau = 1; tau <= maxTau; tau++) {
      var d = 0.0;
      for (var i = 0; i < span; i++) {
        final diff = h[i] - h[i + tau];
        d += diff * diff;
      }
      running += d;
      n[tau] = running == 0 ? 1 : d * tau / running;
    }
    // Das erste Tal unter der Schwelle ist die Wiederholung.
    var tau = -1;
    for (var t = minTau; t < maxTau; t++) {
      if (n[t] < 0.5 && n[t] <= n[t - 1] && n[t] < n[t + 1] && _depth(t) < threshold) {
        tau = t;
        break;
      }
    }
    if (tau < 0) {
      var best = minTau;
      for (var t = minTau; t <= maxTau; t++) {
        if (n[t] < n[best]) best = t;
      }
      if (n[best] > 0.35) return nothing((1 - n[best]).clamp(0.0, 1.0));
      tau = best;
    }
    // Ist der doppelte Abstand viel sauberer, war das erste Tal nur der
    // starke Oberton eine Oktave höher.
    final twice = 2 * tau;
    if (twice + 2 <= maxTau && _depth(tau) > 0.05) {
      var t2 = twice;
      for (var t = twice - 1; t <= twice + 1; t++) {
        if (n[t] < n[t2]) t2 = t;
      }
      if (_depth(t2) < 0.3 * _depth(tau)) tau = t2;
    }
    final clarity = (1 - (tau < maxTau ? _depth(tau) : n[tau])).clamp(0.0, 1.0);

    // Fein: volle Auflösung, über 1, 2, 4 … Wiederholungen, solange sie ins
    // Fenster passen. Je mehr, desto genauer.
    var period = _refine(x, 2.0 * tau, 3);
    for (var k = 2; k * period + 3 < _maxLag; k *= 2) {
      period = _refine(x, k * period, 2) / k;
    }
    return PitchReading(frequency: sampleRate / period, clarity: clarity, level: level);
  }

  /// Tiefe eines Tals, auch wenn sein tiefster Punkt zwischen zwei Werten
  /// liegt (bei hohen Tönen macht das viel aus).
  double _depth(int t) {
    final a = _norm[t - 1], b = _norm[t], c = _norm[t + 1];
    final curve = a - 2 * b + c;
    if (curve <= 0 || a < b || c < b) return b;
    return max(0, b - (a - c) * (a - c) / (8 * curve));
  }

  /// Genauer Abstand rund um [lag]: tiefster Punkt, dann eine Parabel durch
  /// die Nachbarn.
  double _refine(Float32List x, double lag, int reach) {
    final from = max(2, lag.round() - reach), to = min(_maxLag + 4, lag.round() + reach);
    double diff(int l) {
      var d = 0.0;
      for (var i = 0; i < _span; i++) {
        final v = x[i] - x[i + l];
        d += v * v;
      }
      return d;
    }

    final d = [for (var l = from; l <= to; l++) diff(l)];
    var b = 0;
    for (var i = 1; i < d.length; i++) {
      if (d[i] < d[b]) b = i;
    }
    if (b == 0 || b == d.length - 1) return (from + b).toDouble();
    final curve = d[b - 1] - 2 * d[b] + d[b + 1];
    final shift = curve <= 0 ? 0.0 : 0.5 * (d[b - 1] - d[b + 1]) / curve;
    return from + b + shift;
  }
}
