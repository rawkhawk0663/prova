import 'dart:math';

import '../music/compare.dart';
import '../music/guitar.dart';
import '../music/hand_position.dart';
import '../music/note.dart';
import '../music/patterns.dart';
import '../music/scales.dart';
import '../settings.dart';
import 'progress.dart';

/// Die Übungen.
enum Exercise {
  /// In der Lage fehlen Töne, du tippst an, wo sie liegen.
  gaps,

  /// Prova nennt ein Intervall oder einen Ton, du findest alle Stellen.
  find,

  /// Prova spielt oder zeigt eine Tonleiter, du wählst den Namen.
  name,

  /// Du spielst die Tonleiter auf der Gitarre, Prova hört zu (siehe
  /// `PlayRun`, eigener Bildschirm).
  play,
}

/// Eine Frage auf dem Griffbrett.
sealed class Question {
  Question(this.scale, this.pattern, Guitar guitar)
    : cells = {
        for (var str = 1; str <= 6; str++)
          for (var f = guitar.capo; f <= guitar.frets; f++)
            if (FretPosition(str, f) case final p when pattern == null || pattern.contains(p))
              p: ?scale.indexOf(guitar.pitchClassAt(p)),
      };

  final Scale scale;

  /// Die Lage. Null = ganzes Griffbrett (nur beim Erkennen).
  final BoardPattern? pattern;

  /// Alle Töne der Tonleiter in der Lage: Stelle → Ton der Tonleiter.
  final Map<FretPosition, int> cells;
}

/// Lücken füllen: [hidden] fehlt auf dem Griffbrett.
class GapQuestion extends Question {
  GapQuestion(super.scale, super.pattern, super.guitar);
  late final Set<FretPosition> hidden;
}

/// Töne finden: alle Stellen von [step] in der Lage.
class FindQuestion extends Question {
  FindQuestion(super.scale, super.pattern, super.guitar, this.step);
  final int step;

  Set<FretPosition> get targets => {
    for (final e in cells.entries)
      if (e.value == step) e.key,
  };
}

/// Tonleiter erkennen: [options] zur Auswahl, richtig ist die von [scale].
class NameQuestion extends Question {
  NameQuestion(super.scale, super.pattern, super.guitar, this.options);
  final List<ScaleType> options;
}

/// Eine Runde: stellt Fragen passend zu den Einstellungen. Was unsicher ist,
/// kommt öfter dran.
class PracticeRound {
  PracticeRound(this.exercise, this.settings, this.progress, {Random? random}) : _random = random ?? Random() {
    _keys = settings.practiceAllKeys ? circleOfFifths(settings.root, settings.scaleType) : [settings.root];
  }

  final Exercise exercise;
  final ProvaSettings settings;
  final PracticeProgress progress;
  final Random _random;
  late final List<Note> _keys;

  int? _lastStep;
  int? _lastPattern;
  String? _lastName;

  bool get allKeys => settings.practiceAllKeys;

  /// Anzahl Fragen: durch alle Tonarten genau eine pro Tonart.
  int get length => allKeys ? 12 : (exercise == Exercise.gaps ? 5 : 10);

  /// Frage Nummer [i] (ab 0).
  Question question(int i) {
    final root = _keys[i % _keys.length];
    return switch (exercise) {
      Exercise.gaps => _gaps(Scale(root, settings.scaleType)),
      Exercise.find => _find(Scale(root, settings.scaleType)),
      Exercise.name => _name(root),
      Exercise.play => throw UnsupportedError('Spielen hat einen eigenen Ablauf (PlayRun)'),
    };
  }

  // ---------- Lage ----------

  /// Die gewählte Lage. Beim ganzen Griffbrett jedes Mal eine andere mit vier
  /// Bünden, unsichere öfter.
  BoardPattern _patternFor(Scale scale) {
    final guitar = settings.guitar;
    final chosen = Patterns.pick(settings.positionKind, settings.patternChoice, scale, guitar);
    if (chosen != null) return chosen;
    final all = Patterns.frets(guitar);
    // Kapodaster so weit oben, dass keine ganze Lage mehr Platz hat.
    if (all.isEmpty) return Patterns.fromHand(HandPosition.clampTo(1, guitar), guitar);
    final p = _pick(all, (p) => p.id == _lastPattern && all.length > 1 ? 0 : 1.2 - progress.strengthOf(scale.type, p));
    _lastPattern = p.id;
    return p;
  }

  // ---------- Lücken ----------

