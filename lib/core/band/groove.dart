import 'dart:math';

import '../../app/l10n.dart';
import '../music/note.dart';
import 'progressions.dart';

/// Die Stile der Band.
enum BandStyle {
  rock(116),
  funk(96),
  swing(132),
  bossa(126),
  ballad(68);

  const BandStyle(this.defaultTempo);

  /// Damit klingt der Stil von selbst richtig.
  final int defaultTempo;

  String get label => switch (this) {
    rock => 'Rock',
    funk => 'Funk',
    swing => 'Swing',
    bossa => 'Bossa nova',
    ballad => tr('Ballade', 'Ballad'),
  };

  /// Mischung von Schlagzeug, Bass und Klavier: gemessen, damit jeder Stil
  /// gleich laut ist und keines der Instrumente die anderen zudeckt.
  (double, double, double) get mix => switch (this) {
    rock => (0.94, 0.90, 0.62),
    funk => (1.04, 1.02, 0.66),
    swing => (1.00, 0.98, 0.84),
    bossa => (1.12, 1.08, 0.92),
    ballad => (1.14, 1.14, 1.08),
  };

  /// Kontrabass statt E-Bass.
  bool get upright => this == swing || this == bossa;

  /// E-Piano statt Klavier.
  bool get electricPiano => this == funk;
}

enum Instrument {
  drums,
  bass,
  piano;

  String get label => switch (this) {
    drums => tr('Schlagzeug', 'Drums'),
    bass => tr('Bass', 'Bass'),
    piano => tr('Klavier', 'Piano'),
  };
}

/// Teile des Schlagzeugs.
enum Drum { kick, softKick, snare, ghost, rim, hat, openHat, pedalHat, ride, crash, shaker, tomHigh, tomLow, stick }

/// Ein Schlag oder Ton. [beat] zählt in Vierteln ab dem Anfang des Stücks.
class BandNote {
  const BandNote(this.beat, this.velocity, {this.drum, this.midi, this.length = 0});
  final double beat;
  final double velocity;
  final Drum? drum;
  final int? midi;

  /// Dauer in Vierteln (nur Bass und Klavier).
  final double length;
}

/// Ein Stück der Begleitung, höchstens ein paar Takte.
class BandPart {
  const BandPart({
    required this.style,
    required this.tempo,
    required this.beatsPerBar,
    required this.root,
    required this.bars,
    required this.next,
    this.firstBar = 0,
    this.totalBars = 4,
    this.crash = false,
    this.seed = 0,
    this.extensions = const {},
  });

  final BandStyle style;
  final int tempo;

  /// 4 oder 3.
  final int beatsPerBar;

  /// Tonklasse des Grundtons der Tonleiter.
  final int root;

  /// Akkord für jeden Takt.
  final List<BandChord> bars;

  /// Was danach kommt (Tonklasse des Grundtons, Akkord): Der Bass geht
  /// darauf zu.
  final (int, BandChord) next;

  /// Der wievielte Takt der ganzen Folge der erste ist und wie lang sie ist
  /// (für Übergänge des Schlagzeugs).
  final int firstBar;
  final int totalBars;

  /// Mit einem Beckenschlag beginnen.
  final bool crash;
  final int seed;

  /// Tonklassen, die das Klavier als Farbe (None) dazunehmen darf.
  final Set<int> extensions;

  double get beats => (bars.length * beatsPerBar).toDouble();
  double get secondsPerBeat => 60 / tempo;
  double get seconds => beats * secondsPerBeat;
}

/// Schreibt aus Stil und Akkorden die Stimmen der drei Instrumente. Alles ist
/// für Prova erfunden, keine Vorlage aus einem Lied.
class Groove {
  Groove(this.part) : _random = Random(part.seed);

  final BandPart part;
  final Random _random;

  int get _n => part.beatsPerBar;

  /// Wo die zweite Achtel liegt: bei Swing als Triole, je schneller, desto
  /// gerader.
  double get _off {
    if (part.style != BandStyle.swing) return 0.5;
    return (0.667 - (part.tempo - 140) * 0.0011).clamp(0.6, 0.667);
  }

  double _vary(double v) => (v * (0.93 + _random.nextDouble() * 0.14)).clamp(0.05, 1.0);

