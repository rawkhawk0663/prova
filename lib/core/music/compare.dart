import '../../app/l10n.dart';
import 'names.dart';
import 'note.dart';
import 'scales.dart';

/// Vergleich zweier Tonleitern auf demselben Grundton: Was ist anders?
class ScaleComparison {
  ScaleComparison(this.scale, this.other) {
    final mine = {for (final i in scale.intervals) mod(i.semitones, 12)};
    final theirs = {for (final i in other.intervals) mod(i.semitones, 12)};
    for (var k = 0; k < scale.intervals.length; k++) {
      if (!theirs.contains(scale.intervals[k].semitones % 12)) changed.add(k);
    }
    for (var k = 0; k < other.intervals.length; k++) {
      if (!mine.contains(other.intervals[k].semitones % 12)) missing.add(k);
    }
    // Paare auf derselben Stufe: „♭4 statt 4“.
    for (final k in changed) {
      final degree = scale.intervals[k].degree;
      for (final m in missing) {
        if (other.intervals[m].degree == degree && !insteadOf.containsValue(m)) {
          insteadOf[k] = m;
          break;
        }
      }
    }
  }

  final Scale scale;

  /// Die Tonleiter, mit der verglichen wird (gleicher Grundton).
  final Scale other;

  /// Stellen in [scale], deren Ton in [other] fehlt.
  final changed = <int>[];

  /// Stellen in [other], deren Ton in [scale] fehlt.
  final missing = <int>[];

  /// Zu einer Stelle in [changed] die Stelle in [missing] auf derselben Stufe.
  final insteadOf = <int, int>{};

  bool get same => changed.isEmpty && missing.isEmpty;

  /// „statt 4“ für eine Stelle in [scale], sonst null.
  String? insteadLabel(int k) {
    final m = insteadOf[k];
    if (m != null) return tr('statt ${intervalLabel(other.intervals[m])}', 'not ${intervalLabel(other.intervals[m])}');
    if (changed.contains(k)) return tr('neu', 'new');
    return null;
  }

  /// „♭4 statt 4“, „dazu ♯4“, „ohne 5“, durch Kommas getrennt.
  String summary() {
    if (same) return tr('Die gleichen Töne', 'The same notes');
    final parts = <String>[];
    for (final k in changed) {
      final mine = intervalLabel(scale.intervals[k]);
      final m = insteadOf[k];
      if (m != null) {
        parts.add(
          tr(
            '$mine statt ${intervalLabel(other.intervals[m])}',
            '$mine instead of ${intervalLabel(other.intervals[m])}',
          ),
        );
      } else {
        parts.add(tr('dazu $mine', 'adds $mine'));
      }
    }
    for (final m in missing) {
      if (insteadOf.containsValue(m)) continue;
      parts.add(tr('ohne ${intervalLabel(other.intervals[m])}', 'no ${intervalLabel(other.intervals[m])}'));
    }
    return parts.join(', ');
  }

  /// Bekannte Tonleitern, mit denen sich gut vergleichen lässt.
  static const familiar = [
    'ionian',
    'aeolian',
    'dorian',
    'mixolydian',
    'phrygian',
    'lydian',
    'locrian',
    'melodic_minor',
    'harmonic_minor',
    'major_pentatonic',
    'minor_pentatonic',
  ];

  /// Wie viele Töne sich unterscheiden (in beiden Richtungen gezählt).
  static int distance(ScaleType a, ScaleType b) {
    final x = {for (final i in a.intervals) i.semitones % 12};
    final y = {for (final i in b.intervals) i.semitones % 12};
    return x.difference(y).length + y.difference(x).length;
  }

  /// Die bekannten Tonleitern, die [t] am nächsten sind (die nächste zuerst).
  static List<ScaleType> suggestions(ScaleType t, {int count = 3}) {
    final list = [
      for (final id in familiar)
        if (id != t.id) Scales.byId(id),
    ];
    final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
    list.sort((a, b) {
      final d = distance(t, a).compareTo(distance(t, b));
      return d != 0 ? d : order[a.id]!.compareTo(order[b.id]!);
    });
    return list.take(count).toList();
  }
}
