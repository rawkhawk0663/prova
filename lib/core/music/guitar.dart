import '../../app/l10n.dart';
import 'names.dart';
import 'note.dart';

/// Eine Stelle auf dem Griffbrett. Saite 1 ist die höchste (e'), 6 die tiefste.
class FretPosition {
  const FretPosition(this.string, this.fret);
  final int string;
  final int fret;

  @override
  bool operator ==(Object other) => other is FretPosition && other.string == string && other.fret == fret;

  @override
  int get hashCode => Object.hash(string, fret);

  @override
  String toString() => '$string/$fret';
}

/// Eine leere Saite: geschriebener Ton und klingende Höhe (MIDI, E2 = 40).
class OpenString {
  const OpenString(this.note, this.midi);
  final Note note;
  final int midi;
}

/// Eine Stimmung der sechs Saiten.
class Tuning {
  const Tuning({required this.id, required this.nameDe, required this.nameEn, required this.strings});

  /// Fester Schlüssel zum Speichern (nie übersetzen).
  final String id;
  final String nameDe;
  final String nameEn;

  /// Index 0 = Saite 1 (die höchste) … Index 5 = Saite 6 (die tiefste).
  final List<OpenString> strings;

  String get name => tr(nameDe, nameEn);

  /// Töne von tief nach hoch, z. B. „E A D G H E“.
  String label(NoteNaming naming) => strings.reversed.map((s) => noteName(s.note, naming)).join(' ');

  static const _e = Letter.e, _a = Letter.a, _d = Letter.d, _g = Letter.g, _b = Letter.b, _f = Letter.f;

  static const standard = Tuning(
    id: 'standard',
    nameDe: 'Standard',
    nameEn: 'Standard',
    strings: [
      OpenString(Note(_e), 64),
      OpenString(Note(_b), 59),
      OpenString(Note(_g), 55),
      OpenString(Note(_d), 50),
      OpenString(Note(_a), 45),
      OpenString(Note(_e), 40),
    ],
  );

  static const presets = [
    standard,
    Tuning(
      id: 'drop_d',
      nameDe: 'Drop D',
      nameEn: 'Drop D',
      strings: [
        OpenString(Note(_e), 64),
        OpenString(Note(_b), 59),
        OpenString(Note(_g), 55),
        OpenString(Note(_d), 50),
        OpenString(Note(_a), 45),
        OpenString(Note(_d), 38),
      ],
    ),
    Tuning(
      id: 'dadgad',
      nameDe: 'DADGAD',
      nameEn: 'DADGAD',
      strings: [
        OpenString(Note(_d), 62),
        OpenString(Note(_a), 57),
        OpenString(Note(_g), 55),
        OpenString(Note(_d), 50),
        OpenString(Note(_a), 45),
        OpenString(Note(_d), 38),
      ],
    ),
    Tuning(
      id: 'open_g',
      nameDe: 'Open G',
      nameEn: 'Open G',
      strings: [
        OpenString(Note(_d), 62),
        OpenString(Note(_b), 59),
        OpenString(Note(_g), 55),
        OpenString(Note(_d), 50),
        OpenString(Note(_g), 43),
        OpenString(Note(_d), 38),
      ],
    ),
    Tuning(
      id: 'open_d',
      nameDe: 'Open D',
      nameEn: 'Open D',
      strings: [
        OpenString(Note(_d), 62),
        OpenString(Note(_a), 57),
        OpenString(Note(_f, 1), 54),
        OpenString(Note(_d), 50),
        OpenString(Note(_a), 45),
        OpenString(Note(_d), 38),
      ],
    ),
    Tuning(
      id: 'half_down',
      nameDe: 'Einen Halbton tiefer',
      nameEn: 'Half step down',
      strings: [
        OpenString(Note(_e, -1), 63),
        OpenString(Note(_b, -1), 58),
        OpenString(Note(_g, -1), 54),
        OpenString(Note(_d, -1), 49),
        OpenString(Note(_a, -1), 44),
        OpenString(Note(_e, -1), 39),
      ],
    ),
  ];

  /// Schlüssel der eigenen Stimmung.
  static const customId = 'custom';

  /// Eigene Stimmung: jede Saite um [offsets] Halbtöne gegenüber Standard
  /// verschoben (Index 0 = Saite 1).
  static Tuning custom(List<int> offsets) => Tuning(
    id: customId,
    nameDe: 'Eigene',
    nameEn: 'Custom',
    strings: [
      for (var i = 0; i < 6; i++)
        () {
          final midi = standard.strings[i].midi + (i < offsets.length ? offsets[i] : 0);
          return OpenString(commonSpelling(midi), midi);
        }(),
    ],
  );

  /// Wie weit eine Saite der eigenen Stimmung verschoben werden darf.
  static const customRange = 5;

  static Tuning byId(String? id, {List<int> customOffsets = const []}) {
    if (id == customId) return custom(customOffsets);
    for (final t in presets) {
      if (t.id == id) return t;
    }
    return standard;
  }
}

/// Die Gitarre, wie sie gerade eingestellt ist: Stimmung, Kapodaster, Bünde.
class Guitar {
  const Guitar({this.tuning = Tuning.standard, this.capo = 0, this.frets = 15});

  final Tuning tuning;

  /// Bund des Kapodasters (0 = ohne). Davor wird nichts gegriffen.
  final int capo;

  /// Anzahl Bünde auf dem Griffbrett.
  final int frets;

  static const fretChoices = [12, 15, 19, 22, 24];
  static const maxCapo = 9;

  /// Klingender Ton an einer Stelle (MIDI).
  int midiAt(FretPosition p) => tuning.strings[p.string - 1].midi + p.fret;

  int pitchClassAt(FretPosition p) => mod(midiAt(p), 12);

  /// Lässt sich die Stelle spielen? (Nicht hinter dem Kapodaster.)
  bool playable(FretPosition p) => p.fret >= capo && p.fret <= frets;

  /// Alle spielbaren Stellen, an denen genau dieser Ton klingt.
  List<FretPosition> positionsOfMidi(int midi) => [
    for (var s = 1; s <= 6; s++)
      if (midi - tuning.strings[s - 1].midi case final f when f >= capo && f <= frets) FretPosition(s, f),
  ];

  /// Höchster spielbarer Ton.
  int get highestMidi => tuning.strings.map((s) => s.midi).reduce((a, b) => a > b ? a : b) + frets;

  /// Tiefster spielbarer Ton.
  int get lowestMidi => tuning.strings.map((s) => s.midi).reduce((a, b) => a < b ? a : b) + capo;
}
