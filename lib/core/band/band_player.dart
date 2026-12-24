import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../app/error_log.dart';
import '../music/note.dart';
import '../music/scales.dart';
import '../practice/round.dart';
import '../settings.dart';
import 'band_output.dart';
import 'groove.dart';
import 'progressions.dart';
import 'renderer.dart';

/// Was die Band spielen soll.
@immutable
class BandSpec {
  const BandSpec({
    required this.root,
    required this.type,
    required this.progression,
    required this.style,
    required this.tempo,
    required this.beatsPerBar,
    required this.roundsPerKey,
  });

  factory BandSpec.of(ProvaSettings s) => BandSpec(
    root: s.root,
    type: s.scaleType,
    progression: s.bandProgression,
    style: s.bandStyle,
    tempo: s.bandTempo,
    beatsPerBar: s.bandThree ? 3 : 4,
    roundsPerKey: s.bandRoundsPerKey,
  );

  final Note root;
  final ScaleType type;
  final Progression progression;
  final BandStyle style;
  final int tempo;
  final int beatsPerBar;

  /// Nach so vielen Durchgängen eine Quarte weiter, 0 = Tonart bleibt.
  final int roundsPerKey;

  BandSpec inKey(Note n) => BandSpec(
    root: n,
    type: type,
    progression: progression,
    style: style,
    tempo: tempo,
    beatsPerBar: beatsPerBar,
    roundsPerKey: roundsPerKey,
  );

  Duration get bar => Duration(microseconds: (60e6 / tempo * beatsPerBar).round());

  @override
  bool operator ==(Object other) =>
      other is BandSpec &&
      other.root == root &&
      other.type.id == type.id &&
      other.progression.id == progression.id &&
      other.style == style &&
      other.tempo == tempo &&
      other.beatsPerBar == beatsPerBar &&
      other.roundsPerKey == roundsPerKey;

  @override
  int get hashCode => Object.hash(root, type.id, progression.id, style, tempo, beatsPerBar, roundsPerKey);
}

/// Wo die Band gerade ist, so wie es zu hören ist.
@immutable
class BandMoment {
  const BandMoment({
    required this.scale,
    required this.chord,
    required this.bar,
    required this.beat,
    required this.beatsPerBar,
    this.counting = false,
    this.nextRoot,
  });

  final Scale scale;
  final BandChord chord;

  /// Takt in der Folge und Schlag im Takt, beide ab 0.
  final int bar;
  final int beat;
  final int beatsPerBar;

  /// Es wird noch eingezählt.
  final bool counting;

  /// Im letzten Takt vor einem Wechsel: der nächste Grundton.
  final Note? nextRoot;
}

/// Ein geplantes Stück Musik auf der Uhr der Tonausgabe.
class _Segment {
  _Segment(this.spec, this.firstBar, this.bars, this.round, {this.counting = false});
  final BandSpec spec;
  final int firstBar;
  final int bars;

  /// Der wievielte Durchgang in dieser Tonart.
  final int round;
  final bool counting;
  late Duration start;

  /// Hier geht die Band von selbst in eine neue Tonart: beim Erklingen melden.
  bool newKey = false;
  final sources = <Object>[];
  final voices = <Instrument, Object>{};

  /// Wird bei einem Wechsel vorher abgelöst.
  Duration? cutAt;

  Duration barAt(int k) => start + spec.bar * k;
  Duration get end => cutAt ?? barAt(bars);
}

/// Spielt die Begleitband. Rechnet immer ein Stück im Voraus und plant es auf
/// die Uhr der Tonausgabe: So bleibt der Takt genau, auch wenn die App gerade
/// beschäftigt ist. Änderungen kommen auf dem nächsten Taktanfang.
class BandPlayer extends ChangeNotifier {
  BandPlayer({BandOutput? output, BandRenderer? renderer})
    : _out = output ?? SoLoudOutput(),
      _renderer = renderer ?? BandWorker();

  /// Die eine Band der App. Tests setzen hier eine ohne Lautsprecher ein.
  static BandPlayer instance = BandPlayer();

  final BandOutput _out;
  final BandRenderer _renderer;

  /// Bis der Ton beim Ohr ist, vergeht nach der Uhr noch ein Moment.
  static const _latency = Duration(milliseconds: 60);

