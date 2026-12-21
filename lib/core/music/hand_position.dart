import '../../app/l10n.dart';
import 'guitar.dart';

/// Eine Lage: Der Zeigefinger liegt im Bund [start], die Hand greift vier
/// Bünde ([start] bis [start] + 3). In der ersten Lage (direkt hinter dem
/// Sattel oder dem Kapodaster) gehören die leeren Saiten dazu.
class HandPosition {
  const HandPosition(this.start);

  final int start;

  /// Wie viele Bünde eine Hand greift.
  static const span = 4;

  int get last => start + span - 1;

  /// Gehört der Bund zu dieser Lage? [capo]: Bund des Kapodasters (0 = ohne).
  bool contains(int fret, {int capo = 0}) => (fret >= start && fret <= last) || (fret == capo && start == capo + 1);

  /// Erste mögliche Lage (direkt hinter Sattel oder Kapodaster).
  static int first(Guitar g) => g.capo + 1;

  /// Letzte mögliche Lage, so dass alle vier Bünde auf dem Griffbrett liegen.
  static int lastStart(Guitar g) => g.frets - span + 1;

  /// In den erlaubten Bereich holen.
  static HandPosition clampTo(int start, Guitar g) =>
      HandPosition(start.clamp(first(g), lastStart(g) < first(g) ? first(g) : lastStart(g)));

  /// „5. Lage“
  String get name => tr('$start. Lage', 'Position $start');

  /// „Bund 5 bis 8“ (in der ersten Lage mit den leeren Saiten).
  String detail({int capo = 0}) {
    final from = start == capo + 1 ? capo : start;
    return tr('Bund $from bis $last', 'Frets $from to $last');
  }

  @override
  bool operator ==(Object other) => other is HandPosition && other.start == start;

  @override
  int get hashCode => start.hashCode;
}
