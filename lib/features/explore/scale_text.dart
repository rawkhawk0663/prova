import '../../app/l10n.dart';
import '../../core/music/names.dart';
import '../../core/music/scales.dart';

/// Texte rund um eine Tonleiter („As-Melodisch-Moll“, „7. Modus von …“).
class ScaleText {
  ScaleText._();

  /// Name der Tonleiter mit Grundton: „G-Superlokrisch“, „As-Dur“,
  /// englisch „G Super Locrian“.
  static String full(Scale s, NoteNaming naming) {
    final root = noteName(s.root, naming);
    if (L10n.isEnglish) return '$root ${_shortName(s.type)}';
    return '$root-${_shortName(s.type).replaceAll(' ', '-')}';
  }

  /// Name ohne Zusatz in Klammern: „Superlokrisch“ statt „Superlokrisch (alteriert)“.
  static String _shortName(ScaleType t) {
    if (t.id == 'ionian') return tr('Dur', 'major');
    if (t.id == 'aeolian') return tr('Moll', 'minor');
    final n = t.name;
    final cut = n.indexOf(' (');
    final short = cut > 0 ? n.substring(0, cut) : n;
    if (!L10n.isEnglish) return short;
    // Englisch: Namen von Modi bleiben gross (Dorian), der Rest klein (melodic minor).
    const proper = {
      'Dorian',
      'Phrygian',
      'Lydian',
      'Mixolydian',
      'Locrian',
      'Super',
      'Ionian',
      'Ultralocrian',
      'Hungarian',
    };
    final first = short.split(' ').first;
    return proper.contains(first) ? short : short[0].toLowerCase() + short.substring(1);
  }

  /// Herkunft: „7. Modus von As-Melodisch-Moll“. Null ohne Herkunft.
  static String? origin(Scale s, NoteNaming naming) {
    final parent = s.parent;
    final mode = s.type.mode;
    if (parent == null || mode == null) return null;
    return tr('$mode. Modus von ${full(parent, naming)}', '${_ordinal(mode)} mode of ${full(parent, naming)}');
  }

  static String _ordinal(int n) => switch (n) {
    1 => '1st',
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };
}
