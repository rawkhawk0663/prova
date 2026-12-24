import '../../app/l10n.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/scales.dart';
import '../../core/practice/round.dart';

/// Texte der Übungen.
class PracticeText {
  PracticeText._();

  static String title(Exercise e) => switch (e) {
    Exercise.gaps => tr('Lücken füllen', 'Fill the gaps'),
    Exercise.find => tr('Töne finden', 'Find the notes'),
    Exercise.name => tr('Tonleiter erkennen', 'Name the scale'),
    Exercise.play => tr('Tonleiter spielen', 'Play the scale'),
  };

  static String what(Exercise e) => switch (e) {
    Exercise.gaps => tr(
      'Auf dem Griffbrett fehlen Töne. Tippe an, wo sie liegen.',
      'Some notes are missing. Tap where they belong.',
    ),
    Exercise.find => tr(
      'Prova nennt einen Ton, du tippst alle Stellen an.',
      'Prova names a note, you tap every place it occurs.',
    ),
    Exercise.name => tr(
      'Prova spielt oder zeigt eine Tonleiter, du wählst den Namen.',
      'Prova plays or shows a scale, you pick its name.',
    ),
    Exercise.play => tr(
      'Du spielst auf deiner Gitarre, Prova hört über das Mikrofon mit.',
      'You play your guitar, Prova listens through the microphone.',
    ),
  };

  /// Intervall eines Tons über dem Grundton, auch ausserhalb der Tonleiter.
  static String intervalOf(Scale scale, int pitchClass) {
    final i = scale.indexOf(pitchClass);
    if (i != null) return intervalLabel(scale.intervals[i]);
    const plain = ['1', 'b2', '2', 'b3', '3', '4', 'b5', '5', 'b6', '6', 'b7', '7'];
    return intervalLabel(Interval.parse(plain[mod(pitchClass - scale.root.pitchClass, 12)]));
  }

  static String noteOf(Scale scale, int pitchClass, NoteNaming naming) {
    final i = scale.indexOf(pitchClass);
    return noteName(i != null ? scale.notes[i] : commonSpelling(pitchClass), naming);
  }

  /// „♭4“, „♭4 und ♭6“, „♭4, 5 und ♭6“.
  static String list(List<String> items) {
    if (items.length < 2) return items.join();
    return '${items.sublist(0, items.length - 1).join(', ')} ${tr('und', 'and')} ${items.last}';
  }
}
