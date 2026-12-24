import '../music/names.dart';
import '../music/note.dart';
import '../music/scales.dart';

/// Akkorde der Band: Zeichen hinter dem Grundton und die Töne als Intervalle.
/// Bei grossen Akkorden (7alt) nur die wichtigsten Töne: Sie leuchten auf dem
/// Griffbrett, und fast die ganze Tonleiter zu färben hilft niemandem.
const _qualities = {
  '': '1 3 5',
  'm': '1 b3 5',
  '6': '1 3 5 6',
  'm6': '1 b3 5 6',
  'maj7': '1 3 5 7',
  '7': '1 3 5 b7',
  'm7': '1 b3 5 b7',
  'm(maj7)': '1 b3 5 7',
  'm7b5': '1 b3 b5 b7',
  '°7': '1 b3 b5 bb7',
  'maj7#5': '1 3 #5 7',
  'maj7#11': '1 3 #4 7',
  '7#11': '1 3 #4 b7',
  '7#5': '1 3 #5 b7',
  '7b5': '1 3 b5 b7',
  '7b9': '1 3 5 b7 b2',
  '7b13': '1 3 b6 b7',
  '7alt': '1 3 #5 b7',
  '7sus4b9': '1 4 b7 b2',
};

/// Ein Akkord der Begleitung, unabhängig von der Tonart.
class BandChord {
  const BandChord(this.at, this.quality, {this.away = false});

  /// Grundton des Akkords über dem Grundton der Tonleiter.
  final Interval at;

  /// Zeichen hinter dem Grundton, mit b und # („m7b5“).
  final String quality;

  /// Zu diesem Akkord passt die Tonleiter nicht mehr ganz: Hier löst sich die
  /// Spannung auf, oder ein anderer Klang kommt dazwischen.
  final bool away;

  /// Aus „4:maj7*“: Stufe, Art, * = [away].
  static BandChord parse(String s) {
    final away = s.endsWith('*');
    final parts = (away ? s.substring(0, s.length - 1) : s).split(':');
    if (!_qualities.containsKey(parts[1])) throw FormatException('Unbekannter Akkord: $s');
    return BandChord(Interval.parse(parts[0]), parts[1], away: away);
  }

  /// Töne als Intervalle über dem Grundton des Akkords.
  List<Interval> get tones => [for (final t in _qualities[quality]!.split(' ')) Interval.parse(t)];

  /// Dasselbe in Halbtönen, aufsteigend ab 0.
  List<int> get semitones => [for (final t in tones) t.semitones]..sort();

  Note rootIn(Scale scale) =>
      scale.root.above(at.degree - 1, at.semitones) ?? commonSpelling(scale.root.pitchClass + at.semitones);

  /// Die Töne des Akkords, geschrieben wie in der Tonleiter (die Terz von
  /// G7alt heisst in G-Superlokrisch Ces). Passt die Tonleiter nicht, zählt
  /// der Akkord: In Cmaj7 heisst derselbe Ton H.
  List<Note> notesIn(Scale scale) {
    final root = rootIn(scale);
    return [
      for (final t in tones)
        () {
          final pc = mod(root.pitchClass + t.semitones, 12);
          final i = away ? null : scale.indexOf(pc);
          return i != null ? scale.notes[i] : root.above(t.degree - 1, t.semitones) ?? commonSpelling(pc);
        }(),
    ];
  }

  String symbol(Scale scale, NoteNaming naming) =>
      '${noteName(rootIn(scale), naming)}${quality.replaceAll('b', flatSign).replaceAll('#', sharpSign)}';

  @override
  bool operator ==(Object other) =>
      other is BandChord && other.at == at && other.quality == quality && other.away == away;

  @override
  int get hashCode => Object.hash(at, quality, away);
}

/// Eine Akkordfolge: ein Akkord pro Takt, 4 oder 12 Takte.
class Progression {
  const Progression(this.id, this.bars);

  /// Fester Schlüssel zum Speichern, zugleich die Folge selbst.
  final String id;
  final List<BandChord> bars;

  int get length => bars.length;

  static Progression parse(String s) => Progression(s, [for (final c in s.split(' ')) BandChord.parse(c)]);

  /// Gleiche Akkorde hintereinander zusammengefasst: (Akkord, erster Takt, Takte).
  List<(BandChord, int, int)> get spans {
    final out = <(BandChord, int, int)>[];
    for (var i = 0; i < bars.length; i++) {
      if (out.isNotEmpty && out.last.$1 == bars[i]) {
        final (c, from, n) = out.removeLast();
        out.add((c, from, n + 1));
      } else {
        out.add((bars[i], i, 1));
      }
    }
    return out;
  }
}

/// Die Akkordfolgen zu jeder Tonleiter. Von Hand ausgesucht: die erste ist
/// die typische, die letzte immer nur der Grundakkord.
class Progressions {
  Progressions._();

  static List<Progression> of(ScaleType t) =>
      _cache.putIfAbsent(t.id, () => [for (final s in _table[t.id]!) Progression.parse(s)]);

  static final _cache = <String, List<Progression>>{};

  static Progression pick(ScaleType t, String? id) {
    final all = of(t);
    for (final p in all) {
      if (p.id == id) return p;
    }
    return all.first;
  }

  static const _blues = '1:7 1:7 1:7 1:7 4:7 4:7 1:7 1:7 5:7 4:7 1:7 5:7';

