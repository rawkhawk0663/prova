import '../../app/l10n.dart';
import '../../core/band/progressions.dart';
import '../../core/music/names.dart';
import '../../core/music/scales.dart';
import '../explore/scale_text.dart';

/// Texte rund um die Band.
class BandText {
  BandText._();

  static String _list(List<String> v) =>
      v.length < 2 ? v.join() : '${v.sublist(0, v.length - 1).join(', ')} ${tr('und', 'and')} ${v.last}';

  static List<String> _symbols(Progression p, Scale scale, NoteNaming naming, {required bool away}) => {
    for (final c in p.bars)
      if (c.away == away) c.symbol(scale, naming),
  }.toList();

  /// Kurzer Name der Folge: „G7alt, Cmaj7“ oder „nur Gm7“.
  static String name(Progression p, Scale scale, NoteNaming naming) {
    final spans = p.spans;
    if (spans.length == 1) {
      final c = spans.first.$1.symbol(scale, naming);
      return tr('nur $c', '$c only');
    }
    if (p.length == 12) {
      final c = p.bars.first.symbol(scale, naming);
      return tr('12 Takte Blues über $c', '12-bar blues on $c');
    }
    return [for (final (c, _, _) in spans) c.symbol(scale, naming)].join(', ');
  }

  /// Was die Band spielt und wo die Tonleiter passt.
  static String overview(Progression p, Scale scale, NoteNaming naming) {
    final fits = _list(_symbols(p, scale, naming, away: false));
    final other = _symbols(p, scale, naming, away: true);
    final full = ScaleText.full(scale, naming);
    if (other.isEmpty) return tr('Die Band spielt $fits. $full passt dazu.', 'The band plays $fits. $full fits.');
    return tr(
      '$full passt zu $fits. Bei ${_list(other)} spielst du Akkordtöne.',
      '$full fits $fits. Over ${_list(other)}, play chord tones.',
    );
  }

  static String chord(BandChord c, Scale scale, NoteNaming naming) {
    final notes = c.notesIn(scale).map((n) => noteName(n, naming)).join(', ');
    final head = '${c.symbol(scale, naming)}: $notes.';
    if (!c.away) return head;
    return '$head ${tr('Hier passen nur die Akkordtöne.', 'Only the chord tones fit here.')}';
  }

  /// „Takt 1“, „Takt 1–2“.
  static String bars(int from, int count) {
    final range = count == 1 ? '${from + 1}' : '${from + 1}–${from + count}';
    return tr('Takt $range', count == 1 ? 'Bar $range' : 'Bars $range');
  }
}
