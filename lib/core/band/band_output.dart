import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';

import '../audio/sounds.dart';

/// Was die Band von der Tonausgabe braucht. Eigene Schnittstelle, damit sich
/// der Ablauf ohne Lautsprecher testen lässt.
abstract class BandOutput {
  Future<bool> ready();

  /// Uhr der Tonausgabe. Alles wird auf ihr im Voraus geplant.
  Duration get now;

  Future<Object> load(String name, Uint8List wav);

  /// Startet genau bei [at] und gibt eine Stimme zurück.
  Object start(Object source, Duration at, double volume);

  void setVolume(Object voice, double volume);

  /// Blendet bei [at] ganz kurz aus und hört dann auf.
  void stop(Object voice, Duration at);

  Future<void> unload(Object source);
}

class _Voice {
  const _Voice(this.handle);
  final SoundHandle handle;
}

class SoLoudOutput implements BandOutput {
  SoLoud get _s => SoLoud.instance;

  @override
  Future<bool> ready() async {
    if (!await Sounds.instance.ready()) return false;
    // Drei Spuren, die sich beim Wechsel überlappen, und dazu die Töne, die
    // jemand auf dem Griffbrett antippt.
    if (_s.getMaxActiveVoiceCount() < 48) _s.setMaxActiveVoiceCount(48);
    return true;
  }

  @override
  Duration get now => _s.getEngineTime();

  @override
  Future<Object> load(String name, Uint8List wav) => _s.loadMem(name, wav);

  @override
  Object start(Object source, Duration at, double volume) =>
      _Voice(_s.playScheduled(source as AudioSource, at, volume: volume));

  @override
  void setVolume(Object voice, double volume) {
    final h = (voice as _Voice).handle;
    if (_s.getIsValidVoiceHandle(h)) _s.setVolume(h, volume);
  }

  @override
  void stop(Object voice, Duration at) {
    final h = (voice as _Voice).handle;
    if (!_s.getIsValidVoiceHandle(h)) return;
    _s.fadeScheduled(h, at, 0, const Duration(milliseconds: 25), thenStop: true);
  }

  @override
  Future<void> unload(Object source) => _s.disposeSource(source as AudioSource);
}
