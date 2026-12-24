import '../../app/l10n.dart';
import 'guitar.dart';
import 'hand_position.dart';
import 'names.dart';
import 'scales.dart';

/// Wie das Griffbrett in handliche Stücke geteilt wird.
enum PatternKind {
  /// Vier Bünde, einen pro Finger (wie in Paket 1).
  frets,

  /// Gleich viele Töne auf jeder Saite (meist drei, bei der Pentatonik zwei).
  perString,

  /// Fünf Formen um den Grundton, benannt nach den Griffen C, A, G, E und D.
  caged;

  /// Name in der Auswahl. [perString]: wie viele Töne pro Saite.
  String label(int perString) => switch (this) {
    frets => tr('Vier Bünde', 'Four frets'),
    PatternKind.perString => tr('$perString Töne pro Saite', '$perString notes per string'),
    caged => 'CAGED',
  };
}

/// Ein Stück des Griffbretts, das man mit einer Hand spielt.
class BoardPattern {
  const BoardPattern({
    required this.kind,
    required this.id,
    required this.name,
    required this.from,
    required this.to,
    this.cells,
    this.capo = 0,
  });

  final PatternKind kind;

  /// Fester Schlüssel innerhalb der Art: Bund des Zeigefingers (vier Bünde),
  /// Stufe, mit der das Muster beginnt (Töne pro Saite, 0 = Grundton), oder
  /// Form (CAGED, 0 = C … 4 = D).
  final int id;

  /// „5. Lage“, „Muster 2“, „E-Form“.
  final String name;

  /// Bereich, der hell bleibt (Bünde, einschliesslich).
  final int from;
  final int to;

  /// Bei „Töne pro Saite“: genau diese Stellen. Sonst gilt der ganze Bereich.
  final Set<FretPosition>? cells;

  /// Bund des Kapodasters (gehört als „leere Saite“ zur ersten Lage).
  final int capo;

  bool contains(FretPosition p) {
    final c = cells;
    if (c != null) return c.contains(p);
    return p.fret >= from && p.fret <= to;
  }

  /// „Bund 3 bis 8“.
  String get detail => tr('Bund $from bis $to', 'Frets $from to $to');

  @override
  bool operator ==(Object other) => other is BoardPattern && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// Alle Muster einer Art für eine Tonleiter auf einer Gitarre.
class Patterns {
  Patterns._();

  static List<BoardPattern> of(PatternKind kind, Scale scale, Guitar guitar) => switch (kind) {
    PatternKind.frets => frets(guitar),
    PatternKind.perString => perString(scale, guitar),
    PatternKind.caged => caged(scale, guitar),
  };

  /// Wie viele Töne pro Saite: drei bei sieben und mehr Tönen, zwei bei der
  /// Pentatonik und anderen kurzen Tonleitern, vier bei der chromatischen.
  static int notesPerString(Scale scale) {
    final k = scale.notes.length;
    if (k <= 6) return 2;
    if (k <= 9) return 3;
    return 4;
  }

