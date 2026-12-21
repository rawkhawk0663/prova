import 'note.dart';

/// Wie Töne heissen (Einstellung).
enum NoteNaming {
  /// C D E F G A H, Cis, Es, B, Ces, Heses.
  german,

  /// C D E F G A B, C♯, E♭, B♭, C♭, B𝄫.
  international,
}

/// Was in den Punkten auf dem Griffbrett steht.
enum LabelMode {
  /// Notennamen (G, As, B …).
  names,

  /// Intervalle zum Grundton (1, ♭2, ♭3 …).
  intervals,

  /// Stufen der Tonleiter (1, 2, 3 … in der Reihenfolge der Tonleiter).
  degrees,
}

const flatSign = '♭';
const sharpSign = '♯';
const doubleFlatSign = '𝄫';
const doubleSharpSign = '𝄪';

/// Vorzeichen als Zeichen: ♭, ♯, 𝄫, 𝄪 oder nichts.
String signOf(int alter) => switch (alter) {
  -2 => doubleFlatSign,
  -1 => flatSign,
  1 => sharpSign,
  2 => doubleSharpSign,
  _ => '',
};

/// Name eines Tons: deutsch „Fis“, „Es“, „B“, „Ces“; international
/// „F♯“, „E♭“, „B♭“, „C♭“.
String noteName(Note n, NoteNaming naming) {
  if (naming == NoteNaming.international) {
    return '${n.letter.name.toUpperCase()}${signOf(n.alter)}';
  }
  final lower = germanLower(n);
  return lower[0].toUpperCase() + lower.substring(1);
}

/// Deutscher Name klein: c, cis, cisis, ces, ceses, es, as, b, heses …
String germanLower(Note n) {
  const base = ['c', 'd', 'e', 'f', 'g', 'a', 'h'];
  final b = base[n.letter.index];
  switch (n.alter) {
    case 0:
      return b;
    case 1:
      return '${b}is';
    case 2:
      return '${b}isis';
    case -1:
      return switch (n.letter) {
        Letter.b => 'b',
        Letter.e => 'es',
        Letter.a => 'as',
        _ => '${b}es',
      };
    case -2:
      return switch (n.letter) {
        Letter.b => 'heses',
        Letter.e => 'eses',
        Letter.a => 'asas',
        _ => '${b}eses',
      };
  }
  return b;
}

/// Intervall wie „1“, „♭3“, „♯4“, „𝄫7“.
String intervalLabel(Interval i) => '${signOf(i.alteration)}${i.degree}';

/// Name einer Tonklasse ohne Tonart (für Töne ausserhalb der Tonleiter und
/// leere Saiten in eigenen Stimmungen): die übliche Schreibweise.
Note commonSpelling(int pitchClass) => const [
  Note(Letter.c),
  Note(Letter.c, 1),
  Note(Letter.d),
  Note(Letter.e, -1),
  Note(Letter.e),
  Note(Letter.f),
  Note(Letter.f, 1),
  Note(Letter.g),
  Note(Letter.a, -1),
  Note(Letter.a),
  Note(Letter.b, -1),
  Note(Letter.b),
][mod(pitchClass, 12)];
