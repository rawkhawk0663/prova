import 'dart:math';
import 'dart:typed_data';

import 'groove.dart';

/// Ein einzelner Klang, links und rechts.
class Hit {
  Hit(this.left, this.right);
  Hit.mono(Float32List s) : left = s, right = s;
  final Float32List left;
  final Float32List right;
  int get length => left.length;
}

/// Rechnet die Klänge der Band: Schlagzeug, Bass, Klavier und E-Piano. Keine
/// Aufnahmen, alles entsteht aus Schwingungen und Rauschen.
class Instruments {
  Instruments._();

  static const rate = 44100;

  static double hz(int midi) => 440.0 * pow(2, (midi - 69) / 12.0);

  /// Grundlautstärke, damit die drei Instrumente gleich laut wirken.
  static const drumGain = 0.50;
  static const bassGain = 0.36;
  static const pianoGain = 0.30;

  // ---------- Klavier ----------

  /// Klavierton: viele Teiltöne, die leicht zu hoch liegen und oben schneller
  /// verklingen, je zwei Saiten mit einer Spur Verstimmung.
  static Hit piano(int midi, double velocity, {double seconds = 4}) {
    final f0 = hz(midi);
    final n = (rate * seconds).round();
    final l = Float32List(n), r = Float32List(n);
    final stretch = 0.00028 * pow(2, (midi - 60) / 10.0);
    // Lauter angeschlagen klingt heller.
    final bright = 1100 + 3000 * velocity * velocity;
    final life = 2.6 * pow(2, (60 - midi) / 14.0);
    final rnd = Random(midi);
    for (var k = 1; k <= 26; k++) {
      final f = f0 * k * sqrt(1 + stretch * k * k);
      if (f > 9500) break;
      var amp = pow(k, -0.75) * exp(-(f - f0) / bright);
      // Der Hammer trifft bei etwa einem Achtel der Saite.
      amp *= 0.3 + 0.7 * sin(pi * k / 7.6).abs();
      if (amp < 0.0006) continue;
      final tau = life / (1 + 0.32 * (k - 1));
      final cents = 0.35 + rnd.nextDouble() * 0.5;
      final up = f * (1 + cents * 0.000578), down = f * (1 - cents * 0.000578);
      // Zwei Saiten: die eine verklingt rasch, die andere trägt den Ton.
      _ring(l, up, amp * 0.62, tau * 0.35, rnd.nextDouble());
      _ring(l, down, amp * 0.42, tau, rnd.nextDouble());
      _ring(r, down, amp * 0.62, tau * 0.35, rnd.nextDouble());
      _ring(r, up, amp * 0.42, tau, rnd.nextDouble());
    }
    // Holz und Filz beim Anschlag.
    final thud = Biquad.lowpass(900, 0.7);
    for (var i = 0; i < 2200; i++) {
      final v = thud.run(rnd.nextDouble() * 2 - 1) * 0.35 * velocity * exp(-i / 420);
      l[i] += v;
      r[i] += v;
    }
    _fadeIn(l, 60);
    _fadeIn(r, 60);
    _fadeOut(l, 4000);
    _fadeOut(r, 4000);
    return Room.light.apply(Hit(l, r));
  }

  /// E-Piano: ein weicher Grundton mit einem kurzen Glockenanteil.
  static Hit electricPiano(int midi, double velocity, {double seconds = 3}) {
    final f = hz(midi);
    final n = (rate * seconds).round();
    final out = Float32List(n);
    final w = 2 * pi * f / rate;
    final index = 0.5 + 2.4 * velocity * velocity;
    final life = rate * 1.5 * pow(2, (60 - midi) / 18.0);
    // Die Stimmzunge schwingt weit über dem Hörbereich des Grundtons.
    final tine = min(14.0, (9000 / f).floorToDouble());
    for (var i = 0; i < n; i++) {
      final body = exp(-i / life);
      final bark = exp(-i / (life * 0.28));
      final bell = exp(-i / 3800);
      final m = index * bark * sin(w * i);
      out[i] =
          body * sin(w * i + m) * 0.8 +
          body * 0.18 * sin(2 * w * i) +
          bell * 0.10 * velocity * sin(tine * w * i) +
          bell * 0.05 * sin(tine * 0.503 * w * i);
    }
    _fadeIn(out, 50);
    _fadeOut(out, 4000);
    return Room.light.apply(Hit.mono(out));
  }

  // ---------- Bass ----------

  /// E-Bass mit Fingern gezupft. Die Teiltöne über 100 Hz sorgen dafür, dass
  /// er auch aus kleinen Lautsprechern zu hören ist.
  static Hit electricBass(int midi, double velocity, {double seconds = 2.6}) =>
      _bass(midi, velocity, seconds, partials: 14, bright: 1000 + 2300 * velocity, life: 1.5, slope: 0.55, noise: 0.10);