  /// Einzähler: ein Takt mit den Stöcken.
  static List<BandNote> countIn(int beatsPerBar) => [
    for (var b = 0; b < beatsPerBar; b++) BandNote(b.toDouble(), b == 0 ? 0.95 : 0.7, drum: Drum.stick),
  ];

  // ---------- Schlagzeug ----------

  List<BandNote> drums() {
    final out = <BandNote>[];
    if (part.crash && (part.style == BandStyle.rock || part.style == BandStyle.funk)) {
      out.add(const BandNote(0, 0.55, drum: Drum.crash));
    }
    for (var bar = 0; bar < part.bars.length; bar++) {
      final last = part.firstBar + bar == part.totalBars - 1;
      final odd = (part.firstBar + bar).isOdd;
      final t = (bar * _n).toDouble();
      void hit(Drum d, double beat, double v) => out.add(BandNote(t + beat, _vary(v), drum: d));
      switch (part.style) {
        case BandStyle.rock:
          _rock(hit, odd, last);
        case BandStyle.funk:
          _funk(hit, odd, last);
        case BandStyle.swing:
          _swing(hit, odd, last);
        case BandStyle.bossa:
          _bossa(hit, odd, last);
        case BandStyle.ballad:
          _ballad(hit, odd, last);
      }
    }
    return out;
  }

  void _rock(void Function(Drum, double, double) hit, bool odd, bool fill) {
    final fillFrom = fill ? _n - 1.0 : 99.0;
    for (var e = 0; e < _n * 2; e++) {
      if (e / 2 < fillFrom) hit(Drum.hat, e / 2, e.isEven ? 0.75 : 0.5);
    }
    if (_n == 4) {
      for (final b in odd ? const [0.0, 1.5, 2.5] : const [0.0, 2.0, 2.5]) {
        hit(Drum.kick, b, 0.9);
      }
      hit(Drum.snare, 1, 0.85);
      if (!fill) hit(Drum.snare, 3, 0.88);
    } else {
      hit(Drum.kick, 0, 0.9);
      if (odd) hit(Drum.kick, 1.5, 0.7);
      hit(Drum.snare, 1, 0.6);
      if (!fill) hit(Drum.snare, 2, 0.85);
    }
    if (fill) {
      hit(Drum.kick, fillFrom, 0.85);
      hit(Drum.snare, fillFrom, 0.75);
      hit(Drum.snare, fillFrom + 0.25, 0.6);
      hit(Drum.tomHigh, fillFrom + 0.5, 0.8);
      hit(Drum.tomLow, fillFrom + 0.75, 0.85);
    }
  }

  void _funk(void Function(Drum, double, double) hit, bool odd, bool fill) {
    // Sehr schnell wären Sechzehntel auf der Hi-Hat nur noch Rauschen.
    final step = part.tempo > 126 ? 0.5 : 0.25;
    final open = _n - 0.5;
    for (var b = 0.0; b < _n; b += step) {
      if (b == open && odd) {
        hit(Drum.openHat, b, 0.6);
      } else if (!(odd && b > open)) {
        hit(Drum.hat, b, b % 1 == 0 ? 0.72 : (b % 0.5 == 0 ? 0.55 : 0.32));
      }
    }
    if (_n == 4) {
      for (final b in odd ? const [0.0, 0.75, 2.75] : const [0.0, 0.75, 2.5]) {
        hit(Drum.kick, b, b == 0 ? 0.95 : 0.8);
      }
      hit(Drum.snare, 1, 0.88);
      hit(Drum.snare, 3, 0.9);
      if (part.tempo <= 126) {
        hit(Drum.ghost, 1.75, 0.4);
        hit(Drum.ghost, 2.25, 0.4);
        if (fill) {
          hit(Drum.snare, 3.5, 0.6);
          hit(Drum.snare, 3.75, 0.75);
        }
      }
    } else {
      hit(Drum.kick, 0, 0.95);
      hit(Drum.kick, odd ? 1.5 : 0.75, 0.78);
      hit(Drum.snare, 1, 0.7);
      hit(Drum.snare, 2, 0.88);
      if (part.tempo <= 126) hit(Drum.ghost, 1.75, 0.38);
    }
  }

