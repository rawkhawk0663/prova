import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'groove.dart';
import 'instruments.dart';

/// Die drei fertigen Spuren eines Stücks als WAV. Sie sind etwas länger als
/// das Stück selbst: Der letzte Ton klingt in das nächste hinein.
class BandAudio {
  const BandAudio(this.tracks);
  final Map<Instrument, Uint8List> tracks;
}

/// Mischt die Noten eines Stücks zu Spuren. Merkt sich die einzelnen Klänge,
/// damit das zweite Stück viel schneller fertig ist.
class BandMixer {
  final _hits = <String, Hit>{};

  /// So lange darf der letzte Ton über das Ende hinaus klingen.
  static const tailSeconds = 1.5;

  BandAudio render(BandPart part) {
    final g = Groove(part);
    return BandAudio({
      Instrument.drums: _track(part, g.drums(), Instrument.drums),
      Instrument.bass: _track(part, g.bass(), Instrument.bass),
      Instrument.piano: _track(part, g.piano(), Instrument.piano),
    });
  }

  /// Ein Takt zum Einzählen.
  Uint8List countIn(int tempo, int beatsPerBar) {
    final spb = 60 / tempo;
    final n = (Instruments.rate * (beatsPerBar * spb + 0.3)).round();
    final l = Float32List(n), r = Float32List(n);
    for (final note in Groove.countIn(beatsPerBar)) {
      _add(l, r, _drum(note.drum!), note.beat * spb, note.velocity * Instruments.drumGain, null);
    }
    return stereoWav(l, r);
  }

  Uint8List _track(BandPart part, List<BandNote> notes, Instrument instrument) {
    final spb = part.secondsPerBeat;
    final n = (Instruments.rate * (part.seconds + tailSeconds)).round();
    final l = Float32List(n), r = Float32List(n);
    final random = Random(part.seed * 31 + instrument.index);
    final (drums, bass, piano) = part.style.mix;
    for (final note in notes) {
      // Kein Mensch spielt auf die Tausendstelsekunde genau.
      final human = note.beat == 0 ? 0.0 : (random.nextDouble() - 0.5) * 0.008;
      final at = max(0.0, note.beat * spb + human);
      final v = note.velocity;
      switch (instrument) {
        case Instrument.drums:
          _add(l, r, _drum(note.drum!), at, pow(v, 1.6) * drums * Instruments.drumGain, null);
        case Instrument.bass:
          final h = _tone(part.style.upright ? 'ub' : 'eb', note.midi!, v);
          _add(l, r, h, at, v * bass * Instruments.bassGain, note.length * spb, release: 0.035);
        case Instrument.piano:
          final h = _tone(part.style.electricPiano ? 'ep' : 'pf', note.midi!, v);
          _add(l, r, h, at, v * piano * Instruments.pianoGain, note.length * spb, release: 0.09);
      }
    }
    return instrument == Instrument.bass ? monoWav(l) : stereoWav(l, r);
  }

  Hit _drum(Drum d) => _hits.putIfAbsent('d-${d.name}', () => Instruments.drum(d));

  /// Vier Anschlagsstärken genügen, dazwischen regelt die Lautstärke.
  Hit _tone(String kind, int midi, double velocity) {
    final step = (velocity * 4).ceil().clamp(1, 4);
    return _hits.putIfAbsent('$kind-$midi-$step', () {
      final v = (step - 0.5) / 4;
      return switch (kind) {
        'ub' => Instruments.uprightBass(midi, v),
        'eb' => Instruments.electricBass(midi, v),
        'ep' => Instruments.electricPiano(midi, v),
        _ => Instruments.piano(midi, v),
      };
    });
  }

  /// Einen Klang ab [at] Sekunden dazumischen, nach [length] gedämpft.
  static void _add(Float32List l, Float32List r, Hit h, double at, double gain, double? length, {double release = 0}) {
    final start = (at * Instruments.rate).round();
    final hold = length == null ? h.length : (length * Instruments.rate).round();
    final fade = release <= 0 ? 0.0 : exp(-1 / (release * Instruments.rate));
    final end = min(h.length, l.length - start);
    var g = gain;
    for (var i = 0; i < end; i++) {
      if (i >= hold) {
        g *= fade;
        if (g < 1e-5) break;
      }
      l[start + i] += h.left[i] * g;
      r[start + i] += h.right[i] * g;
    }
    // Am Ende der Spur nie hart abschneiden: Das regelt [_soften].
  }