  /// Kontrabass: runder, kürzer, mit dem Klopfen der Finger.
  static Hit uprightBass(int midi, double velocity, {double seconds = 2.0}) =>
      _bass(midi, velocity, seconds, partials: 10, bright: 600 + 900 * velocity, life: 0.75, slope: 0.5, noise: 0.3);

  static Hit _bass(
    int midi,
    double velocity,
    double seconds, {
    required int partials,
    required double bright,
    required double life,
    required double slope,
    required double noise,
  }) {
    final f0 = hz(midi);
    final n = (rate * seconds).round();
    final out = Float32List(n);
    for (var k = 1; k <= partials; k++) {
      final f = f0 * k * sqrt(1 + 0.00008 * k * k);
      final amp = pow(k, -slope) * exp(-(f - f0) / bright) * (0.35 + 0.65 * sin(pi * k * 0.22).abs());
      if (amp < 0.002) continue;
      _ring(out, f, amp * 0.7, life / (1 + 0.28 * (k - 1)), 0);
      _ring(out, f * 1.0012, amp * 0.25, life * 0.6 / (1 + 0.28 * (k - 1)), 0.25);
    }
    final rnd = Random(midi);
    final finger = Biquad.bandpass(480, 0.8);
    for (var i = 0; i < 1800; i++) {
      out[i] += finger.run(rnd.nextDouble() * 2 - 1) * noise * exp(-i / 380);
    }
    // Leichte Sättigung wie bei einem Verstärker.
    for (var i = 0; i < n; i++) {
      out[i] = _tanh(out[i] * 1.15);
    }
    _fadeIn(out, 110);
    _fadeOut(out, 3000);
    return Hit.mono(out);
  }

  // ---------- Schlagzeug ----------

  static Hit drum(Drum d) => switch (d) {
    Drum.kick => _kick(50, 130, 0.13, 0.7),
    Drum.softKick => _kick(58, 70, 0.11, 0.22),
    Drum.snare => _snare(0.15, 1.0, 0.75),
    Drum.ghost => _snare(0.08, 0.55, 0.45),
    Drum.rim => _rim(),
    Drum.hat => _cymbal(seconds: 0.18, tau: 0.032, low: 6800, metal: 0.45, level: 0.52, pan: 0.35),
    Drum.openHat => _cymbal(seconds: 0.8, tau: 0.22, low: 6200, metal: 0.5, level: 0.36, pan: 0.35),
    Drum.pedalHat => _cymbal(seconds: 0.2, tau: 0.04, low: 5200, metal: 0.4, level: 0.40, pan: 0.35),
    Drum.ride => _ride(),
    Drum.crash => _cymbal(seconds: 2.4, tau: 0.65, low: 3200, metal: 0.4, level: 0.42, pan: -0.25),
    Drum.shaker => _shaker(),
    Drum.tomHigh => _tom(168, -0.3),
    Drum.tomLow => _tom(112, 0.3),
    Drum.stick => _stick(),
  };

