import '../../app/l10n.dart';
import 'names.dart';
import 'note.dart';
import 'scales.dart';

/// Ein Akkord auf einer Stufe der Tonleiter: jeder zweite Ton, von der Stufe
/// aus geschichtet (Terzen).
class ScaleChord {
  const ScaleChord({required this.degree, required this.root, required this.steps, required this.semitones});

  /// Stufe (0 = Grundton der Tonleiter).
  final int degree;

  /// Grundton des Akkords.
  final Note root;

  /// Welche Töne der Tonleiter dazugehören (Stellen in der Tonleiter).
  final List<int> steps;

  /// Abstände vom Grundton des Akkords in Halbtönen (0, 3, 6, 10 …).
  final List<int> semitones;

  bool get isTriad => steps.length == 3;

  /// Zeichen hinter dem Grundton: „“, „m“, „°“, „+“, „maj7“, „m7♭5“ …
  /// Null, wenn sich der Akkord nicht üblich benennen lässt.
  String? get suffix {
    final key = semitones.skip(1).join(',');
    return _names[key];
  }

  static const _names = {
    '4,7': '',
    '3,7': 'm',
    '3,6': '°',
    '4,8': '+',
    '4,6': '(♭5)',
    '2,7': 'sus2',
    '5,7': 'sus4',
    '4,7,11': 'maj7',
    '4,7,10': '7',
    '3,7,10': 'm7',
    '3,7,11': 'm(maj7)',
    '3,6,10': 'm7♭5',
    '3,6,9': '°7',
    '4,8,11': 'maj7♯5',
    '4,8,10': '7♯5',
    '4,6,10': '7♭5',
    '4,6,11': 'maj7♭5',
    '3,8,10': 'm7♯5',
    '2,6,10': '7♭5sus2',
  };

  /// „Gm7♭5“, „Asmaj7“, „B°“. Lässt sich der Akkord nicht üblich benennen,
  /// stehen die Abstände in Klammern.
  String symbol(NoteNaming naming) {
    final s = suffix;
    final r = noteName(root, naming);
    if (s != null) return '$r$s';
    return '$r (${semitones.skip(1).map(_interval).join(' ')})';
  }

  static String _interval(int semis) =>
      const {1: '♭2', 2: '2', 3: '♭3', 4: '3', 5: '4', 6: '♭5', 7: '5', 8: '♯5', 9: '6', 10: '♭7', 11: '7'}[semis]!;

  /// Stufe als römische Zahl: gross bei grosser Terz, klein bei kleiner
  /// (I, ii, ♭III …). Das Vorzeichen zeigt die Abweichung von Dur.
  String roman(Scale scale) {
    const numerals = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];
    final i = scale.intervals[degree];
    final n = numerals[i.degree - 1];
    final major = semitones.length > 1 && semitones[1] >= 4;
    return '${signOf(i.alteration)}${major ? n : n.toLowerCase()}';
  }
}

/// Die Akkorde einer Tonleiter.
class ScaleChords {
  ScaleChords._();

  /// Stufenakkorde gibt es nur bei Tonleitern mit sieben Tönen, in denen jede
  /// Stufe genau einmal vorkommt (Dur, Moll und ihre Modi …).
  static bool available(Scale scale) {
    if (scale.notes.length != 7) return false;
    final degrees = {for (final i in scale.intervals) i.degree};
    return degrees.length == 7;
  }

  /// Drei- ([size] = 3) oder Vierklänge auf jeder Stufe.
  static List<ScaleChord> of(Scale scale, int size) {
    if (!available(scale)) return const [];
    final k = scale.notes.length;
    return [
      for (var d = 0; d < k; d++)
        () {
          final steps = [for (var j = 0; j < size; j++) (d + 2 * j) % k];
          final base = scale.intervals[d].semitones;
          return ScaleChord(
            degree: d,
            root: scale.notes[d],
            steps: steps,
            semitones: [for (final s in steps) mod(scale.intervals[s].semitones - base, 12)],
          );
        }(),
    ];
  }

  /// Zu welchem Akkord die Tonleiter typischerweise gespielt wird, als Zeichen
  /// hinter dem Grundton („7alt“ für Superlokrisch). Null, wenn es keinen gibt.
  static String? fitSuffix(ScaleType t) => const {
    'ionian': 'maj7',
    'dorian': 'm7',
    'phrygian': 'm7',
    'lydian': 'maj7♯11',
    'mixolydian': '7',
    'aeolian': 'm7',
    'locrian': 'm7♭5',
    'melodic_minor': 'm(maj7)',
    'dorian_b2': '7sus4♭9',
    'lydian_augmented': 'maj7♯5',
    'lydian_dominant': '7♯11',
    'mixolydian_b6': '7♭13',
    'locrian_n2': 'm7♭5',
    'altered': '7alt',
    'harmonic_minor': 'm(maj7)',
    'locrian_n6': 'm7♭5',
    'ionian_s5': 'maj7♯5',
    'dorian_s4': 'm7♯11',
    'phrygian_dominant': '7♭9',
    'lydian_s2': 'maj7♯11',
    'ultralocrian': '°7',
    'major_pentatonic': '6',
    'minor_pentatonic': 'm7',
    'minor_blues': '7',
    'major_blues': '7',
    'whole_tone': '7♯5',
    'half_whole': '7♭9',
    'whole_half': '°7',
    'harmonic_major': 'maj7♭13',
    'bebop_dominant': '7',
    'bebop_major': 'maj7',
    'hungarian_minor': 'm(maj7)',
  }[t.id];

  /// „passt zu G7alt“. Null, wenn es keinen typischen Akkord gibt.
  static String? fitText(Scale scale, NoteNaming naming) {
    final s = fitSuffix(scale.type);
    if (s == null) return null;
    final chord = '${noteName(scale.root, naming)}$s';
    return tr('passt zu $chord', 'fits $chord');
  }
}
