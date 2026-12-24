import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';

import '../../app/error_log.dart';

/// Klänge von Prova. Alles wird beim ersten Gebrauch im Speicher erzeugt
/// (keine Tondateien nötig): gezupfte Gitarrentöne.
class Sounds {
  Sounds._();
  static final instance = Sounds._();

  bool enabled = true;
  bool _initFailed = false;
  final _cache = <String, AudioSource>{};

  static const _rate = 44100;

  DateTime _ringsUntil = DateTime(0);

  /// Klingt gerade noch etwas, das Prova selbst gespielt hat? Dann hört das
  /// Mikrofon nicht hin.
  bool get isRinging => DateTime.now().isBefore(_ringsUntil);

  /// Ton bereit (für eigene Klänge, z. B. später die Band).
  Future<bool> ready() => _ready();

  Future<bool> _ready() async {
    if (_initFailed) return false;
    try {
      final s = SoLoud.instance;
      if (!s.isInitialized) await s.init(bufferSize: 1024);
      return true;
    } catch (e, st) {
      _initFailed = true;
      ErrorLog.record(e, st, where: 'Ton starten');
      return false;
    }
  }

  Future<void> _play(String key, Float32List Function() build, {double volume = 1, int ms = 1500}) async {
    if (!enabled || !await _ready()) return;
    try {
      var src = _cache[key];
      if (src == null) {
        src = await SoLoud.instance.loadMem('$key.wav', wavFromSamples(build()));
        _cache[key] = src;
      }
      SoLoud.instance.play(src, volume: volume);
      final end = DateTime.now().add(Duration(milliseconds: ms));
      if (end.isAfter(_ringsUntil)) _ringsUntil = end;
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Ton abspielen');
    }
  }

  /// Gezupfter Gitarrenton (klingende MIDI-Nummer).
  Future<void> pluck(int midi) => _play('pluck-$midi', () => pluckSamples(midi), volume: 0.9);

  /// Akkord anschlagen: die Saiten kurz nacheinander von tief nach hoch.
  Future<void> strum(List<int> midis) =>
      _play('strum-${midis.join('-')}', () => strumSamples(midis), volume: 0.9, ms: 2100);

  // ---------- Klangerzeugung ----------

  /// Gezupfte Saite nach Karplus-Strong: ein kurzes Rauschen läuft durch
  /// eine Verzögerung und wird dabei immer weicher, wie eine echte Saite.
  static Float32List pluckSamples(int midi, {double seconds = 1.6}) {
    final freq = 440.0 * pow(2, (midi - 69) / 12.0);
    final n = (_rate * seconds).round();
    final period = _rate / freq;
    final len = period.floor();
    final frac = period - len;
    final rnd = Random(midi);
    final buf = Float32List(len + 2);
    for (var i = 0; i < buf.length; i++) {
      buf[i] = rnd.nextDouble() * 2 - 1;
    }
    // Weicher Anschlag: Rauschen leicht glätten.
    for (var i = 1; i < buf.length; i++) {
      buf[i] = 0.6 * buf[i] + 0.4 * buf[i - 1];
    }
    final out = Float32List(n);
    var idx = 0;
    final decay = 0.996 - (midi - 40) * 0.00004;
    for (var i = 0; i < n; i++) {
      final a = buf[idx % buf.length];
      final b = buf[(idx + 1) % buf.length];
      final sample = a * (1 - frac) + b * frac;
      out[i] = sample;
      buf[idx % buf.length] = decay * 0.5 * (a + b);
      idx++;
    }
    // Sanft ein- und ausblenden.
    for (var i = 0; i < 64 && i < n; i++) {
      out[i] *= i / 64;
    }
    final fade = (_rate * 0.25).round();
    for (var i = 0; i < fade && i < n; i++) {
      out[n - 1 - i] *= i / fade;
    }
    return _normalize(out, 0.8);
  }

  /// Mehrere gezupfte Saiten, je 35 ms versetzt (wie ein Anschlag mit dem Daumen).
  static Float32List strumSamples(List<int> midis, {double seconds = 2.2}) {
    final out = Float32List((_rate * seconds).round());
    for (var i = 0; i < midis.length; i++) {
      final s = pluckSamples(midis[i], seconds: seconds - 0.2);
      final start = (i * 0.035 * _rate).round();
      for (var k = 0; k < s.length && start + k < out.length; k++) {
        out[start + k] += s[k];
      }
    }
    return _normalize(out, 0.85);
  }

  static Float32List _normalize(Float32List s, double peak) {
    var m = 0.0;
    for (final v in s) {
      m = max(m, v.abs());
    }
    if (m == 0) return s;
    final k = peak / m;
    for (var i = 0; i < s.length; i++) {
      s[i] *= k;
    }
    return s;
  }

  /// WAV-Datei (16 Bit, mono) aus Werten zwischen -1 und 1.
  static Uint8List wavFromSamples(Float32List samples, {int rate = _rate}) {
    final dataLen = samples.length * 2;
    final b = ByteData(44 + dataLen);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    b.setUint32(4, 36 + dataLen, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, rate, Endian.little);
    b.setUint32(28, rate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    str(36, 'data');
    b.setUint32(40, dataLen, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      b.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    }
    return b.buffer.asUint8List();
  }
}