  /// Die Töne der Tonleiter in einem Muster von tief nach hoch, jeder Ton
  /// einmal (bei doppelten Tönen der auf der tieferen Saite).
  static List<FretPosition> run(Scale scale, Guitar guitar, BoardPattern pattern) {
    final byMidi = <int, FretPosition>{};
    for (var str = 6; str >= 1; str--) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(str, f);
        if (!pattern.contains(p) || !scale.contains(guitar.pitchClassAt(p))) continue;
        byMidi.putIfAbsent(guitar.midiAt(p), () => p);
      }
    }
    final keys = byMidi.keys.toList()..sort();
    return [for (final k in keys) byMidi[k]!];
  }

  /// Tiefster Grundton, der sich spielen lässt (MIDI).
  static int? lowestRoot(Scale scale, Guitar guitar, BoardPattern? pattern) {
    int? best;
    for (var s = 1; s <= 6; s++) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(s, f);
        if (pattern != null && !pattern.contains(p)) continue;
        final midi = guitar.midiAt(p);
        if (midi % 12 != scale.root.pitchClass) continue;
        if (best == null || midi < best) best = midi;
      }
    }
    return best;
  }

  // ---------- Vier Bünde ----------

  static List<BoardPattern> frets(Guitar guitar) => [
    for (var s = HandPosition.first(guitar); s <= HandPosition.lastStart(guitar); s++)
      fromHand(HandPosition(s), guitar),
  ];

  static BoardPattern fromHand(HandPosition h, Guitar guitar) => BoardPattern(
    kind: PatternKind.frets,
    id: h.start,
    name: h.name,
    from: h.start == guitar.capo + 1 ? guitar.capo : h.start,
    to: h.last,
    capo: guitar.capo,
  );

  // ---------- Töne pro Saite ----------

  /// Ein Muster pro Stufe: Es beginnt auf der tiefsten Saite mit dieser Stufe,
  /// dann folgen auf jeder Saite die nächsten Töne der Tonleiter.
  /// Muster, die nicht ganz aufs Griffbrett passen, fallen weg.
  static List<BoardPattern> perString(Scale scale, Guitar guitar) {
    final n = notesPerString(scale);
    final k = scale.notes.length;
    final low = guitar.tuning.strings[5].midi;
    final result = <BoardPattern>[];
    for (var d = 0; d < k; d++) {
      final pc = (scale.root.pitchClass + scale.intervals[d].semitones) % 12;
      // Tiefste Stelle dieser Stufe auf der tiefsten Saite (ab dem Kapodaster).
      var start = low + guitar.capo;
      while (start % 12 != pc) {
        start++;
      }
      for (final first in [start, start + 12]) {
        final cells = _walk(scale, guitar, first, d, n);
        if (cells == null) continue;
        final frets = cells.map((c) => c.fret);
        result.add(
          BoardPattern(
            kind: PatternKind.perString,
            id: d,
            name: tr('Muster ${d + 1}', 'Pattern ${d + 1}'),
            from: frets.reduce((a, b) => a < b ? a : b),
            to: frets.reduce((a, b) => a > b ? a : b),
            cells: cells,
            capo: guitar.capo,
          ),
        );
        break;
      }
    }
    return result;
  }

  /// Muster, die nicht aufs Griffbrett passen: Stufe und wie viele Bünde
  /// es dafür bräuchte.
  static List<(int, int)> perStringTooLong(Scale scale, Guitar guitar) {
    final fitting = {for (final p in perString(scale, guitar)) p.id};
    final roomy = Guitar(tuning: guitar.tuning, capo: guitar.capo, frets: 36);
    return [
      for (final p in perString(scale, roomy))
        if (!fitting.contains(p.id)) (p.id, p.to),
    ];
  }

  /// Von [firstMidi] (Stufe [degree]) aus die Tonleiter hinauf, [n] Töne pro
  /// Saite, von der tiefsten zur höchsten Saite. Null, wenn eine Stelle nicht
  /// spielbar ist.
  static Set<FretPosition>? _walk(Scale scale, Guitar guitar, int firstMidi, int degree, int n) {
    final k = scale.notes.length;
    final cells = <FretPosition>{};
    var midi = firstMidi;
    var d = degree;
    for (var string = 6; string >= 1; string--) {
      final open = guitar.tuning.strings[string - 1].midi;
      for (var i = 0; i < n; i++) {
        final p = FretPosition(string, midi - open);
        if (!guitar.playable(p)) return null;
        cells.add(p);
        // Nächster Ton der Tonleiter.
        final next = (d + 1) % k;
        final step = (scale.intervals[next].semitones - scale.intervals[d].semitones + 12) % 12;
        midi += step == 0 ? 12 : step;
        d = next;
      }
    }
    return cells;
  }

  // ---------- CAGED ----------

  static const cagedNames = ['C', 'A', 'G', 'E', 'D'];

  /// Bereiche der fünf Formen für den Grundton C (ohne Kapodaster), so wie
  /// sie auf dem Griffbrett aufeinander folgen. Für andere Grundtöne wird
  /// verschoben.
  static const _cagedC = [(0, 3), (2, 5), (4, 8), (7, 10), (9, 13)];

  /// Die fünf Formen, nach ihrer Lage auf dem Griffbrett geordnet (die
  /// tiefste zuerst). Eine Form am Sattel darf dort angeschnitten sein.
  static List<BoardPattern> caged(Scale scale, Guitar guitar) {
    final diff = tuningShift(guitar.tuning);
    if (diff == null) return const [];
    // Der Kapodaster ist der neue Sattel: von ihm aus gerechnet. Bei Moll
    // (kleine Terz, keine grosse) liegt die Terz einen Bund höher, die Formen
    // rücken mit (die E-Form von A-Moll liegt im 5. bis 8. Bund).
    final minor = scale.contains(scale.root.pitchClass + 3) && !scale.contains(scale.root.pitchClass + 4);
    final shift = scale.root.pitchClass + diff - guitar.capo + (minor ? 1 : 0);
    final result = <BoardPattern>[];
    for (var i = 0; i < 5; i++) {
      final (lo, hi) = _cagedC[i];
      final width = hi - lo;
      var a = (lo + shift) % 12;
      if (a < 0) a += 12;
      // Möglichst weit unten, am Sattel darf ein Bund fehlen.
      if (a - 12 >= -2) a -= 12;
      var from = guitar.capo + a;
      var to = from + width;
      if (to > guitar.frets && from - 12 >= guitar.capo - 2) {
        from -= 12;
        to -= 12;
      }
      if (from < guitar.capo) from = guitar.capo;
      if (to > guitar.frets || to - from < 2) continue;
      result.add(
        BoardPattern(
          kind: PatternKind.caged,
          id: i,
          name: tr('${cagedNames[i]}-Form', '${cagedNames[i]} shape'),
          from: from,
          to: to,
          capo: guitar.capo,
        ),
      );
    }
    result.sort((a, b) => a.from.compareTo(b.from));
    return result;
  }

  /// Um wie viele Halbtöne alle Saiten tiefer gestimmt sind als in der
  /// Standardstimmung (einen Halbton tiefer: 1). Null, wenn die Saiten nicht
  /// alle gleich verschoben sind: Dann gibt es keine CAGED-Formen.
  static int? tuningShift(Tuning t) {
    final d = Tuning.standard.strings[0].midi - t.strings[0].midi;
    for (var i = 1; i < 6; i++) {
      if (Tuning.standard.strings[i].midi - t.strings[i].midi != d) return null;
    }
    return d;
  }

  /// Das gespeicherte Muster ([id]) oder, falls es das nicht mehr gibt, das
  /// nächstliegende. Null = ganzes Griffbrett.
  static BoardPattern? pick(PatternKind kind, int? id, Scale scale, Guitar guitar) {
    if (id == null) return null;
    final all = of(kind, scale, guitar);
    if (all.isEmpty) return null;
    for (final p in all) {
      if (p.id == id) return p;
    }
    if (kind == PatternKind.frets) {
      return fromHand(HandPosition.clampTo(id, guitar), guitar);
    }
    return all.first;
  }

  /// Text zu einem Muster in der Auswahl: „ab ♭2 · Bund 4 bis 8“.
  static String describe(BoardPattern p, Scale scale) {
    if (p.kind == PatternKind.perString) {
      final i = intervalLabel(scale.intervals[p.id]);
      return tr('ab $i · ${p.detail}', 'from $i · ${p.detail}');
    }
    return p.detail;
  }
}