  void _swing(void Function(Drum, double, double) hit, bool odd, bool fill) {
    final off = _off;
    for (var b = 0; b < _n; b++) {
      hit(Drum.ride, b.toDouble(), b.isOdd ? 0.78 : 0.62);
      hit(Drum.softKick, b.toDouble(), 0.4);
    }
    if (_n == 4) {
      hit(Drum.ride, 1 + off, 0.5);
      hit(Drum.ride, 3 + off, 0.5);
      hit(Drum.pedalHat, 1, 0.6);
      hit(Drum.pedalHat, 3, 0.6);
    } else {
      hit(Drum.ride, 1 + off, 0.5);
      hit(Drum.pedalHat, 1, 0.6);
    }
    // Die Snare antwortet hie und da leise.
    if (_random.nextDouble() < 0.6) hit(Drum.ghost, _random.nextInt(_n) + off, 0.5);
    if (fill) {
      hit(Drum.ghost, _n - 1.0, 0.7);
      hit(Drum.snare, _n - 1 + off, 0.5);
    }
  }

  void _bossa(void Function(Drum, double, double) hit, bool odd, bool fill) {
    for (var e = 0; e < _n * 2; e++) {
      hit(Drum.shaker, e / 2, e.isEven ? 0.6 : 0.42);
    }
    for (var b = 0; b < _n; b += 2) {
      hit(Drum.softKick, b.toDouble(), 0.75);
      if (b + 1.5 < _n) hit(Drum.softKick, b + 1.5, 0.5);
    }
    // Clave mit dem Stock auf dem Rand, über zwei Takte.
    final clave = _n == 4
        ? (odd ? const [1.0, 2.5] : const [0.0, 1.5, 3.0])
        : (odd ? const [1.0, 2.0] : const [0.0, 1.5]);
    for (final b in clave) {
      hit(Drum.rim, b, 0.7);
    }
    for (var b = 1; b < _n; b += 2) {
      hit(Drum.pedalHat, b.toDouble(), 0.4);
    }
  }

  void _ballad(void Function(Drum, double, double) hit, bool odd, bool fill) {
    for (var e = 0; e < _n * 2; e++) {
      hit(Drum.hat, e / 2, e.isEven ? 0.42 : 0.26);
    }
    hit(Drum.softKick, 0, 0.9);
    if (_n == 4) {
      hit(Drum.softKick, odd ? 2.5 : 2, 0.7);
      hit(Drum.rim, 1, 0.55);
      hit(Drum.rim, 3, 0.6);
    } else {
      if (odd) hit(Drum.softKick, 1.5, 0.55);
      hit(Drum.rim, 2, 0.55);
    }
    if (fill) hit(Drum.openHat, _n - 0.5, 0.32);
  }

  // ---------- Bass ----------

  /// Tiefste Lage des Basses: E bis Dis.
  static int bassNote(int pitchClass) => 28 + mod(pitchClass - 28, 12);

  int _rootOf(int scaleRoot, BandChord c) => bassNote(scaleRoot + c.at.semitones);

  BandChord _chordAt(int bar) => bar < part.bars.length ? part.bars[bar] : part.next.$2;
  int _scaleRootAt(int bar) => bar < part.bars.length ? part.root : part.next.$1;

