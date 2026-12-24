import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prova/core/band/band_output.dart';
import 'package:prova/core/band/groove.dart';
import 'package:prova/core/band/renderer.dart';

/// Eine Stimme, so wie sie geplant wurde.
class FakeVoice {
  FakeVoice(this.name, this.at, this.volume);
  final String name;
  final Duration at;
  double volume;
  Duration? stopAt;
}

/// Tonausgabe ohne Ton: merkt sich, was wann beginnt. Die Uhr stellt der Test.
class FakeOutput implements BandOutput {
  Duration t = Duration.zero;
  bool works = true;
  final voices = <FakeVoice>[];
  final loaded = <Object>{};

  @override
  Future<bool> ready() async => works;
  @override
  Duration get now => t;
  @override
  Future<Object> load(String name, Uint8List wav) async {
    loaded.add(name);
    return name;
  }

  @override
  Object start(Object source, Duration at, double volume) {
    final v = FakeVoice(source as String, at, volume);
    voices.add(v);
    return v;
  }

  @override
  void setVolume(Object voice, double volume) => (voice as FakeVoice).volume = volume;
  @override
  void stop(Object voice, Duration at) => (voice as FakeVoice).stopAt = at;
  @override
  Future<void> unload(Object source) async => loaded.remove(source);

  /// Anfänge der Bassspur: einer pro Stück.
  List<FakeVoice> get bass => [
    for (final v in voices)
      if (v.name.startsWith('band-bass')) v,
  ];
}

/// Rechnet keinen Ton, merkt sich nur die Aufträge. [delay] stellt ein
/// langsames Gerät nach.
class FakeRenderer implements BandRenderer {
  Duration delay = Duration.zero;
  final parts = <BandPart>[];

  @override
  Future<BandAudio> render(BandPart part) async {
    parts.add(part);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return BandAudio({for (final i in Instrument.values) i: Uint8List(0)});
  }

  @override
  Future<Uint8List> countIn(int tempo, int beatsPerBar) async => Uint8List(0);
}

/// Zeit vergehen lassen: Uhr der Tonausgabe und App zusammen.
Future<void> advance(WidgetTester tester, FakeOutput out, Duration time) async {
  const step = Duration(milliseconds: 20);
  for (var d = Duration.zero; d < time; d += step) {
    out.t += step;
    await tester.pump(step);
  }
}
