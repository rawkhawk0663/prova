import 'dart:math' show max, min;

import '../music/guitar.dart';
import '../music/note.dart';
import '../music/patterns.dart';
import '../music/scales.dart';
import '../settings.dart';
import 'round.dart';

/// Was ein gespielter Ton in der Übung bedeutet.
enum PlayVerdict {
  /// Der gesuchte Ton.
  right,

  /// Richtiger Name, aber eine andere Oktave: kein Fehler.
  octave,

  /// Der Ton von vorhin klingt noch oder kam nochmals: zählt nicht.
  again,
  wrong,
}

/// Eine Tonleiter hinauf und wieder hinunter spielen, Ton für Ton.
class PlayRun {
  PlayRun(this.scale, this.pattern, this.guitar) : up = _rising(scale, pattern, guitar) {
    midis = [...up, ...up.reversed.skip(1)];
  }

  final Scale scale;

  /// Null = ganzes Griffbrett: eine Oktave ab dem tiefsten Grundton.
  final BoardPattern? pattern;
  final Guitar guitar;

  /// Hinauf, jeder Ton einmal.
  final List<int> up;

  /// Alles, was zu spielen ist.
  late final List<int> midis;

  /// Der gesuchte Ton.
  int index = 0;

  /// Stellen im Ablauf, die nicht auf Anhieb stimmten.
  final missed = <int>{};

  /// Fehler beim jetzigen Ton.
  int slips = 0;

  bool get done => index >= midis.length;
  int get target => midis[index];
  bool get goingDown => index >= up.length;

  int stepAt(int i) => scale.indexOf(mod(midis[i], 12))!;

  PlayVerdict hear(int midi) {
    if (midi == target) {
      _next();
      return PlayVerdict.right;
    }
    if (index > 0 && midi == midis[index - 1]) return PlayVerdict.again;
    if (mod(midi - target, 12) == 0) return PlayVerdict.octave;
    slips++;
    missed.add(index);
    return PlayVerdict.wrong;
  }

  /// Den gesuchten Ton auslassen.
  void skip() {
    missed.add(index);
    _next();
  }

  void _next() {
    index++;
    slips = 0;
  }

  /// Für jede Stufe: stimmte sie jedes Mal auf Anhieb?
  Map<int, bool> get steps {
    final out = <int, bool>{};
    for (var i = 0; i < midis.length; i++) {
      out[stepAt(i)] = (out[stepAt(i)] ?? true) && !missed.contains(i);
    }
    return out;
  }

  /// Stellen auf dem Griffbrett für einen Ton. In einer Lage nur dort, und
  /// wenn er dort fehlt, so nah daran wie möglich (den Finger strecken).
  List<FretPosition> positions(int midi) => near(guitar.positionsOfMidi(midi), pattern);

  static List<FretPosition> near(List<FretPosition> all, BoardPattern? pattern) {
    if (pattern == null) return all;
    final inside = all.where(pattern.contains).toList();
    if (inside.isNotEmpty) return inside;
    int away(FretPosition p) => max(0, max(pattern.from - p.fret, p.fret - pattern.to));
    final best = all.map(away).fold(99, min);
    return [
      for (final p in all)
        if (away(p) == best) p,
    ];
  }

  static List<int> _rising(Scale scale, BoardPattern? pattern, Guitar guitar) {
    if (pattern != null) {
      final cells = Patterns.run(scale, guitar, pattern);
      if (cells.isEmpty) return const [];
      // Vier Bünde enthalten nicht immer jeden Ton. Gespielt wird trotzdem die
      // ganze Tonleiter, sonst wäre der fehlende Ton plötzlich ein Fehler.
      return [
        for (var m = guitar.midiAt(cells.first); m <= guitar.midiAt(cells.last); m++)
          if (scale.contains(mod(m, 12)) && guitar.positionsOfMidi(m).isNotEmpty) m,
      ];
    }
    final low = Patterns.lowestRoot(scale, guitar, null)!;
    return [for (final i in scale.intervals) low + i.semitones, low + 12];
  }

  /// Alle Durchgänge einer Runde: einer, oder durch alle zwölf Tonarten.
  static List<PlayRun> round(ProvaSettings s) => [
    for (final root in s.practiceAllKeys ? PracticeRound.circleOfFifths(s.root, s.scaleType) : [s.root])
      () {
        final scale = Scale(root, s.scaleType);
        final p = Patterns.pick(s.positionKind, s.patternChoice, scale, s.guitar);
        final run = PlayRun(scale, p, s.guitar);
        // Sehr hoher Kapodaster: In der Lage liegt fast nichts mehr.
        return run.up.length < 3 ? PlayRun(scale, null, s.guitar) : run;
      }(),
  ];
}