  List<BandNote> bass() {
    final out = <BandNote>[];
    for (var bar = 0; bar < part.bars.length; bar++) {
      final chord = part.bars[bar];
      final root = _rootOf(part.root, chord);
      final next = _rootOf(_scaleRootAt(bar + 1), _chordAt(bar + 1));
      final semis = chord.semitones;
      // „Quinte“ des Akkords (vermindert, übermässig …), sonst der Ton, der
      // ihr am nächsten liegt.
      final fifth = semis.reduce((a, b) => (a - 7).abs() <= (b - 7).abs() ? a : b);
      final third = semis.firstWhere((s) => s >= 3, orElse: () => 12);
      final low = root + fifth - 12 >= 28 ? root + fifth - 12 : root + fifth;
      final t = (bar * _n).toDouble();
      void play(double beat, int midi, double len, double v) =>
          out.add(BandNote(t + beat, _vary(v), midi: midi, length: len));
      final moves = next != root;
      final approach = next > root ? next - 1 : next + 1;
      switch (part.style) {
        case BandStyle.rock:
          for (var e = 0; e < _n * 2; e++) {
            final lastEighth = e == _n * 2 - 1;
            play(e / 2, lastEighth && moves ? approach : root, 0.44, e.isEven ? 0.85 : 0.68);
          }
        case BandStyle.funk:
          final seventh = semis.last >= 9 ? root + semis.last : root + 12;
          play(0, root, 0.6, 0.95);
          play(0.75, root, 0.2, 0.7);
          if (_n == 4) {
            play(1.5, root + 12, 0.2, 0.75);
            play(2.5, bar.isOdd ? low : root, 0.35, 0.85);
            play(3, seventh, 0.2, 0.62);
            play(3.5, moves ? approach : root + fifth, 0.35, 0.78);
          } else {
            play(1.5, root + 12, 0.2, 0.75);
            play(2.5, moves ? approach : root + fifth, 0.35, 0.78);
          }
        case BandStyle.swing:
          final walk = _walk(root, semis, next);
          for (var b = 0; b < _n; b++) {
            play(b.toDouble(), walk[b], 0.92, b == 0 ? 0.85 : 0.75);
          }
        case BandStyle.bossa:
          play(0, root, 1.35, 0.85);
          if (_n == 4) {
            play(1.5, low, 0.45, 0.62);
            play(2, low, 1.35, 0.8);
            play(3.5, moves ? next : root, 0.45, 0.62);
          } else {
            play(1.5, low, 0.45, 0.62);
            play(2, low, 0.92, 0.75);
          }
        case BandStyle.ballad:
          if (_n == 4) {
            play(0, root, 1.9, 0.85);
            play(2, bar.isOdd ? root + third : low, 1.4, 0.7);
            play(3.5, moves ? approach : low, 0.45, 0.55);
          } else {
            play(0, root, 1.9, 0.85);
            play(2, moves ? approach : low, 0.9, 0.62);
          }
      }
    }
    return out;
  }

  /// Gehender Bass: auf eins der Grundton, dann Akkordtöne in eine Richtung,
  /// am Schluss ein Halbton vor dem nächsten Grundton.
  List<int> _walk(int root, List<int> semis, int next) {
    final tones = [
      for (final o in const [-12, 0, 12])
        for (final s in semis)
          if (root + o + s >= 28 && root + o + s <= 48) root + o + s,
    ]..sort();
    final i = tones.indexOf(root);
    final up = i < 2 || next > root || (next == root && _random.nextBool());
    final line = [root];
    for (var k = 1; k < _n - 1; k++) {
      line.add(tones[(up ? i + k : i - k).clamp(0, tones.length - 1)]);
    }
    // Von der näheren Seite her, aber nie zweimal derselbe Ton.
    var last = line.last > next ? next + 1 : next - 1;
    if (last == line.last || last < 28) last = last < next ? next + 1 : max(28, next - 1);
    if (last == line.last) last = next + 2;
    line.add(last);
    return line;
  }

  // ---------- Klavier ----------

