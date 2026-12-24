import '../music/patterns.dart';
import '../music/scales.dart';

/// Was beim Üben schon sitzt. Für jeden Ton einer Tonleiter in jeder Lage
/// gibt es ein Fach von 0 (unsicher) bis 5 (sitzt fest). Richtig: ein Fach
/// hinauf. Falsch: zurück. Aus den unteren Fächern wird öfter gefragt.
///
/// Gespeichert in `fortschritt.json`, nur auf diesem Gerät. Die Schlüssel
/// nie umbenennen.
class PracticeProgress {
  PracticeProgress([Map<String, int>? boxes]) : _boxes = boxes ?? {};

  final Map<String, int> _boxes;

  static const top = 5;

  /// Ab diesem Fach gilt etwas als sicher.
  static const secure = 3;

  bool get isEmpty => _boxes.isEmpty;

  /// Fach, null = noch nie geübt.
  int? boxOf(String key) => _boxes[key];

  bool isSecure(String key) => (_boxes[key] ?? 0) >= secure;

  void record(String key, {required bool correct}) {
    final now = _boxes[key];
    // Wer etwas gleich beim ersten Mal kann, startet nicht ganz unten.
    _boxes[key] = correct ? (now == null ? 2 : (now + 1).clamp(0, top)) : ((now ?? 0) ~/ 2).clamp(0, 1);
  }

  /// Wie oft etwas drankommt: Unsicheres etwa achtmal so oft wie Sicheres.
  double weight(String key) => const [8.0, 6.0, 4.0, 2.5, 1.5, 1.0][_boxes[key] ?? 1];

  // ---------- Schlüssel ----------

  /// Ein Ton der Tonleiter ([step] = Stelle) in einer Lage. [exercise]:
  /// `gaps`, `find` oder `play`. Ohne Lage = ganzes Griffbrett (nur `play`).
  static String stepKey(String exercise, ScaleType type, BoardPattern? pattern, int step) =>
      '$exercise|${type.id}|${pattern == null ? 'all:0' : '${pattern.kind.name}:${pattern.id}'}|${type.formula[step]}';

  /// Eine Tonleiter erkennen, gehört oder gesehen.
  static String nameKey(ScaleType type, {required bool hear}) => 'name|${type.id}|${hear ? 'hear' : 'see'}';

  // ---------- Übersicht ----------

  /// (sicher, alle, schon geübt?) für eine Übung in einer Lage.
  (int, int, bool) stepsIn(String exercise, ScaleType type, BoardPattern? pattern) {
    var good = 0;
    var seen = false;
    for (var i = 0; i < type.length; i++) {
      final key = stepKey(exercise, type, pattern, i);
      if (isSecure(key)) good++;
      if (boxOf(key) != null) seen = true;
    }
    return (good, type.length, seen);
  }

  /// Wie sicher eine Lage ist, 0 bis 1, beide Übungen zum Antippen zusammen.
  /// Das Spielen zählt nicht mit: Auch ohne Mikrofon sollen 100 % möglich sein.
  double strengthOf(ScaleType type, BoardPattern pattern) {
    var sum = 0;
    for (final e in const ['gaps', 'find']) {
      for (var i = 0; i < type.length; i++) {
        sum += (boxOf(stepKey(e, type, pattern, i)) ?? 0).clamp(0, secure);
      }
    }
    return sum / (2 * type.length * secure);
  }

  Map<String, dynamic> toJson() => {'format': 'prova-fortschritt', 'version': 1, 'boxes': _boxes};

  factory PracticeProgress.fromJson(Map<String, dynamic> j) {
    final raw = j['boxes'];
    return PracticeProgress({
      if (raw is Map)
        for (final e in raw.entries)
          if (e.key is String && e.value is num) e.key as String: (e.value as num).toInt().clamp(0, top),
    });
  }
}
