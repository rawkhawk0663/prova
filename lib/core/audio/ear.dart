import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_recorder/flutter_recorder.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/error_log.dart';
import '../../app/screen_awake.dart';
import 'pitch_detector.dart';
import 'sounds.dart';

/// Warum Prova nichts hört.
enum MicProblem {
  /// Android: nicht erlaubt, Prova darf nochmals fragen.
  denied,

  /// Android: nicht erlaubt, geht nur noch in den Einstellungen des Handys.
  blocked,

  /// Kein Mikrofon da, oder Windows gibt es nicht frei.
  failed,
}

/// Das Mikrofon. Eigene Schnittstelle, damit sich alles ohne eines testen lässt.
abstract class MicInput {
  static const rate = 44100;

  /// Einschalten und laufend Werte liefern. Null = läuft.
  Future<MicProblem?> open(void Function(Float32List samples) onSamples);

  Future<void> close();
}

class DeviceMic implements MicInput {
  StreamSubscription<AudioDataContainer>? _sub;

  @override
  Future<MicProblem?> open(void Function(Float32List samples) onSamples) async {
    try {
      if (Platform.isAndroid) {
        final status = await Permission.microphone.request();
        if (status.isPermanentlyDenied || status.isRestricted) return MicProblem.blocked;
        if (!status.isGranted) return MicProblem.denied;
      }
      final r = Recorder.instance;
      await r.init(
        format: PCMFormat.s16le,
        sampleRate: MicInput.rate,
        channels: RecorderChannels.mono,
        // Ohne die Filter fürs Telefonieren: Die halten eine Gitarre für Lärm.
        androidInputPreset: AndroidInputPreset.voiceRecognition,
      );
      r.start();
      _sub = r.uint8ListStream.listen((data) {
        final s = data.toS16List(from: PCMFormat.s16le);
        final out = Float32List(s.length);
        for (var i = 0; i < s.length; i++) {
          out[i] = s[i] / 32768;
        }
        onSamples(out);
      });
      r.startStreamingData();
      return null;
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Mikrofon starten');
      await close();
      return MicProblem.failed;
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    _sub = null;
    try {
      final r = Recorder.instance;
      if (!r.isInitialized) return;
      r.stopStreamingData();
      r.deinit();
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Mikrofon ausschalten');
    }
  }
}

/// Provas Ohr: hört über das Mikrofon zu und meldet laufend die Tonhöhe.
///
/// Der Ton bleibt nur für einen Augenblick im Arbeitsspeicher (das jeweils
/// letzte Fünfzehntel einer Sekunde). Er wird nie aufgenommen, gespeichert
/// oder verschickt.
class Ear extends ChangeNotifier {
  Ear({MicInput? input}) : _input = input ?? DeviceMic();

  /// Das eine Ohr der App. Tests setzen hier eines ohne Mikrofon ein.
  static Ear instance = Ear();

  final MicInput _input;
  final _detector = PitchDetector(sampleRate: MicInput.rate);
  final _readings = StreamController<PitchReading>.broadcast(sync: true);

  /// Etwa 43 Werte pro Sekunde, solange das Mikrofon an ist.
  Stream<PitchReading> get readings => _readings.stream;

  /// Lautstärke für die Anzeige.
  final level = ValueNotifier<double>(0);

  static const _hop = 1024;

  Object? _owner;
  bool _on = false;
  MicProblem? _problem;

  /// Ein- und Ausschalten schön der Reihe nach.
  Future<void>? _queue;

  late final Float32List _ring = Float32List(_detector.windowSize);
  int _filled = 0;
  int _fresh = 0;

  bool get isOn => _on;

  /// Wird gerade eingeschaltet (vielleicht fragt Android noch um Erlaubnis).
  bool get isStarting => _owner != null && !_on && _problem == null;

  MicProblem? get problem => _problem;

  /// Hört das Ohr gerade für [owner] zu (oder ist dabei anzufangen)?
  bool listensFor(Object owner) => identical(_owner, owner) && _problem == null;

  /// Einschalten für eine Ansicht. Ein anderer Besitzer gibt es dabei ab.
  Future<bool> start(Object owner) async {
    _owner = owner;
    _problem = null;
    notifyListeners();
    await _run(() async {
      if (!identical(_owner, owner) || _on) return;
      _filled = _fresh = 0;
      final problem = await _input.open(_onSamples);
      if (problem == null) {
        _on = true;
      } else if (identical(_owner, owner)) {
        _problem = problem;
      }
    });
    // In der Zwischenzeit schon wieder ausgeschaltet.
    if (_owner == null) await _shut();
    if (_on) unawaited(ScreenAwake.set(this, true));
    notifyListeners();
    return _on && identical(_owner, owner);
  }

  /// Ausschalten. Nur wer eingeschaltet hat, darf das.
  Future<void> stop(Object owner) async {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _problem = null;
    await _shut();
  }

  Future<void> _shut() async {
    await _run(() async {
      if (!_on || _owner != null) return;
      _on = false;
      await _input.close();
      // Nichts bleibt liegen.
      _ring.fillRange(0, _ring.length, 0);
      level.value = 0;
      unawaited(ScreenAwake.set(this, false));
    });
    notifyListeners();
  }

  Future<void> _run(Future<void> Function() job) async {
    final before = _queue;
    final done = Completer<void>();
    _queue = done.future;
    try {
      if (before != null) await before;
      await job();
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Mikrofon');
    } finally {
      if (identical(_queue, done.future)) _queue = null;
      done.complete();
    }
  }

  void _onSamples(Float32List s) {
    if (!_on || _owner == null) return;
    final ring = _ring;
    var i = 0;
    while (i < s.length) {
      // Höchstens bis zur nächsten Auswertung auf einmal.
      final n = (s.length - i).clamp(0, _hop - _fresh);
      ring.setRange(0, ring.length - n, ring, n);
      ring.setRange(ring.length - n, ring.length, s, i);
      i += n;
      _fresh += n;
      if (_filled < ring.length) _filled += n;
      if (_fresh < _hop) continue;
      _fresh = 0;
      if (_filled < ring.length) continue;
      // Was Prova selbst spielt, kommt auch beim Mikrofon an. Das zählt nicht.
      final r = Sounds.instance.isRinging ? PitchReading.silent : _detector.detect(ring);
      // Rasch hinauf, langsam hinunter: ruhiger anzusehen.
      level.value = r.level > level.value ? r.level : level.value * 0.88 + r.level * 0.12;
      _readings.add(r);
    }
  }

  /// Einstellungen des Handys öffnen, um das Mikrofon zu erlauben.
  static Future<void> openSettings() async {
    try {
      await openAppSettings();
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Einstellungen des Handys öffnen');
    }
  }
}
