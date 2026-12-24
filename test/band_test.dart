import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Interval;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/band/band_player.dart';
import 'package:prova/core/band/groove.dart';
import 'package:prova/core/band/instruments.dart';
import 'package:prova/core/band/progressions.dart';
import 'package:prova/core/band/renderer.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/scales.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/main.dart';
import 'package:prova/widgets/fretboard.dart';

import 'band_fakes.dart';

const g = Note(Letter.g);

BandPart part(BandStyle style, Progression p, {int beats = 4, int? tempo, int root = 7, int seed = 1}) => BandPart(
  style: style,
  tempo: tempo ?? style.defaultTempo,
  beatsPerBar: beats,
  root: root,
  bars: p.bars,
  next: (root, p.bars.first),
  totalBars: p.length,
  crash: true,
  seed: seed,
  extensions: {for (var i = 0; i < 12; i++) i},
);

void main() {
  setUp(() => L10n.language.value = AppLanguage.de);

  group('Akkordfolgen', () {
    test('Jede Tonleiter hat welche, mit 4 oder 12 Takten und eindeutig', () {
      for (final t in Scales.all) {
        final all = Progressions.of(t);
        expect(all, isNotEmpty, reason: t.id);
        expect({for (final p in all) p.id}, hasLength(all.length));
        for (final p in all) {
          expect(p.length, anyOf(4, 12), reason: '${t.id} ${p.id}');
          expect(p.spans.fold(0, (a, s) => a + s.$3), p.length);
        }
        expect(all.last.spans, hasLength(1), reason: 'zuletzt nur der Grundakkord: ${t.id}');
      }
    });

    test('Wo die Tonleiter passen soll, gehören alle Akkordtöne dazu', () {
      for (final t in Scales.all) {
        // Pentatonik und Blues spielt man bewusst über die ganze Tonart.
        if (t.family == ScaleFamily.pentatonic) continue;
        final scale = Scale(g, t);
        for (final p in Progressions.of(t)) {
          for (final c in p.bars) {
            final inside = c.notesIn(scale).every((n) => scale.contains(n.pitchClass));
            expect(inside, !c.away, reason: '${t.id}: ${c.symbol(scale, NoteNaming.german)}');
          }
        }
      }
    });

    test('Schreibweise wie in der Tonleiter: G7alt mit Ces, Auflösung nach C', () {
      final scale = Scale(g, Scales.byId('altered'));
      final p = Progressions.of(scale.type).first;
      String names(BandChord c) => c.notesIn(scale).map((n) => noteName(n, NoteNaming.german)).join(' ');
      expect(p.bars.first.symbol(scale, NoteNaming.german), 'G7alt');
      expect(names(p.bars.first), 'G Ces Es F');
      expect(p.bars.last.symbol(scale, NoteNaming.german), 'Cmaj7');
      expect(names(p.bars.last), 'C E G H');
      final half = Progressions.of(Scales.byId('locrian')).first.bars.first;
      expect(half.symbol(Scale(g, Scales.byId('locrian')), NoteNaming.german), 'Gm7♭5');
    });
  });

  group('Stimmen', () {
    test('Alles liegt im Takt und in der Lage der Instrumente', () {
      for (final style in BandStyle.values) {
        for (final beats in const [4, 3]) {
          for (final tempo in const [50, 120, 200]) {
            for (final t in Scales.all) {
              for (var root = 0; root < 12; root += 5) {
                final b = part(style, Progressions.of(t).first, beats: beats, tempo: tempo, root: root);
                final groove = Groove(b);
                final why = '${style.name} $beats $tempo ${t.id}';
                for (final n in groove.drums()) {
                  expect(n.beat, inInclusiveRange(0, b.beats - 0.01), reason: why);
                }
                for (final n in groove.bass()) {
                  expect(n.beat, lessThan(b.beats), reason: why);
                  expect(n.midi, inInclusiveRange(27, 53), reason: why);
                }
                for (final n in groove.piano()) {
                  expect(n.beat, lessThan(b.beats), reason: why);
                  expect(n.midi, inInclusiveRange(48, 78), reason: why);
                }
              }
            }
          }
        }
      }
    });

    test('Der Bass beginnt jeden Takt mit dem Grundton des Akkords', () {
      for (final style in BandStyle.values) {
        final p = Progressions.of(Scales.byId('aeolian')).first;
        final notes = Groove(part(style, p)).bass();
        for (var bar = 0; bar < 4; bar++) {
          final first = notes.firstWhere((n) => n.beat == bar * 4.0);
          expect(first.midi! % 12, (7 + p.bars[bar].at.semitones) % 12, reason: style.name);
        }
      }
    });

    test('Gehender Bass: vier Viertel, nie zweimal derselbe Ton, nah am nächsten Grundton', () {
      for (var seed = 0; seed < 30; seed++) {
        final p = Progressions.of(Scales.byId('ionian')).first;
        final notes = Groove(part(BandStyle.swing, p, seed: seed)).bass();
        expect(notes, hasLength(16));
        for (var i = 1; i < notes.length; i++) {
          expect(notes[i].midi, isNot(notes[i - 1].midi), reason: 'seed $seed, Schlag $i');
          if (i % 4 == 0) expect((notes[i].midi! - notes[i - 1].midi!).abs(), lessThanOrEqualTo(2));
        }
      }
    });

    test('Das Klavier spielt nur Töne, die zum Akkord oder zur Tonleiter gehören', () {
      final t = Scales.byId('dorian');
      final scale = Scale(g, t);
      for (final style in BandStyle.values) {
        final b = BandPart(
          style: style,
          tempo: 100,
          beatsPerBar: 4,
          root: 7,
          bars: Progressions.of(t).first.bars,
          next: (7, Progressions.of(t).first.bars.first),
          extensions: {for (final n in scale.notes) n.pitchClass},
        );
        for (final n in Groove(b).piano()) {
          expect(scale.contains(n.midi! % 12), isTrue, reason: '${style.name} ${n.midi}');
        }
      }
    });
  });

  group('Klang', () {
    test('Jeder Klang ist hörbar, endlich und beginnt ohne Knacken', () {
      final hits = {
        for (final d in Drum.values) d.name: Instruments.drum(d),
        for (final m in const [28, 40]) 'E-Bass $m': Instruments.electricBass(m, 0.8),
        for (final m in const [28, 40]) 'Kontrabass $m': Instruments.uprightBass(m, 0.8),
        for (final m in const [50, 62, 76]) 'Klavier $m': Instruments.piano(m, 0.8),
        for (final m in const [50, 76]) 'E-Piano $m': Instruments.electricPiano(m, 0.8),
      };
      hits.forEach((name, h) {
        var peak = 0.0;
        for (final v in [...h.left, ...h.right]) {
          expect(v.isFinite, isTrue, reason: name);
          peak = max(peak, v.abs());
        }
        expect(peak, greaterThan(0.05), reason: name);
        expect(peak, lessThan(4), reason: name);
        expect(h.left.first.abs(), lessThan(0.02), reason: name);
        expect(h.left.last.abs(), lessThan(0.001), reason: name);
      });
    });

    test('Klavier und Bass sind richtig gestimmt', () {
      for (final (midi, h) in [
        (69, Instruments.piano(69, 0.6)),
        (60, Instruments.electricPiano(60, 0.6)),
        (40, Instruments.electricBass(40, 0.6)),
        (33, Instruments.uprightBass(33, 0.6)),
      ]) {
        final f = 440 * pow(2, (midi - 69) / 12);
        double level(double hz) {
          var a = 0.0, b = 0.0;
          for (var i = 0; i < 40000; i++) {
            a += h.left[i] * cos(2 * pi * hz * i / 44100);
            b += h.left[i] * sin(2 * pi * hz * i / 44100);
          }
          return sqrt(a * a + b * b);
        }

        // Einen Viertelton daneben ist deutlich weniger los.
        expect(level(f.toDouble()), greaterThan(3 * level(f * 1.0293)), reason: '$midi');
        expect(level(f.toDouble()), greaterThan(3 * level(f / 1.0293)), reason: '$midi');
      }
    });

    test('Die Mischung übersteuert bei üblicher Lautstärke nicht', () {
      final mixer = BandMixer();
      for (final style in BandStyle.values) {
        final b = part(style, Progressions.of(Scales.byId('mixolydian')).first);
        final tracks = mixer.render(b).tracks;
        final d = Int16List.sublistView(tracks[Instrument.drums]!, 44);
        final p = Int16List.sublistView(tracks[Instrument.piano]!, 44);
        final bass = Int16List.sublistView(tracks[Instrument.bass]!, 44);
        expect(d.length, p.length);
        expect(d.length, bass.length * 2);
        expect(d.length / 2 / 44100, closeTo(b.seconds + BandMixer.tailSeconds, 0.001));
        var peak = 0.0;
        for (var i = 0; i < bass.length; i++) {
          peak = max(peak, (d[2 * i] + p[2 * i] + bass[i]).abs() / 32768 * 0.64);
        }
        expect(peak, inInclusiveRange(0.3, 1.0), reason: style.name);
      }
    });

    test('Der Helfer neben der App liefert dasselbe', () async {
      final worker = BandWorker();
      final b = part(BandStyle.swing, Progressions.of(Scales.byId('altered')).last, tempo: 200);
      final audio = await worker.render(b);
      expect(audio.tracks[Instrument.bass], BandMixer().render(b).tracks[Instrument.bass]);
      expect((await worker.countIn(200, 3)).length, greaterThan(44100));
      worker.dispose();
    });
  });

  group('Ablauf', () {
    late FakeOutput out;
    late FakeRenderer renderer;
    late BandPlayer player;
    BandSpec spec({
      Note root = g,
      String scale = 'dorian',
      int tempo = 120,
      BandStyle style = BandStyle.rock,
      int rounds = 0,
      int beats = 4,
      int progression = 0,
    }) {
      final t = Scales.byId(scale);
      return BandSpec(
        root: root,
        type: t,
        progression: Progressions.of(t)[progression],
        style: style,
        tempo: tempo,
        beatsPerBar: beats,
        roundsPerKey: rounds,
      );
    }

    setUp(() {
      out = FakeOutput()..t = const Duration(seconds: 7);
      renderer = FakeRenderer();
      player = BandPlayer(output: out, renderer: renderer);
    });

    Future<void> finish(WidgetTester tester) async {
      player.stop();
      await tester.pump(const Duration(seconds: 1));
      expect(out.loaded, isEmpty, reason: 'alle Klänge weggeräumt');
    }

    testWidgets('Einzählen, dann ohne Lücke ein Stück ans andere', (tester) async {
      await player.start(spec());
      expect(player.isOn, isTrue);
      final stick = out.voices.first;
      // Ein Takt bei 120 dauert zwei Sekunden, vier Takte acht.
      expect(out.bass.first.at - stick.at, const Duration(seconds: 2));
      await advance(tester, out, const Duration(seconds: 31));
      final starts = [for (final v in out.bass) v.at];
      expect(starts.length, greaterThanOrEqualTo(4));
      for (var i = 1; i < starts.length; i++) {
        expect(starts[i] - starts[i - 1], const Duration(seconds: 8));
      }
      // Alle drei Instrumente beginnen immer auf die Mikrosekunde zusammen.
      for (final at in starts) {
        expect(out.voices.where((v) => v.at == at), hasLength(3));
      }
      expect({for (final p in renderer.parts) p.seed}, hasLength(renderer.parts.length));
      await finish(tester);
    });

    testWidgets('Zeigt Takt, Schlag und Akkord so, wie es zu hören ist', (tester) async {
      await player.start(spec());
      await advance(tester, out, const Duration(milliseconds: 1000));
      expect(player.moment!.counting, isTrue);
      await advance(tester, out, const Duration(milliseconds: 1400));
      expect(player.moment!.counting, isFalse);
      expect((player.moment!.bar, player.moment!.beat), (0, 0));
      expect(player.moment!.chord.quality, 'm7');
      await advance(tester, out, const Duration(milliseconds: 2500));
      expect((player.moment!.bar, player.moment!.beat), (1, 1));
      expect(player.moment!.chord.quality, '7');
      await finish(tester);
    });

    testWidgets('Tempo ändern: auf dem nächsten Takt, am selben Ort der Folge', (tester) async {
      await player.start(spec());
      await advance(tester, out, const Duration(milliseconds: 3400));
      final before = out.bass.first;
      player.sync(spec(tempo: 60));
      await advance(tester, out, const Duration(milliseconds: 1000));
      final after = out.bass.singleWhere((v) => v.at == before.stopAt);
      final played = renderer.parts.firstWhere((p) => p.tempo == 60);
      // Der Wechsel liegt genau auf einem alten Taktanfang.
      final bars = (after.at - before.at).inMicroseconds / 2e6;
      expect(bars, bars.roundToDouble());
      expect(bars.round(), 1);
      expect(played.firstBar, 1);
      await advance(tester, out, const Duration(seconds: 20));
      expect(out.bass.where((v) => v.stopAt == null).last.at, greaterThan(after.at));
      await finish(tester);
    });

    testWidgets('Andere Tonleiter oder anderer Grundton: beginnt die Folge neu', (tester) async {
      await player.start(spec());
      await advance(tester, out, const Duration(milliseconds: 5000));
      player.sync(spec(scale: 'altered', style: BandStyle.swing));
      await advance(tester, out, const Duration(milliseconds: 1500));
      expect(renderer.parts.last.firstBar, 0);
      final keys = <Note>[];
      player.onKey = keys.add;
      player.sync(spec(root: const Note(Letter.d), scale: 'altered', style: BandStyle.swing));
      await advance(tester, out, const Duration(seconds: 4));
      expect(player.moment!.scale.root, const Note(Letter.d));
      expect(keys, isEmpty, reason: 'selbst gewählt: nicht zurückmelden');
      await finish(tester);
    });

    testWidgets('Tonart wandern: alle vier Takte eine Quarte, nach zwölf wieder daheim', (tester) async {
      final keys = <Note>[];
      player.onKey = (n) {
        keys.add(n);
        // Wie in der App: Die Einstellung folgt der Band.
        player.sync(spec(root: n, tempo: 200, rounds: 1));
      };
      await player.start(spec(tempo: 200, rounds: 1));
      var warned = false;
      player.addListener(() => warned = warned || player.moment?.nextRoot == const Note(Letter.c));
      await advance(tester, out, const Duration(seconds: 60));
      expect(warned, isTrue);
      expect(keys.length, greaterThanOrEqualTo(12));
      expect(keys.take(3), const [Note(Letter.c), Note(Letter.f), Note(Letter.b, -1)]);
      expect({for (final k in keys.take(12)) k.pitchClass}, hasLength(12));
      expect(keys[11].pitchClass, 7);
      // Das Wandern selbst schneidet nichts ab.
      expect(out.voices.where((v) => v.stopAt != null), isEmpty);
      await finish(tester);
    });

    testWidgets('Beim Wandern das Tempo ändern: Die Tonart bleibt, wo sie ist', (tester) async {
      final keys = <Note>[];
      var tempo = 120;
      player.onKey = (n) {
        keys.add(n);
        player.sync(spec(root: n, tempo: tempo, rounds: 1));
      };
      await player.start(spec(rounds: 1));
      // Kurz vor dem Wechsel nach C.
      await advance(tester, out, const Duration(milliseconds: 9300));
      tempo = 130;
      player.sync(spec(tempo: 130, rounds: 1));
      await advance(tester, out, const Duration(seconds: 3));
      expect(keys, const [Note(Letter.c)]);
      expect(player.moment!.scale.root, const Note(Letter.c));
      await advance(tester, out, const Duration(seconds: 8));
      expect(keys.last, const Note(Letter.f));
      await finish(tester);
    });

    testWidgets('Langsames Gerät: kommt trotzdem wieder in den Takt', (tester) async {
      await player.start(spec(tempo: 200, beats: 3));
      renderer.delay = const Duration(milliseconds: 700);
      await advance(tester, out, const Duration(seconds: 3));
      player.sync(spec(tempo: 200, beats: 3, style: BandStyle.funk));
      await advance(tester, out, const Duration(seconds: 12));
      expect(renderer.parts.last.style, BandStyle.funk);
      expect(player.moment, isNotNull);
      final played = [
        for (final v in out.bass)
          if (v.stopAt == null || v.stopAt! > v.at) v.at,
      ];
      for (var i = 1; i < played.length; i++) {
        expect(played[i], greaterThan(played[i - 1]));
      }
      renderer.delay = Duration.zero;
      await tester.pump(const Duration(seconds: 1));
      await finish(tester);
    });

    testWidgets('Anhalten beim Rechnen, Lautstärke, kein Ton', (tester) async {
      renderer.delay = const Duration(milliseconds: 300);
      final starting = player.start(spec());
      player.stop();
      await tester.pump(const Duration(seconds: 1));
      await starting;
      expect(out.voices, isEmpty);
      renderer.delay = Duration.zero;
      await player.start(spec());
      player.setMix(const {Instrument.drums: 0, Instrument.bass: 1, Instrument.piano: 0.5});
      expect(out.bass.last.volume, 1);
      expect(out.voices.lastWhere((v) => v.name.startsWith('band-piano')).volume, 0.25);
      await finish(tester);
      out.works = false;
      await player.start(spec());
      expect(player.isOn, isFalse);
      expect(player.failed, isTrue);
    });
  });

  test('Einstellungen der Band speichern und laden', () {
    final s = ProvaSettings(scaleId: 'altered', bandStyle: BandStyle.bossa, bandThree: true, bandRoundsPerKey: 2)
      ..bandTempo = 140
      ..bandMuted.add(Instrument.bass);
    s.bandVolumes[Instrument.piano] = 0.3;
    s.bandProgressions['altered'] = Progressions.of(s.scaleType).last.id;
    final back = ProvaSettings.fromJson(s.toJson());
    expect(BandSpec.of(back), BandSpec.of(s));
    expect(back.bandMix, {Instrument.drums: 0.8, Instrument.bass: 0, Instrument.piano: 0.3});
    back.bandStyle = BandStyle.rock;
    expect(back.bandTempo, BandStyle.rock.defaultTempo);
    final odd = ProvaSettings.fromJson({
      'bandTempos': 3,
      'bandVolumes': 'x',
      'bandProgressions': {'altered': 'weg'},
      'bandMuted': 1,
    });
    expect(odd.bandProgression, Progressions.of(odd.scaleType).first);
  });

  group('Bildschirm', () {
    late FakeOutput out;
    setUp(() {
      out = FakeOutput();
      BandPlayer.instance = BandPlayer(output: out, renderer: FakeRenderer());
    });

    Future<ProvaState> open(WidgetTester tester, ProvaSettings s, {Size size = const Size(1280, 800)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = ProvaState.memory(s);
      await tester.pumpWidget(ProvaApp(state: state));
      await tester.pump();
      return state;
    }

    List<String> lit(WidgetTester tester) => {
      for (final d in tester.widget<Fretboard>(find.byType(Fretboard)).dots)
        if (d.kind == DotKind.chord || d.kind == DotKind.chordRoot) d.label,
    }.toList()..sort();

    testWidgets('Band starten: Der klingende Akkord leuchtet, dann die Auflösung', (tester) async {
      final state = await open(tester, ProvaSettings());
      await tester.tap(find.text('Band'));
      await tester.pump();
      expect(state.settings.panel, BottomPanel.band);
      expect(find.text('G-Superlokrisch passt zu G7alt. Bei Cmaj7 spielst du Akkordtöne.'), findsOneWidget);
      expect(lit(tester), isEmpty);
      await tester.tap(find.text('Abspielen'));
      await tester.pump();
      expect(find.text('Anhalten'), findsOneWidget);
      await advance(tester, out, const Duration(seconds: 3));
      expect(find.text('G7alt: G, Ces, Es, F.'), findsOneWidget);
      expect(lit(tester), ['Ces', 'Es', 'F', 'G']);
      await advance(tester, out, const Duration(seconds: 3));
      expect(find.text('Cmaj7: C, E, G, H. Hier passen nur die Akkordtöne.'), findsOneWidget);
      expect(lit(tester), ['C', 'E', 'G', 'H']);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(state.settings.bandTempo, 135);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Abspielen'), findsOneWidget);
      expect(lit(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tonart wandern: Titel und Griffbrett gehen mit', (tester) async {
      final state = await open(
        tester,
        ProvaSettings(scaleId: 'dorian', panel: BottomPanel.band, bandRoundsPerKey: 1, bandTempos: {'swing': 200}),
      );
      await tester.tap(find.text('Abspielen'));
      await advance(tester, out, const Duration(milliseconds: 5500));
      expect(find.text('Gleich geht es in C weiter.'), findsOneWidget);
      await advance(tester, out, const Duration(milliseconds: 1500));
      expect(state.settings.root, const Note(Letter.c));
      expect(lit(tester), contains('C'));
      await tester.tap(find.text('Anhalten'));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Handy: Beim Blues rollt die Akkordreihe mit', (tester) async {
      await open(
        tester,
        ProvaSettings(scaleId: 'minor_blues', panel: BottomPanel.band, bandTempos: {'swing': 200}),
        size: const Size(640, 340),
      );
      await tester.tap(find.byTooltip('Abspielen'));
      await advance(tester, out, const Duration(milliseconds: 15200));
      final last = tester.getRect(find.text('Takt 12'));
      expect(BandPlayer.instance.moment!.bar, 11);
      expect(last.right, lessThan(tester.getRect(find.byTooltip('Band einstellen')).left));
      BandPlayer.instance.stop();
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Einstellen, auch mitten im Spiel, in allen Grössen und Sprachen', (tester) async {
      for (final size in const [Size(1280, 800), Size(780, 360), Size(640, 340), Size(900, 600)]) {
        for (final lang in AppLanguage.values) {
          for (final scale in const ['altered', 'minor_blues', 'ionian_s5']) {
            L10n.language.value = lang;
            final state = await open(
              tester,
              ProvaSettings(scaleId: scale, panel: BottomPanel.band, bandRoundsPerKey: 1, bandStyle: BandStyle.bossa),
              size: size,
            );
            expect(tester.takeException(), isNull, reason: '$size ${lang.name} $scale');
            await tester.tap(find.byTooltip(lang == AppLanguage.de ? 'Band einstellen' : 'Set up the band').first);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Funk'));
            await tester.pumpAndSettle();
            expect(state.settings.bandStyle, BandStyle.funk);
            expect(tester.takeException(), isNull, reason: 'Fenster $size ${lang.name} $scale');
            await tester.pumpWidget(const SizedBox());
          }
        }
      }
    });

    testWidgets('Ohne Ton startet die Band nicht, bietet aber an, ihn einzuschalten', (tester) async {
      final state = await open(tester, ProvaSettings(panel: BottomPanel.band, sound: false));
      await tester.tap(find.text('Abspielen'));
      await tester.pumpAndSettle();
      expect(find.text('Der Ton ist ausgeschaltet.'), findsOneWidget);
      await tester.tap(find.text('Einschalten'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(state.settings.sound, isTrue);
      expect(BandPlayer.instance.isOn, isTrue);
      BandPlayer.instance.stop();
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