  static Hit _kick(double low, double sweep, double tau, double click) {
    final n = (rate * tau * 5).round();
    final out = Float32List(n);
    var phase = 0.0;
    final rnd = Random(1);
    final beater = Biquad.lowpass(3500, 0.7);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      phase += 2 * pi * (low + sweep * exp(-t / 0.022)) / rate;
      out[i] = sin(phase) * exp(-t / tau) + beater.run(rnd.nextDouble() * 2 - 1) * click * exp(-t / 0.004);
    }
    for (var i = 0; i < n; i++) {
      out[i] = _tanh(out[i] * 1.4) * 0.95;
    }
    _fadeIn(out, 30);
    _fadeOut(out, 800);
    return Hit.mono(out);
  }

  static Hit _snare(double tau, double noise, double body) {
    final n = (rate * 0.55).round();
    final out = Float32List(n);
    final rnd = Random(2);
    final high = Biquad.highpass(1500, 0.7), top = Biquad.lowpass(9000, 0.7);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      final wires = top.run(high.run(rnd.nextDouble() * 2 - 1)) * exp(-t / tau) * noise;
      final skin =
          (sin(2 * pi * (186 + 40 * exp(-t / 0.01)) * t) * 0.8 + sin(2 * pi * 331 * t) * 0.4) * exp(-t / 0.055) * body;
      out[i] = _tanh((wires + skin) * 0.95);
    }
    _fadeIn(out, 20);
    _fadeOut(out, 2000);
    return Room.live.apply(Hit.mono(out));
  }

  static Hit _rim() {
    final n = (rate * 0.2).round();
    final out = Float32List(n);
    final rnd = Random(3);
    final click = Biquad.bandpass(2600, 0.8);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      out[i] =
          sin(2 * pi * 455 * t) * exp(-t / 0.020) * 0.5 +
          sin(2 * pi * 1130 * t) * exp(-t / 0.014) * 0.45 +
          sin(2 * pi * 1720 * t) * exp(-t / 0.010) * 0.3 +
          click.run(rnd.nextDouble() * 2 - 1) * exp(-t / 0.003) * 0.8;
    }
    _fadeIn(out, 12);
    return Room.live.apply(Hit.mono(out));
  }

  static Hit _stick() {
    final n = (rate * 0.12).round();
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      out[i] =
          (sin(2 * pi * 2350 * t) * 0.6 + sin(2 * pi * 3480 * t) * 0.35 + sin(2 * pi * 5120 * t) * 0.15) *
          exp(-t / 0.011);
    }
    _fadeIn(out, 10);
    return Room.live.apply(Hit.mono(out));
  }

  static Hit _tom(double f, double pan) {
    final n = (rate * 0.7).round();
    final out = Float32List(n);
    var phase = 0.0;
    final rnd = Random(4);
    final skin = Biquad.lowpass(2400, 0.7);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      phase += 2 * pi * f * (1 + 0.28 * exp(-t / 0.035)) / rate;
      out[i] = sin(phase) * exp(-t / 0.15) * 0.9 + skin.run(rnd.nextDouble() * 2 - 1) * exp(-t / 0.008) * 0.4;
    }
    _fadeIn(out, 20);
    _fadeOut(out, 2000);
    return _panned(Room.live.apply(Hit.mono(out)), pan);
  }

  /// Blech: viele schiefe Teiltöne und hohes Rauschen.
  static Hit _cymbal({
    required double seconds,
    required double tau,
    required double low,
    required double metal,
    required double level,
    required double pan,
  }) {
    final n = (rate * seconds).round();
    final out = Float32List(n);
    final rnd = Random(5);
    const ratios = [2.0, 3.0, 4.16, 5.43, 6.79, 8.21];
    final a = Biquad.highpass(low, 0.8), b = Biquad.highpass(low, 0.8);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      var square = 0.0;
      for (final q in ratios) {
        square += (t * 205.3 * q) % 1 < 0.5 ? 1 : -1;
      }
      final x = square / 6 * metal * 2.2 + (rnd.nextDouble() * 2 - 1) * (1 - metal);
      out[i] = b.run(a.run(x)) * (exp(-t / tau) * 0.8 + exp(-t / (tau * 0.25)) * 0.5) * level * 1.8;
    }
    _fadeIn(out, 8);
    _fadeOut(out, min(n ~/ 4, 4000));
    return _panned(Hit.mono(out), pan);
  }

  /// Ride-Becken: ein klares „Ping“ über einem leisen Rauschen.
  static Hit _ride() {
    final n = (rate * 1.6).round();
    final out = Float32List(n);
    final rnd = Random(6);
    for (var k = 0; k < 26; k++) {
      final f = 2300 + rnd.nextDouble() * 7200;
      _ring(out, f, 0.035 + rnd.nextDouble() * 0.03, 0.16 + rnd.nextDouble() * 0.42, rnd.nextDouble());
    }
    _ring(out, 3140, 0.16, 0.09, 0);
    _ring(out, 4730, 0.12, 0.07, 0.3);
    _ring(out, 6210, 0.08, 0.05, 0.6);
    final hiss = Biquad.highpass(7000, 0.7);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      out[i] += hiss.run(rnd.nextDouble() * 2 - 1) * (exp(-t / 0.35) * 0.05 + exp(-t / 0.006) * 0.25);
      out[i] *= 1.15;
    }
    _fadeIn(out, 8);
    _fadeOut(out, 8000);
    return _panned(Hit.mono(out), -0.3);
  }

  static Hit _shaker() {
    final n = (rate * 0.13).round();
    final out = Float32List(n);
    final rnd = Random(7);
    final low = Biquad.highpass(5200, 0.8), top = Biquad.lowpass(11000, 0.7);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      // Die Körner fliegen erst an, dann schlagen sie auf.
      final env = t < 0.022 ? pow(t / 0.022, 2).toDouble() : exp(-(t - 0.022) / 0.024);
      out[i] = top.run(low.run(rnd.nextDouble() * 2 - 1)) * env * 1.0;
    }
    return _panned(Hit.mono(out), 0.3);
  }

  // ---------- Hilfen ----------

  /// Eine verklingende Schwingung dazumischen. Rechnet mit einer Drehung pro
  /// Abtastwert statt mit Sinus: um ein Vielfaches schneller. Hört auf, sobald
  /// nichts mehr zu hören ist.
  static void _ring(Float32List out, double f, double amp, double tau, double phase) {
    if (f >= rate / 2.2) return;
    final decay = exp(-1 / (tau * rate));
    final w = 2 * pi * f / rate;
    final c = cos(w) * decay, s = sin(w) * decay;
    var x = amp * sin(2 * pi * phase), y = amp * cos(2 * pi * phase);
    final n = min(out.length, (tau * rate * log(max(amp, 1e-9) / 0.00004)).round());
    for (var i = 0; i < n; i++) {
      out[i] += x;
      final nx = x * c + y * s;
      y = y * c - x * s;
      x = nx;
    }
  }

  static double _tanh(double x) {
    if (x > 3) return 1;
    if (x < -3) return -1;
    return x * (27 + x * x) / (27 + 9 * x * x);
  }

  static void _fadeIn(Float32List s, int n) {
    for (var i = 0; i < n && i < s.length; i++) {
      s[i] *= i / n;
    }
  }

  static void _fadeOut(Float32List s, int n) {
    for (var i = 0; i < n && i < s.length; i++) {
      s[s.length - 1 - i] *= i / n;
    }
  }

  static Hit _panned(Hit h, double pan) {
    final a = cos((pan + 1) * pi / 4) * sqrt2, b = sin((pan + 1) * pi / 4) * sqrt2;
    final l = Float32List(h.length), r = Float32List(h.length);
    for (var i = 0; i < h.length; i++) {
      l[i] = h.left[i] * a;
      r[i] = h.right[i] * b;
    }
    return Hit(l, r);
  }
}

