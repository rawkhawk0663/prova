import '../../app/l10n.dart';
import 'names.dart';
import 'note.dart';

/// Gruppen in der Auswahl der Tonleitern.
enum ScaleFamily {
  major,
  melodicMinor,
  harmonicMinor,
  pentatonic,
  symmetric,
  more;

  String get label => switch (this) {
    major => tr('Dur und seine Modi', 'Major and its modes'),
    melodicMinor => tr('Melodisch Moll und seine Modi', 'Melodic minor and its modes'),
    harmonicMinor => tr('Harmonisch Moll und seine Modi', 'Harmonic minor and its modes'),
    pentatonic => tr('Pentatonik und Blues', 'Pentatonic and blues'),
    symmetric => tr('Symmetrische Tonleitern', 'Symmetric scales'),
    more => tr('Weitere', 'More'),
  };
}

/// Eine Art von Tonleiter, unabhängig von der Tonart: Name und Intervalle.
class ScaleType {
  const ScaleType({
    required this.id,
    required this.nameDe,
    required this.nameEn,
    required this.family,
    required this.formula,
    this.parentId,
    this.mode,
  });

  /// Fester Schlüssel zum Speichern (nie übersetzen).
  final String id;
  final String nameDe;
  final String nameEn;
  final ScaleFamily family;

  /// Intervalle in der üblichen Schreibweise, z. B. `['1', 'b2', 'b3' …]`.
  final List<String> formula;

  /// Bei Modi: aus welcher Tonleiter sie stammen ([parentId]) und der
  /// wievielte Modus sie sind ([mode], 1 = die Tonleiter selbst).
  final String? parentId;
  final int? mode;

  String get name => tr(nameDe, nameEn);

  /// Name ohne Zusatz in Klammern: „Superlokrisch“, „Dur“ (für knappe Stellen).
  String get shortName {
    final n = name;
    final cut = n.indexOf(' (');
    return cut > 0 ? n.substring(0, cut) : n;
  }

  List<Interval> get intervals => [for (final s in formula) Interval.parse(s)];

  /// Formel zum Anzeigen: „1 ♭2 ♭3 ♭4 ♭5 ♭6 ♭7“.
  String get formulaLabel => intervals.map(intervalLabel).join(' ');

  int get length => formula.length;
}

/// Alle Tonleitern von Prova. Neue Einträge dürfen dazukommen, die `id`
/// bestehender nie ändern (sie steht in den Einstellungen).
class Scales {
  Scales._();

  static ScaleType _mode(String id, String de, String en, ScaleFamily f, String parent, int mode, String formula) =>
      ScaleType(id: id, nameDe: de, nameEn: en, family: f, formula: formula.split(' '), parentId: parent, mode: mode);

  static ScaleType _plain(String id, String de, String en, ScaleFamily f, String formula) =>
      ScaleType(id: id, nameDe: de, nameEn: en, family: f, formula: formula.split(' '));

