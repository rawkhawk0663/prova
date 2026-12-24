import 'dart:math';

import '../music/guitar.dart';
import 'pitch_detector.dart';

/// Das Stimmgerät: Welche Saite klingt, und wie weit ist sie daneben?
class Tuner {
  Tuner(this.strings);

  /// Index 0 = Saite 1 (die höchste).
  List<OpenString> strings;

  /// Von Hand gewählte Saite (Index), null = Prova erkennt sie selbst.
  int? chosen;

  /// Saite, die gerade klingt oder zuletzt klang.
  int? string;

  /// Abweichung in Cent, geglättet. Unter 0 = zu tief.
  double cents = 0;

  /// Klingt gerade etwas?
  bool sounding = false;

  /// Saiten, die schon stimmen.
  final tuned = <int>{};

  /// So genau muss es sein. Feiner hört man kaum.
  static const good = 4.0;

  bool get inTune => string != null && cents.abs() <= good;

  final _recent = <double>[];
  int _steady = 0;
  int _off = 0;
  int _quiet = 0;
  int? _next;
  int _nextCount = 0;

  void setStrings(List<OpenString> s) {
    strings = s;
    chosen = null;
    tuned.clear();
    clear();
  }

  void clear() {
    string = null;
    sounding = false;
    cents = 0;
    _recent.clear();
    _steady = _off = _quiet = _nextCount = 0;
    _next = null;
  }

  /// Saite von Hand wählen, nochmals dieselbe = wieder selbst erkennen.
  void choose(int i) {
    chosen = chosen == i ? null : i;
    final c = chosen;
    clear();
    string = c;
  }

  void add(PitchReading r) {
    if (!r.hasPitch || r.clarity < 0.88) {
      if (++_quiet > 6) {
        sounding = false;
        _steady = 0;
        _recent.clear();
      }
      return;
    }
    _quiet = 0;
    final exact = r.midiExact;
    final target = chosen ?? _nearest(exact);
    // Nicht bei jedem Knackser die Saite wechseln.
    if (target != string) {
      if (target != _next) {
        _next = target;
        _nextCount = 0;
      }
      if (++_nextCount < 3) return;
      string = target;
      _recent.clear();
      _steady = _off = 0;
    }
    _next = null;
    sounding = true;
    _recent.add((exact - strings[target].midi) * 100);
    if (_recent.length > 7) _recent.removeAt(0);
    // Der mittlere Wert: Einzelne Ausreisser zählen nicht.
    final sorted = [..._recent]..sort();
    cents = sorted[sorted.length ~/ 2];
    if (cents.abs() <= good) {
      _off = 0;
      if (++_steady >= 14) tuned.add(target);
    } else {
      _steady = 0;
      if (cents.abs() > 2 * good && ++_off >= 14) tuned.remove(target);
    }
  }

  int _nearest(double midi) {
    var best = 0;
    for (var i = 1; i < strings.length; i++) {
      if ((strings[i].midi - midi).abs() < (strings[best].midi - midi).abs()) best = i;
    }
    return best;
  }

  /// Umfang, in dem gestimmt wird (für die Anzeige).
  double get shown => max(-50, min(50, cents)).toDouble();
}
