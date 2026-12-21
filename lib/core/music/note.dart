/// Töne mit Schreibweise. Prova unterscheidet immer, wie ein Ton geschrieben
/// wird: Fis und Ges klingen gleich, sind aber verschiedene Töne. Nur so
/// stimmt jede Tonleiter in jeder Tonart (Ces in G-Superlokrisch, nicht H).
library;

/// Stammtöne. `b` ist das deutsche H.
enum Letter { c, d, e, f, g, a, b }

/// Halbtöne von C aus für jeden Stammton.
const naturalSemitones = [0, 2, 4, 5, 7, 9, 11];

/// Positiver Rest (auch für negative Zahlen).
int mod(int a, int n) => ((a % n) + n) % n;

/// Ein geschriebener Ton ohne Oktave: Stammton plus Vorzeichen.
/// [alter]: −2 = Doppel-♭, −1 = ♭, 0 = ohne, 1 = ♯, 2 = Doppel-♯.
class Note {
  const Note(this.letter, [this.alter = 0]);

  final Letter letter;
  final int alter;

  /// Tonklasse 0–11 (C = 0, Cis/Des = 1 … H = 11).
  int get pitchClass => mod(naturalSemitones[letter.index] + alter, 12);

  /// Ton, der [steps] Stammtöne höher geschrieben wird und [semitones]
  /// Halbtöne höher klingt. Null, wenn dafür mehr als zwei Vorzeichen nötig
  /// wären (das kommt in vernünftigen Tonarten nicht vor).
  Note? above(int steps, int semitones) {
    final letter = Letter.values[mod(this.letter.index + steps, 7)];
    final target = mod(pitchClass + semitones, 12);
    var alter = mod(target - naturalSemitones[letter.index], 12);
    if (alter > 6) alter -= 12;
    if (alter.abs() > 2) return null;
    return Note(letter, alter);
  }

  /// Der gleich klingende Ton auf dem Nachbar-Stammton (Cis ↔ Des, E ↔ Fes).
  /// Bevorzugt die Fassung mit einem einfachen Vorzeichen.
  Note? get enharmonic {
    for (final step in const [1, -1]) {
      final other = above(step, 0);
      if (other != null && other.alter.abs() <= 1 && other != this) return other;
    }
    return null;
  }

  /// Schlüssel zum Speichern, z. B. „G“, „Ab“, „F#“, „Cbb“.
  String get key {
    final sign = alter < 0 ? 'b' * -alter : '#' * alter;
    return '${letter.name.toUpperCase()}$sign';
  }

  static Note? tryParse(String? key) {
    if (key == null) return null;
    final m = RegExp(r'^([A-Ga-g])(bb|b|##|#)?$').firstMatch(key.trim());
    if (m == null) return null;
    final sign = m.group(2) ?? '';
    final alter = sign.startsWith('#') ? sign.length : -sign.length;
    return Note(Letter.values.byName(m.group(1)!.toLowerCase()), alter);
  }

  @override
  bool operator ==(Object other) => other is Note && other.letter == letter && other.alter == alter;

  @override
  int get hashCode => Object.hash(letter, alter);

  @override
  String toString() => key;
}

/// Ein Intervall über dem Grundton, so wie es in einer Tonleiter steht:
/// Stufe (1–7) und Abstand in Halbtönen. ♭3 = Stufe 3, 3 Halbtöne.
class Interval {
  const Interval(this.degree, this.semitones);

  /// 1 = Grundton, 3 = Terz, 7 = Septime.
  final int degree;
  final int semitones;

  /// Halbtöne der Dur-Tonleiter auf jeder Stufe: daran misst sich ♭ und ♯.
  static const _major = [0, 2, 4, 5, 7, 9, 11];

  /// Abweichung von Dur: −1 = ♭, 1 = ♯.
  int get alteration {
    var a = semitones - _major[degree - 1];
    if (a > 6) a -= 12;
    if (a < -6) a += 12;
    return a;
  }

  /// Aus der üblichen Schreibweise: „1“, „b3“, „#4“, „bb7“.
  static Interval parse(String s) {
    final m = RegExp(r'^(bb|b|##|#)?([1-7])$').firstMatch(s);
    if (m == null) throw FormatException('Unbekanntes Intervall: $s');
    final sign = m.group(1) ?? '';
    final alter = sign.startsWith('#') ? sign.length : -sign.length;
    final degree = int.parse(m.group(2)!);
    return Interval(degree, mod(_major[degree - 1] + alter, 12));
  }

  @override
  bool operator ==(Object other) => other is Interval && other.degree == degree && other.semitones == semitones;

  @override
  int get hashCode => Object.hash(degree, semitones);
}