  /// Spitzen weich begrenzen und das Ende ausblenden.
  static void _soften(Float32List s) {
    final fade = (Instruments.rate * 0.25).round();
    for (var i = 0; i < s.length; i++) {
      var v = s[i];
      final a = v.abs();
      if (a > 0.7) v = v.sign * (0.7 + 0.28 * (1 - exp(-(a - 0.7) / 0.28)));
      final left = s.length - i;
      if (left < fade) v *= left / fade;
      s[i] = v;
    }
  }

  static Uint8List stereoWav(Float32List l, Float32List r) {
    _soften(l);
    _soften(r);
    return _wav([l, r]);
  }

  static Uint8List monoWav(Float32List s) {
    _soften(s);
    return _wav([s]);
  }

  static Uint8List _wav(List<Float32List> channels) {
    final c = channels.length, n = channels.first.length;
    final bytes = Uint8List(44 + n * c * 2);
    final h = ByteData.sublistView(bytes, 0, 44);
    void text(int o, String s) => bytes.setAll(o, s.codeUnits);
    text(0, 'RIFF');
    h.setUint32(4, bytes.length - 8, Endian.little);
    text(8, 'WAVEfmt ');
    h.setUint32(16, 16, Endian.little);
    h.setUint16(20, 1, Endian.little);
    h.setUint16(22, c, Endian.little);
    h.setUint32(24, Instruments.rate, Endian.little);
    h.setUint32(28, Instruments.rate * c * 2, Endian.little);
    h.setUint16(32, c * 2, Endian.little);
    h.setUint16(34, 16, Endian.little);
    text(36, 'data');
    h.setUint32(40, n * c * 2, Endian.little);
    final data = Int16List.sublistView(bytes, 44);
    for (var k = 0; k < c; k++) {
      final s = channels[k];
      for (var i = 0, o = k; i < n; i++, o += c) {
        data[o] = (s[i] * 32767).round();
      }
    }
    return bytes;
  }
}

/// Rechnet die Spuren (im Helfer neben der App oder im Test).
abstract class BandRenderer {
  Future<BandAudio> render(BandPart part);
  Future<Uint8List> countIn(int tempo, int beatsPerBar);
}

/// Lässt den [BandMixer] neben der App rechnen, damit nichts ruckelt. Der
/// Helfer bleibt am Leben und behält seine Klänge.
class BandWorker implements BandRenderer {
  SendPort? _to;
  Isolate? _isolate;
  Future<void>? _starting;
  final _waiting = <int, Completer<Object>>{};
  var _id = 0;

  @override
  Future<BandAudio> render(BandPart part) async => await _ask(part) as BandAudio;

  @override
  Future<Uint8List> countIn(int tempo, int beatsPerBar) async => await _ask((tempo, beatsPerBar)) as Uint8List;

  Future<Object> _ask(Object what) async {
    await (_starting ??= _start());
    final id = _id++;
    final c = Completer<Object>();
    _waiting[id] = c;
    _to!.send((id, what));
    return c.future;
  }

  Future<void> _start() async {
    final from = ReceivePort();
    final ready = Completer<void>();
    from.listen((message) {
      switch (message) {
        case final SendPort p:
          _to = p;
          ready.complete();
        case (final int id, final TransferableTypedData wav):
          _waiting.remove(id)?.complete(wav.materialize().asUint8List());
        case (final int id, final Map<Instrument, TransferableTypedData> tracks):
          _waiting
              .remove(id)
              ?.complete(BandAudio({for (final e in tracks.entries) e.key: e.value.materialize().asUint8List()}));
        case (final int id, final String error, final StackTrace st):
          _waiting.remove(id)?.completeError(error, st);
      }
    });
    _isolate = await Isolate.spawn(_run, from.sendPort, debugName: 'Band');
    await ready.future;
  }

  void dispose() => _isolate?.kill();

  static void _run(SendPort back) {
    final port = ReceivePort();
    final mixer = BandMixer();
    port.listen((message) {
      final (int id, Object what) = message as (int, Object);
      try {
        switch (what) {
          case final BandPart part:
            back.send((
              id,
              {
                for (final e in mixer.render(part).tracks.entries) e.key: TransferableTypedData.fromList([e.value]),
              },
            ));
          case (final int tempo, final int beats):
            back.send((id, TransferableTypedData.fromList([mixer.countIn(tempo, beats)])));
        }
      } catch (e, st) {
        back.send((id, '$e', st));
      }
    });
    back.send(port.sendPort);
  }
}
