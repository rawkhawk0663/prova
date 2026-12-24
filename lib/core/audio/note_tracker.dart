import 'pitch_detector.dart';

/// Macht aus den laufenden Werten der Tonerkennung einzelne gespielte Töne.
///
/// Ein Ton zählt erst, wenn er ein paar Mal hintereinander klar erkannt
/// wurde. So stören weder Knackser noch das Rutschen der Finger.
class NoteTracker {
  NoteTracker({required this.lowest, required this.highest, this.stable = 3, this.minClarity = 0.85});

  /// Umfang der Gitarre (MIDI). Alles andere wird überhört.
  int lowest;
  int highest;

  /// So viele gleiche Werte braucht es (je etwa 23 ms).
  final int stable;
  final double minClarity;

  /// Der Ton, der gerade klingt.
  int? current;

  int? _candidate;
  int _count = 0;
  int _misses = 0;

  /// Leisester Wert seit dem Anschlag, um einen neuen Anschlag zu hören.
  double _low = 0;
  int _since = 0;

  void reset() {
    current = null;
    _candidate = null;
    _count = _misses = 0;
  }

  /// Einen Wert verarbeiten. Gibt den Ton zurück, wenn gerade einer beginnt.
  int? add(PitchReading r) {
    _since++;
    final ok =
        r.hasPitch && r.clarity >= minClarity && r.midi >= lowest - 1 && r.midi <= highest + 1 && r.cents.abs() <= 42;
    if (!ok) {
      _candidate = null;
      _count = 0;
      // Kurze Aussetzer mitten im Ton überbrücken.
      if (++_misses >= 5) current = null;
      return null;
    }
    _misses = 0;
    final midi = r.midi;
    if (midi == current) {
      _candidate = null;
      _count = 0;
      // Derselbe Ton nochmals angeschlagen: Es wird plötzlich lauter.
      if (_since > 8 && r.level > 2.2 * _low) {
        _low = r.level;
        _since = 0;
        return midi;
      }
      if (r.level < _low) _low = r.level;
      return null;
    }
    // Beim Ausklingen bleibt manchmal nur ein Oberton übrig. Ein neuer Ton ist
    // das nur, wenn es dabei lauter wird.
    final now = current;
    if (now != null && const {12, 19, 24}.contains(midi - now) && r.level < 1.4 * _low) return null;
    if (midi == _candidate) {
      _count++;
    } else {
      _candidate = midi;
      _count = 1;
    }
    if (_count < stable) return null;
    current = midi;
    _candidate = null;
    _count = 0;
    _low = r.level;
    _since = 0;
    return midi;
  }
}
