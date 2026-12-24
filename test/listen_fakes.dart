import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prova/core/audio/ear.dart';

import 'guitar_sound.dart';

/// Ein Mikrofon ohne Mikrofon: Der Test spielt die Töne vor.
class FakeMic implements MicInput {
  MicProblem? problem;
  void Function(Float32List)? _to;
  int opened = 0;
  bool get isOpen => _to != null;

  @override
  Future<MicProblem?> open(void Function(Float32List samples) onSamples) async {
    if (problem != null) return problem;
    opened++;
    _to = onSamples;
    return null;
  }

  @override
  Future<void> close() async => _to = null;

  /// In Stücken liefern, wie es ein echtes Mikrofon tut.
  void feed(Float32List x) {
    for (var i = 0; i < x.length; i += 700) {
      _to?.call(Float32List.sublistView(x, i, i + 700 < x.length ? i + 700 : x.length));
    }
  }

  /// Einen Ton spielen und die Oberfläche nachziehen. Danach klingt er noch.
  Future<void> play(WidgetTester tester, double midi, {double seconds = 0.35, bool mute = false}) async {
    feed(guitarString(midi, seconds: seconds, noise: 0.0005));
    if (mute) feed(silence(0.25));
    await tester.pump(const Duration(milliseconds: 20));
  }
}