  /// Meldet, wenn die Band in die nächste Tonart geht.
  void Function(Note root)? onKey;

  final _timeline = <_Segment>[];
  Timer? _ticker;
  Timer? _debounce;
  BandSpec? _wanted;

  /// Jemand hat einen anderen Grundton gewählt, der noch nicht erklingt.
  bool _rootChosen = false;
  bool _feeding = false;
  bool _failed = false;
  int _run = 0;
  int _seed = 0;

  Map<Instrument, double> _mix = const {Instrument.drums: 0.8, Instrument.bass: 0.8, Instrument.piano: 0.8};

  /// Läuft die Band (oder macht sie sich bereit)?
  bool get isOn => _wanted != null;

  /// Die ersten Takte werden noch gerechnet.
  bool get isLoading => isOn && _timeline.isEmpty;

  /// Der Ton liess sich nicht starten.
  bool get failed => _failed;

  BandMoment? _moment;
  BandMoment? get moment => _moment;

  // ---------- Bedienung ----------

  Future<void> start(BandSpec spec) async {
    stop();
    final run = ++_run;
    _failed = false;
    _wanted = spec;
    _rootChosen = false;
    notifyListeners();
    try {
      if (!await _out.ready()) throw StateError('Keine Tonausgabe');
      final count = _Segment(spec, 0, 1, 0, counting: true);
      final countWav = await _renderer.countIn(spec.tempo, spec.beatsPerBar);
      final first = _Segment(spec, 0, _chunk(spec, 0), 0);
      final audio = await _render(first, crash: false);
      if (run != _run) return;
      final stick = await _out.load('band-zaehler-${_seed++}', countWav);
      await _load(first, audio);
      if (run != _run) {
        _drop([first]);
        unawaited(_out.unload(stick));
        return;
      }
      count.start = _out.now + const Duration(milliseconds: 120);
      count.sources.add(stick);
      count.voices[Instrument.drums] = _out.start(stick, count.start, _gain(Instrument.drums));
      _timeline.add(count);
      _schedule(first, count.end);
      _ticker = Timer.periodic(const Duration(milliseconds: 30), (_) => _tick());
      _tick();
      notifyListeners();
      // In der Zwischenzeit wurde etwas verstellt.
      if (_wanted != spec) unawaited(_swap());
    } catch (e, st) {
      if (run != _run) return;
      ErrorLog.record(e, st, where: 'Band starten');
      stop();
      _failed = true;
      notifyListeners();
    }
  }

  void stop() {
    _run++;
    _ticker?.cancel();
    _debounce?.cancel();
    if (_timeline.isNotEmpty) {
      final now = _out.now;
      for (final s in _timeline) {
        for (final v in s.voices.values) {
          _out.stop(v, now);
        }
      }
      final old = [..._timeline];
      Timer(const Duration(milliseconds: 200), () => _drop(old));
      _timeline.clear();
    }
    final was = isOn;
    _wanted = null;
    _moment = null;
    if (was) notifyListeners();
  }