  static const _table = {
    'ionian': ['1:maj7 6:m7 2:m7 5:7', '1: 5: 6:m 4:', '1:maj7 1:maj7 1:maj7 1:maj7'],
    'dorian': ['1:m7 4:7 1:m7 4:7', '1:m7 1:m7 b3:maj7 4:7', '1:m7 1:m7 1:m7 1:m7'],
    'phrygian': ['1:m7 b2:maj7 1:m7 b2:maj7', '1:m b2: b3: b2:', '1:m7 1:m7 1:m7 1:m7'],
    'lydian': ['1:maj7 2:7 1:maj7 2:7', '1:maj7#11 1:maj7#11 7:m7 6:m7', '1:maj7#11 1:maj7#11 1:maj7#11 1:maj7#11'],
    'mixolydian': ['1:7 b7:maj7 4:maj7 1:7', '1: b7: 4: 1:', '1:7 1:7 1:7 1:7'],
    'aeolian': ['1:m7 b6:maj7 b3:maj7 b7:7', '1:m b7: b6: b7:', '1:m7 1:m7 1:m7 1:m7'],
    'locrian': ['1:m7b5 4:7b9* b7:m7 b7:m7', '1:m7b5 b2:maj7 1:m7b5 b2:maj7', '1:m7b5 1:m7b5 1:m7b5 1:m7b5'],
    'melodic_minor': ['1:m(maj7) 4:7 1:m6 5:7', '1:m6 1:m6 1:m6 1:m6'],
    'dorian_b2': ['1:7sus4b9 1:7sus4b9 b7:m6 b7:m6', '1:7sus4b9 1:7sus4b9 1:7sus4b9 1:7sus4b9'],
    'lydian_augmented': ['1:maj7#5 2:7 1:maj7#5 6:m6', '1:maj7#5 1:maj7#5 1:maj7#5 1:maj7#5'],
    'lydian_dominant': ['1:7#11 1:7#11 2:7 2:7', '1:7#11 1:7#11 7:maj7* 7:maj7*', '1:7#11 1:7#11 1:7#11 1:7#11'],
    'mixolydian_b6': ['1:7b13 1:7b13 4:m6 4:m6', '1:7b13 1:7b13 1:7b13 1:7b13'],
    'locrian_n2': ['1:m7b5 4:7alt* b7:m7* b7:m7*', '1:m7b5 b6:7 1:m7b5 b7:7', '1:m7b5 1:m7b5 1:m7b5 1:m7b5'],
    'altered': [
      '1:7alt 1:7alt 4:maj7* 4:maj7*',
      '5:m7* 1:7alt 4:maj7* 4:maj7*',
      '1:7alt 1:7alt 4:m6* 4:m6*',
      '1:7alt 1:7alt 1:7alt 1:7alt',
    ],
    'harmonic_minor': ['1:m 4:m7 5:7b9 1:m', '1:m b6: 5:7 1:m', '1:m 1:m 1:m 1:m'],
    'locrian_n6': ['1:m7b5 4:7b9 b7:m b7:m', '1:m7b5 1:m7b5 1:m7b5 1:m7b5'],
    'ionian_s5': ['1:maj7#5 4:maj7 3:7 6:m', '1:maj7#5 1:maj7#5 1:maj7#5 1:maj7#5'],
    'dorian_s4': ['1:m7 2:7 1:m7 2:7', '1:m7 1:m7 1:m7 1:m7'],
    'phrygian_dominant': ['1:7b9 1:7b9 4:m 4:m', '1: b2:maj7 b7:m 1:', '1:7b9 1:7b9 1:7b9 1:7b9'],
    'lydian_s2': ['1:maj7 1:maj7 7:7 3:m', '1:maj7#11 1:maj7#11 1:maj7#11 1:maj7#11'],
    'ultralocrian': ['1:°7 1:°7 b2:m b2:m', '1:°7 1:°7 1:°7 1:°7'],
    'major_pentatonic': ['1: 5: 6:m 4:', '1:6 6:m7 2:m7 5:7', '1:6 1:6 1:6 1:6'],
    'minor_pentatonic': ['1:m b6: b7: 1:m', '1:m7 1:m7 4:m7 b7:7', _blues, '1:m7 1:m7 1:m7 1:m7'],
    'minor_blues': [_blues, '1:m7 1:m7 1:m7 1:m7 4:m7 4:m7 1:m7 1:m7 b6:7 5:7 1:m7 5:7', '1:7 1:7 1:7 1:7'],
    'major_blues': [_blues, '1:7 1:7 1:7 1:7'],
    'whole_tone': ['1:7#5 1:7#5 4:maj7* 4:maj7*', '1:7#5 1:7#5 1:7#5 1:7#5'],
    'half_whole': ['1:7b9 1:7b9 4:maj7* 4:maj7*', '1:7b9 1:7b9 1:7b9 1:7b9'],
    'whole_half': ['1:°7 1:°7 b2:m7* b2:m7*', '1:°7 1:°7 1:°7 1:°7'],
    'chromatic': ['1:7 1:7 1:7 1:7'],
    'harmonic_major': ['1:maj7 4:m 1:maj7 5:7b9', '1:maj7 1:maj7 1:maj7 1:maj7'],
    'bebop_dominant': ['5:m7 1:7 4:maj7 4:maj7', '1:7 1:7 1:7 1:7'],
    'bebop_major': ['1:6 6:m7 2:m7 5:7', '1:6 1:6 1:6 1:6'],
    'hungarian_minor': ['1:m b6:maj7 2:7b5 5:', '1:m 1:m 1:m 1:m'],
  };
}