  GapQuestion _gaps(Scale scale) {
    final pattern = _patternFor(scale);
    final q = GapQuestion(scale, pattern, settings.guitar);
    final left = {...q.cells};
    final hidden = <FretPosition>{};
    final count = min(allKeys ? 3 : 4, max(1, q.cells.length ~/ 2));
    while (hidden.length < count && left.isNotEmpty) {
      // Ein Grundton bleibt immer stehen, sonst fehlt der Anhaltspunkt.
      final roots = left.values.where((s) => s == 0).length;
      final free = [
        for (final e in left.entries)
          if (e.value != 0 || roots > 1) e,
      ];
      if (free.isEmpty) break;
      final e = _pick(free, (e) => progress.weight(PracticeProgress.stepKey('gaps', scale.type, pattern, e.value)));
      hidden.add(e.key);
      left.remove(e.key);
    }
    q.hidden = hidden;
    return q;
  }

  // ---------- Finden ----------

  FindQuestion _find(Scale scale) {
    final pattern = _patternFor(scale);
    final steps = {...FindQuestion(scale, pattern, settings.guitar, 0).cells.values}.toList()..sort();
    final step = _pick(
      steps,
      (s) => s == _lastStep && steps.length > 1
          ? 0
          : progress.weight(PracticeProgress.stepKey('find', scale.type, pattern, s)),
    );
    _lastStep = step;
    return FindQuestion(scale, pattern, settings.guitar, step);
  }

  // ---------- Erkennen ----------

  /// Aus diesen Tonleitern wird gefragt. „Bekannt“ heisst: die Modi von Dur,
  /// die Moll-Arten, die Pentatoniken und die gerade gewählte.
  static List<ScaleType> pool(ProvaSettings s) => [
    for (final t in Scales.all)
      if (t.id != 'chromatic' && (s.practiceAllScales || ScaleComparison.familiar.contains(t.id) || t.id == s.scaleId))
        t,
  ];

  NameQuestion _name(Note from) {
    final all = pool(settings);
    final type = _pick(
      all,
      (t) => t.id == _lastName ? 0 : progress.weight(PracticeProgress.nameKey(t, hear: settings.practiceHear)),
    );
    _lastName = type.id;
    final root = allKeys ? spell(from.pitchClass, type) : from;
    final scale = Scale(root, type);
    // Gezeigt wird immer der ganze Bereich der Lage, nicht nur ein Muster mit
    // drei Tönen pro Saite: Sonst liesse sich nicht sagen, ob ein Ton fehlt.
    final guitar = settings.guitar;
    final p = Patterns.pick(settings.positionKind, settings.patternChoice, scale, guitar);
    final window = p == null
        ? null
        : BoardPattern(kind: PatternKind.frets, id: p.from, name: p.name, from: p.from, to: p.to, capo: p.capo);
    final others = [
      for (final t in all)
        if (t.id != type.id && _distinct(scale, Scale(root, t), window, guitar)) t,
    ]..sort((a, b) => ScaleComparison.distance(type, a).compareTo(ScaleComparison.distance(type, b)));
    // Ähnliche Tonleitern als falsche Antworten, aber nicht immer dieselben.
    final near = others.take(6).toList()..shuffle(_random);
    final options = [type, ...near.take(3)]..shuffle(_random);
    return NameQuestion(scale, window, guitar, options);
  }

  /// Unterscheiden sich zwei Tonleitern in dem, was zu sehen oder zu hören ist?
  bool _distinct(Scale a, Scale b, BoardPattern? window, Guitar guitar) {
    if (settings.practiceHear || window == null) return ScaleComparison.distance(a.type, b.type) > 0;
    for (var str = 1; str <= 6; str++) {
      for (var f = window.from; f <= window.to; f++) {
        final pc = guitar.pitchClassAt(FretPosition(str, f));
        if (a.contains(pc) != b.contains(pc)) return true;
      }
    }
    return false;
  }

  // ---------- Hilfen ----------

  T _pick<T>(List<T> list, double Function(T v) weight) {
    final w = [for (final v in list) weight(v)];
    var r = _random.nextDouble() * w.fold(0.0, (a, b) => a + b);
    for (var i = 0; i < list.length; i++) {
      r -= w[i];
      if (r < 0 && w[i] > 0) return list[i];
    }
    return list[w.lastIndexWhere((x) => x > 0).clamp(0, list.length - 1)];
  }

  /// Zwölf Grundtöne in Quinten, beginnend beim gewählten.
  static List<Note> circleOfFifths(Note from, ScaleType type) => [
    from,
    for (var i = 1; i < 12; i++) spell(from.pitchClass + 7 * i, type),
  ];

  /// Schreibweise des Grundtons, mit der sich die Tonleiter am leichtesten
  /// lesen lässt.
  static Note spell(int pitchClass, ScaleType type) {
    final pc = mod(pitchClass, 12);
    final candidates = [
      for (final alter in const [0, -1, 1])
        for (final l in Letter.values)
          if (Note(l, alter).pitchClass == pc) Note(l, alter),
    ];
    var best = candidates.first;
    for (final n in candidates.skip(1)) {
      if (Scale(n, type).accidentals < Scale(best, type).accidentals) best = n;
    }
    return best;
  }
}