  static final all = <ScaleType>[
    // Dur und seine Modi
    _mode('ionian', 'Dur (Ionisch)', 'Major (Ionian)', ScaleFamily.major, 'ionian', 1, '1 2 3 4 5 6 7'),
    _mode('dorian', 'Dorisch', 'Dorian', ScaleFamily.major, 'ionian', 2, '1 2 b3 4 5 6 b7'),
    _mode('phrygian', 'Phrygisch', 'Phrygian', ScaleFamily.major, 'ionian', 3, '1 b2 b3 4 5 b6 b7'),
    _mode('lydian', 'Lydisch', 'Lydian', ScaleFamily.major, 'ionian', 4, '1 2 3 #4 5 6 7'),
    _mode('mixolydian', 'Mixolydisch', 'Mixolydian', ScaleFamily.major, 'ionian', 5, '1 2 3 4 5 6 b7'),
    _mode('aeolian', 'Moll (Äolisch)', 'Minor (Aeolian)', ScaleFamily.major, 'ionian', 6, '1 2 b3 4 5 b6 b7'),
    _mode('locrian', 'Lokrisch', 'Locrian', ScaleFamily.major, 'ionian', 7, '1 b2 b3 4 b5 b6 b7'),
    // Melodisch Moll
    _mode(
      'melodic_minor',
      'Melodisch Moll',
      'Melodic minor',
      ScaleFamily.melodicMinor,
      'melodic_minor',
      1,
      '1 2 b3 4 5 6 7',
    ),
    _mode('dorian_b2', 'Dorisch ♭2', 'Dorian ♭2', ScaleFamily.melodicMinor, 'melodic_minor', 2, '1 b2 b3 4 5 6 b7'),
    _mode(
      'lydian_augmented',
      'Lydisch übermässig',
      'Lydian augmented',
      ScaleFamily.melodicMinor,
      'melodic_minor',
      3,
      '1 2 3 #4 #5 6 7',
    ),
    _mode(
      'lydian_dominant',
      'Lydisch dominant',
      'Lydian dominant',
      ScaleFamily.melodicMinor,
      'melodic_minor',
      4,
      '1 2 3 #4 5 6 b7',
    ),
    _mode(
      'mixolydian_b6',
      'Mixolydisch ♭6',
      'Mixolydian ♭6',
      ScaleFamily.melodicMinor,
      'melodic_minor',
      5,
      '1 2 3 4 5 b6 b7',
    ),
    _mode('locrian_n2', 'Lokrisch ♮2', 'Locrian ♮2', ScaleFamily.melodicMinor, 'melodic_minor', 6, '1 2 b3 4 b5 b6 b7'),
    _mode(
      'altered',
      'Superlokrisch (alteriert)',
      'Super Locrian (altered)',
      ScaleFamily.melodicMinor,
      'melodic_minor',
      7,
      '1 b2 b3 b4 b5 b6 b7',
    ),
    // Harmonisch Moll
    _mode(
      'harmonic_minor',
      'Harmonisch Moll',
      'Harmonic minor',
      ScaleFamily.harmonicMinor,
      'harmonic_minor',
      1,
      '1 2 b3 4 5 b6 7',
    ),
    _mode(
      'locrian_n6',
      'Lokrisch ♮6',
      'Locrian ♮6',
      ScaleFamily.harmonicMinor,
      'harmonic_minor',
      2,
      '1 b2 b3 4 b5 6 b7',
    ),
    _mode('ionian_s5', 'Ionisch ♯5', 'Ionian ♯5', ScaleFamily.harmonicMinor, 'harmonic_minor', 3, '1 2 3 4 #5 6 7'),
    _mode('dorian_s4', 'Dorisch ♯4', 'Dorian ♯4', ScaleFamily.harmonicMinor, 'harmonic_minor', 4, '1 2 b3 #4 5 6 b7'),
    _mode(
      'phrygian_dominant',
      'Phrygisch dominant',
      'Phrygian dominant',
      ScaleFamily.harmonicMinor,
      'harmonic_minor',
      5,
      '1 b2 3 4 5 b6 b7',
    ),
    _mode('lydian_s2', 'Lydisch ♯2', 'Lydian ♯2', ScaleFamily.harmonicMinor, 'harmonic_minor', 6, '1 #2 3 #4 5 6 7'),
    _mode(
      'ultralocrian',
      'Ultralokrisch',
      'Ultralocrian',
      ScaleFamily.harmonicMinor,
      'harmonic_minor',
      7,
      '1 b2 b3 b4 b5 b6 bb7',
    ),
    // Pentatonik und Blues
    _plain('major_pentatonic', 'Dur-Pentatonik', 'Major pentatonic', ScaleFamily.pentatonic, '1 2 3 5 6'),
    _plain('minor_pentatonic', 'Moll-Pentatonik', 'Minor pentatonic', ScaleFamily.pentatonic, '1 b3 4 5 b7'),
    _plain('minor_blues', 'Blues in Moll', 'Minor blues', ScaleFamily.pentatonic, '1 b3 4 b5 5 b7'),
    _plain('major_blues', 'Blues in Dur', 'Major blues', ScaleFamily.pentatonic, '1 2 b3 3 5 6'),
    // Symmetrische Tonleitern
    _plain('whole_tone', 'Ganzton', 'Whole tone', ScaleFamily.symmetric, '1 2 3 #4 #5 b7'),
    _plain('half_whole', 'Halbton-Ganzton', 'Half-whole diminished', ScaleFamily.symmetric, '1 b2 #2 3 #4 5 6 b7'),
    _plain('whole_half', 'Ganzton-Halbton', 'Whole-half diminished', ScaleFamily.symmetric, '1 2 b3 4 b5 #5 6 7'),
    _plain('chromatic', 'Chromatisch', 'Chromatic', ScaleFamily.symmetric, '1 b2 2 b3 3 4 #4 5 b6 6 b7 7'),
    // Weitere
    _plain('harmonic_major', 'Harmonisch Dur', 'Harmonic major', ScaleFamily.more, '1 2 3 4 5 b6 7'),
    _plain('bebop_dominant', 'Bebop dominant', 'Bebop dominant', ScaleFamily.more, '1 2 3 4 5 6 b7 7'),
    _plain('bebop_major', 'Bebop Dur', 'Bebop major', ScaleFamily.more, '1 2 3 4 5 #5 6 7'),
    _plain('hungarian_minor', 'Ungarisch Moll', 'Hungarian minor', ScaleFamily.more, '1 2 b3 #4 5 b6 7'),
  ];