  List<BandNote> piano() {
    final out = <BandNote>[];
    final voicings = [for (var bar = 0; bar <= part.bars.length; bar++) _voicing(bar)];
    // Eine Stimmlage nach der anderen: jede möglichst nah an der vorigen.
    var before = const [55, 59, 62, 67];
    final placed = <List<int>>[];
    for (final v in voicings) {
      before = _near(v, before);
      placed.add(before);
    }
    for (var bar = 0; bar < part.bars.length; bar++) {
      final t = (bar * _n).toDouble();
      final now = placed[bar], after = placed[bar + 1];
      final odd = (part.firstBar + bar).isOdd;
      final off = _off;
      void chord(double beat, double len, double v, [List<int>? notes]) {
        final vel = _vary(v);
        final list = notes ?? now;
        for (var i = 0; i < list.length; i++) {
          // Der oberste Ton singt, die Mitte bleibt zurück.
          final weight = i == list.length - 1 ? 1.0 : 0.82;
          out.add(BandNote(t + beat, vel * weight, midi: list[i], length: len));
        }
      }

      // Vorgezogen auf die letzte Achtel: schon der nächste Akkord. Am Ende
      // des Stücks bleibt sie weg, der nächste Teil beginnt auf eins.
      final canPush = bar < part.bars.length - 1;
      switch (part.style) {
        case BandStyle.rock:
          chord(0, 1.4, 0.8);
          chord(1.5, 0.45, 0.62);
          if (_n == 4) {
            chord(2.5, 1.3, 0.7);
          } else {
            chord(2, 0.9, 0.6);
          }
        case BandStyle.funk:
          if (odd) {
            chord(0.5, 0.18, 0.7);
            chord(1.75, 0.18, 0.62);
            if (_n == 4) chord(3.25, 0.4, 0.72);
          } else {
            chord(0, 0.22, 0.78);
            chord(1.5, 0.18, 0.62);
            if (_n == 4) chord(2.25, 0.4, 0.72);
          }
        case BandStyle.swing:
          if (odd) {
            chord(off, 0.3, 0.62);
            chord(_n == 4 ? 2 + off : 2, 0.9, 0.68);
            if (canPush && _n == 4 && _random.nextBool()) chord(3 + off, 0.3, 0.6, after);
          } else {
            chord(0, _random.nextBool() ? 1.2 : 0.35, 0.68);
            chord(1 + off, 0.35, 0.6);
          }
        case BandStyle.bossa:
          if (odd) {
            chord(0.5, 0.4, 0.55);
            chord(_n == 4 ? 2 : 1.5, 0.9, 0.62);
            if (_n == 4) chord(3.5, 0.45, 0.55, canPush ? after : now);
          } else {
            chord(0, 1.2, 0.62);
            chord(1.5, 0.9, 0.55);
            if (_n == 4) chord(3, 0.8, 0.58);
          }
        case BandStyle.ballad:
          // Zerlegt in Achteln, alles klingt bis zum Taktende weiter.
          final order = _n == 4 ? const [0, 1, 2, 3, 2, 1, 2, 3] : const [0, 1, 2, 3, 2, 1];
          for (var e = 0; e < order.length; e++) {
            final k = min(order[e], now.length - 1);
            final v = e == 0 ? 0.72 : (order[e] == 3 ? 0.6 : 0.48);
            out.add(BandNote(t + e / 2, _vary(v), midi: now[k], length: _n - e / 2));
          }
      }
    }
    return out;
  }

  /// Tonklassen für das Klavier: im Rock schlichte Dreiklänge mit Septime,
  /// sonst ohne Grundton (den hat der Bass), dafür mit None, wenn sie passt.
  List<int> _voicing(int bar) {
    final c = _chordAt(bar);
    final scaleRoot = _scaleRootAt(bar);
    final root = scaleRoot + c.at.semitones;
    final semis = c.quality == '7alt' ? const [4, 10, 3, 8] : c.semitones;
    final triad = c.semitones.length == 3;
    final rootless = part.style != BandStyle.rock && !triad;
    final out = <int>{
      for (final s in semis)
        if (s != 0 || !rootless) mod(root + s, 12),
    };
    if (rootless && out.length < 4) {
      final ninth = mod(root + 2, 12);
      // Die None nur, wenn sie zur Tonleiter gehört. Sonst der Grundton.
      final shift = mod(scaleRoot - part.root, 12);
      out.add(c.away || part.extensions.contains(mod(ninth - shift, 12)) ? ninth : mod(root, 12));
    }
    if (triad) out.add(mod(root, 12));
    return out.toList();
  }

  /// Verteilt die Tonklassen eng um das mittlere C, möglichst nah am vorigen
  /// Akkord.
  static List<int> _near(List<int> pcs, List<int> before) {
    final sorted = [...pcs]..sort();
    List<int>? best;
    var bestCost = double.infinity;
    double centre(List<int> v) => v.reduce((a, b) => a + b) / v.length;
    for (var inv = 0; inv < sorted.length; inv++) {
      for (var base = 50; base <= 62; base++) {
        if (base % 12 != sorted[inv]) continue;
        final v = <int>[base];
        for (var k = 1; k < sorted.length; k++) {
          final pc = sorted[(inv + k) % sorted.length];
          v.add(v.last + 1 + mod(pc - v.last - 1, 12));
        }
        // Dreiklänge bekommen den untersten Ton oben nochmals.
        if (v.length == 3) v.add(v.first + 12);
        if (v.last > 76) continue;
        // Nah bleiben, in der Mitte bleiben, oben keine Halbtonreibung.
        var cost = (centre(v) - centre(before)).abs() + (centre(v) - 61).abs() * 0.6;
        if (v.last - v[v.length - 2] == 1) cost += 6;
        if (v[1] - v[0] == 1) cost += 2;
        if (cost < bestCost) {
          bestCost = cost;
          best = v;
        }
      }
    }
    return best!;
  }
}