/// Einfacher Klangfilter (Tief-, Hoch- oder Bandpass).
class Biquad {
  Biquad._(this._b0, this._b1, this._b2, this._a1, this._a2);

  factory Biquad.lowpass(double f, double q) {
    final (c, alpha, a0) = _common(f, q);
    return Biquad._((1 - c) / 2 / a0, (1 - c) / a0, (1 - c) / 2 / a0, -2 * c / a0, (1 - alpha) / a0);
  }

  factory Biquad.highpass(double f, double q) {
    final (c, alpha, a0) = _common(f, q);
    return Biquad._((1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - alpha) / a0);
  }

  factory Biquad.bandpass(double f, double q) {
    final (c, alpha, a0) = _common(f, q);
    return Biquad._(alpha / a0, 0, -alpha / a0, -2 * c / a0, (1 - alpha) / a0);
  }

  static (double, double, double) _common(double f, double q) {
    final w = 2 * pi * f / Instruments.rate;
    final alpha = sin(w) / (2 * q);
    return (cos(w), alpha, 1 + alpha);
  }

  final double _b0, _b1, _b2, _a1, _a2;
  double _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;

  double run(double x) {
    final y = _b0 * x + _b1 * _x1 + _b2 * _x2 - _a1 * _y1 - _a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }
}

/// Ein kleiner Raum um die Klänge, links und rechts verschieden.
class Room {
  const Room(this.wet, this.seconds);
  final double wet;
  final double seconds;

  static const light = Room(0.10, 0.5);
  static const live = Room(0.16, 0.4);

  Hit apply(Hit h) {
    final n = h.length + (Instruments.rate * seconds).round();
    final l = Float32List(n), r = Float32List(n);
    _side(h.left, l, const [1116, 1277, 1422, 1617]);
    _side(h.right, r, const [1139, 1300, 1445, 1640]);
    return Hit(l, r);
  }

  void _side(Float32List dry, Float32List out, List<int> delays) {
    final n = out.length;
    final sum = Float32List(n);
    for (final d in delays) {
      final line = Float32List(d);
      final feedback = pow(10, -3 * d / Instruments.rate / (seconds * 1.4)).toDouble();
      var at = 0;
      var soft = 0.0;
      for (var i = 0; i < n; i++) {
        final y = line[at];
        sum[i] += y * 0.25;
        soft = y * 0.65 + soft * 0.35;
        line[at] = (i < dry.length ? dry[i] : 0) + soft * feedback;
        if (++at == d) at = 0;
      }
    }
    for (final d in const [225, 556]) {
      final line = Float32List(d);
      var at = 0;
      for (var i = 0; i < n; i++) {
        final y = line[at];
        final x = sum[i];
        line[at] = x + y * 0.5;
        sum[i] = y - x * 0.5;
        if (++at == d) at = 0;
      }
    }
    final fade = min(4000, n);
    for (var i = 0; i < n; i++) {
      out[i] = (i < dry.length ? dry[i] : 0) + sum[i] * wet * 2.4;
    }
    for (var i = 0; i < fade; i++) {
      out[n - 1 - i] *= i / fade;
    }
  }
}