  static final _byId = {for (final s in all) s.id: s};

  static ScaleType byId(String? id) => _byId[id] ?? _byId['ionian']!;

  static ScaleType? tryById(String? id) => _byId[id];

  static List<ScaleType> inFamily(ScaleFamily f) => [
    for (final s in all)
      if (s.family == f) s,
  ];
}

/// Eine Tonleiter in einer bestimmten Tonart, mit richtiger Schreibweise.
class Scale {
  Scale(this.root, this.type) : intervals = type.intervals {
    notes = [
      for (final i in intervals)
        root.above(i.degree - 1, i.semitones) ??
            // Nur bei ganz abwegigen Grundtönen (mehr als zwei Vorzeichen):
            // dann eben die übliche Schreibweise.
            commonSpelling(root.pitchClass + i.semitones),
    ];
    for (var k = 0; k < notes.length; k++) {
      _indexOfPitchClass[notes[k].pitchClass] = k;
    }
  }

  final Note root;
  final ScaleType type;
  final List<Interval> intervals;
  late final List<Note> notes;
  final _indexOfPitchClass = <int, int>{};

  /// Stelle in der Tonleiter (0 = Grundton) oder null, wenn der Ton nicht dazugehört.
  int? indexOf(int pitchClass) => _indexOfPitchClass[mod(pitchClass, 12)];

  bool contains(int pitchClass) => indexOf(pitchClass) != null;

  /// Anzahl Vorzeichen (Doppel-♭ zählt doppelt): Mass dafür, wie leicht sich
  /// die Tonleiter lesen lässt.
  int get accidentals => notes.fold(0, (sum, n) => sum + n.alter.abs());

  /// Der gleich klingende Grundton mit der leichter lesbaren Schreibweise,
  /// falls es einen gibt (Gis-Dur → As-Dur). Null, wenn die jetzige schon gut ist.
  Note? get simplerRoot {
    final other = root.enharmonic;
    if (other == null) return null;
    final alt = Scale(other, type);
    return alt.accidentals + 2 <= accidentals ? other : null;
  }

  /// Bei Modi: die Tonleiter, aus der dieser Modus stammt (G-Superlokrisch →
  /// As-Melodisch-Moll). Null bei Tonleitern ohne Herkunft und beim 1. Modus.
  Scale? get parent {
    final mode = type.mode;
    final parentType = Scales.tryById(type.parentId);
    if (mode == null || mode == 1 || parentType == null) return null;
    // Der Grundton der Herkunft liegt so viele Stufen unter unserem Grundton,
    // wie der Modus vom ersten entfernt ist.
    final p = parentType.intervals[mode - 1];
    final parentRoot = root.above(-(p.degree - 1), -p.semitones);
    if (parentRoot == null) return null;
    return Scale(parentRoot, parentType);
  }
}