  /// Einstellungen übernehmen, während die Band läuft. Der Wechsel kommt auf
  /// dem nächsten Taktanfang.
  void sync(BandSpec spec) {
    final wanted = _wanted;
    if (wanted == null) return;
    if (spec == wanted) return;
    if (spec.root != wanted.root) _rootChosen = true;
    _wanted = spec;
    if (_timeline.isEmpty) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), _swap);
  }

  void setMix(Map<Instrument, double> mix) {
    if (mapEquals(mix, _mix)) return;
    _mix = Map.of(mix);
    for (final s in _timeline) {
      if (s.cutAt != null) continue;
      for (final e in s.voices.entries) {
        _out.setVolume(e.value, _gain(e.key));
      }
    }
  }

  /// Regler → Lautstärke: unten feiner, so wie das Ohr es erwartet.
  double _gain(Instrument i) {
    final v = _mix[i] ?? 0.8;
    return v * v;
  }

  // ---------- Ablauf ----------

  /// So viele Takte am Stück: bis zur nächsten Viertaktgrenze, aber nie nur
  /// ein einzelner (der wäre vorbei, bevor das Nächste fertig ist).
  static int _chunk(BandSpec spec, int from) {
    final left = spec.progression.length - from;
    final n = 4 - from % 4;
    return min(left, n == 1 ? 5 : n);
  }

  /// Was nach [s] kommt.
  _Segment _after(_Segment s) {
    final spec = s.spec;
    var bar = s.firstBar + s.bars;
    var round = s.round;
    var next = spec;
    if (bar >= spec.progression.length) {
      bar = 0;
      round++;
      if (spec.roundsPerKey > 0 && round >= spec.roundsPerKey) {
        round = 0;
        next = spec.inKey(nextKey(spec.root, spec.type));
      }
    }
    return _Segment(next, bar, _chunk(next, bar), round)..newKey = next.root != spec.root;
  }

  /// Eine Quarte höher, leicht lesbar geschrieben.
  static Note nextKey(Note root, ScaleType type) => PracticeRound.spell(root.pitchClass + 5, type);

  Future<BandAudio> _render(_Segment s, {bool? crash}) {
    final spec = s.spec;
    final scale = Scale(spec.root, spec.type);
    final after = _after(s);
    final seven = scale.notes.length >= 7;
    return _renderer.render(
      BandPart(
        style: spec.style,
        tempo: spec.tempo,
        beatsPerBar: spec.beatsPerBar,
        root: spec.root.pitchClass,
        bars: spec.progression.bars.sublist(s.firstBar, s.firstBar + s.bars),
        next: (after.spec.root.pitchClass, after.spec.progression.bars[after.firstBar]),
        firstBar: s.firstBar,
        totalBars: spec.progression.length,
        crash: crash ?? s.firstBar == 0,
        seed: _seed++,
        // Bei Pentatonik und Blues passt die None immer.
        extensions: seven ? {for (final n in scale.notes) n.pitchClass} : {for (var i = 0; i < 12; i++) i},
      ),
    );
  }

  Future<void> _load(_Segment s, BandAudio audio) async {
    for (final i in Instrument.values) {
      s.sources.add(await _out.load('band-${i.name}-${_seed++}', audio.tracks[i]!));
    }
  }

  void _schedule(_Segment s, Duration at) {
    s.start = at;
    for (final i in Instrument.values) {
      s.voices[i] = _out.start(s.sources[i.index], at, _gain(i));
    }
    _timeline.add(s);
  }

  void _tick() {
    if (_timeline.isEmpty) return;
    final now = _out.now;
    _updateMoment(now - _latency);
    // Was lange vorbei ist, wegräumen.
    final old = [
      for (final s in _timeline)
        if (s.end + const Duration(milliseconds: 1700) < now && s != _timeline.last) s,
    ];
    if (old.isNotEmpty) {
      _timeline.removeWhere(old.contains);
      _drop(old);
    }
    if (_timeline.last.start <= now + const Duration(milliseconds: 200)) unawaited(_feed());
  }

  /// Das nächste Stück rechnen und anhängen.
  Future<void> _feed() async {
    if (_feeding) return;
    _feeding = true;
    final run = _run;
    try {
      final last = _timeline.last;
      final next = _after(last);
      final audio = await _render(next);
      if (run != _run) return;
      await _load(next, audio);
      // Gestoppt oder gewechselt: Dieses Stück braucht es nicht mehr.
      if (run != _run || _timeline.isEmpty || _timeline.last != last) {
        _drop([next]);
        return;
      }
      // Zu spät (sehr langsames Gerät): lieber eine kleine Pause als ein
      // verschluckter Anfang.
      final soon = _out.now + const Duration(milliseconds: 40);
      _schedule(next, last.end > soon ? last.end : soon);
    } catch (e, st) {
      if (run != _run) return;
      ErrorLog.record(e, st, where: 'Band spielen');
      stop();
    } finally {
      _feeding = false;
    }
  }

  /// Auf dem nächsten Taktanfang zu dem wechseln, was jetzt eingestellt ist.
  Future<void> _swap() async {
    final run = ++_run;
    final wanted = _wanted;
    if (wanted == null || _timeline.isEmpty) return;
    try {
      var lead = const Duration(milliseconds: 260);
      for (var attempt = 0; attempt < 6; attempt++) {
        final (at, from) = _nextBar(_out.now + lead);
        final old = from.spec;
        // Ohne neue Wahl bleibt die Band in der Tonart, die an dieser Stelle
        // dran ist (sie kann gerade am Weiterwandern sein).
        final spec = _rootChosen ? wanted : wanted.inKey(old.root);
        final goesOn =
            old.progression.id == spec.progression.id &&
            old.type.id == spec.type.id &&
            old.beatsPerBar == spec.beatsPerBar &&
            old.root == spec.root;
        final next = goesOn
            ? _Segment(spec, from.firstBar, _chunk(spec, from.firstBar), from.round)
            : _Segment(spec, 0, _chunk(spec, 0), 0);
        next.newKey = spec.root != wanted.root;
        final audio = await _render(next, crash: false);
        if (run != _run) return;
        await _load(next, audio);
        if (run != _run) {
          _drop([next]);
          return;
        }
        if (_out.now + const Duration(milliseconds: 30) > at) {
          // Der Takt ist schon vorbei: nochmals, mit mehr Vorlauf.
          _drop([next]);
          lead *= 2;
          continue;
        }
        final gone = <_Segment>[];
        for (final s in _timeline) {
          if (s.start >= at) {
            gone.add(s);
          } else if (s.end > at) {
            s.cutAt = at;
          } else {
            // Klingt nur noch nach.
            continue;
          }
          for (final v in s.voices.values) {
            _out.stop(v, s.start >= at ? _out.now : at);
          }
        }
        _timeline.removeWhere(gone.contains);
        Timer(const Duration(milliseconds: 200), () => _drop(gone));
        _schedule(next, at);
        _rootChosen = false;
        return;
      }
    } catch (e, st) {
      if (run != _run) return;
      ErrorLog.record(e, st, where: 'Band umstellen');
      stop();
    }
  }

  /// Der erste Taktanfang ab [from] und was dort nach altem Plan käme.
  (Duration, _Segment) _nextBar(Duration from) {
    for (final s in _timeline) {
      for (var k = 0; k < s.bars; k++) {
        final at = s.barAt(k);
        if (at >= s.end) break;
        if (at >= from && !s.counting) {
          return (at, _Segment(s.spec, s.firstBar + k, 1, s.round));
        }
      }
    }
    final last = _timeline.last;
    var next = _after(last);
    var at = last.end;
    // Der Vorlauf reicht über alles Geplante hinaus: Takt für Takt weiter.
    while (at < from) {
      at += next.spec.bar;
      next = _after(_Segment(next.spec, next.firstBar, 1, next.round));
    }
    return (at, _Segment(next.spec, next.firstBar, 1, next.round));
  }

  void _drop(List<_Segment> segments) {
    for (final s in segments) {
      for (final src in s.sources) {
        unawaited(_out.unload(src).catchError((Object _) {}));
      }
      s.sources.clear();
      s.voices.clear();
    }
  }

  void _updateMoment(Duration t) {
    _Segment? seg;
    for (final s in _timeline) {
      if (s.start <= t) seg = s;
    }
    seg ??= _timeline.first;
    final spec = seg.spec;
    final beats = max(0, ((t - seg.start).inMicroseconds / (spec.bar.inMicroseconds / spec.beatsPerBar)).floor());
    final k = min(beats ~/ spec.beatsPerBar, seg.bars - 1);
    final bar = seg.firstBar + k;
    final old = _moment;
    final beat = beats % spec.beatsPerBar;
    if (old != null &&
        old.bar == bar &&
        old.beat == beat &&
        old.counting == seg.counting &&
        identical(old.chord, spec.progression.bars[bar]) &&
        old.scale.root == spec.root &&
        old.scale.type.id == spec.type.id) {
      return;
    }
    Note? upcoming;
    if (spec.roundsPerKey > 0 &&
        !seg.counting &&
        bar == spec.progression.length - 1 &&
        seg.round == spec.roundsPerKey - 1) {
      upcoming = nextKey(spec.root, spec.type);
    }
    _moment = BandMoment(
      scale: Scale(spec.root, spec.type),
      chord: spec.progression.bars[bar],
      bar: bar,
      beat: beat,
      beatsPerBar: spec.beatsPerBar,
      counting: seg.counting,
      nextRoot: upcoming,
    );
    if (seg.newKey) {
      seg.newKey = false;
      if (!_rootChosen) {
        _wanted = _wanted?.inKey(spec.root);
        onKey?.call(spec.root);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
