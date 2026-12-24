import 'dart:math' show pow;
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Interval;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/audio/ear.dart';
import 'package:prova/core/audio/note_tracker.dart';
import 'package:prova/core/audio/pitch_detector.dart';
import 'package:prova/core/audio/sounds.dart';
import 'package:prova/core/audio/tuner.dart';
import 'package:prova/core/music/guitar.dart';
import 'package:prova/core/music/scales.dart';
import 'package:prova/core/practice/play_run.dart';
import 'package:prova/core/practice/progress.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/main.dart';
import 'package:prova/widgets/fretboard.dart';

import 'guitar_sound.dart';
import 'listen_fakes.dart';

/// Alle Werte der Tonerkennung für ein Stück Ton.
List<PitchReading> readings(Float32List x) {
  final d = PitchDetector();
  return [
    for (var at = 0; at + d.windowSize <= x.length; at += 1024)
      d.detect(Float32List.sublistView(x, at, at + d.windowSize)),
  ];
}

List<int> notes(Float32List x) {
  final t = NoteTracker(lowest: 38, highest: 79);
  return [for (final r in readings(x)) ?t.add(r)];
}

void main() {
  setUp(() => L10n.language.value = AppLanguage.de);

  group('Tonerkennung', () {
    test('Alle Töne der Gitarre auf wenige Cent genau', () {
      for (var midi = 33; midi <= 88; midi++) {
        final rs = readings(guitarString(midi.toDouble(), seconds: 0.4)).skip(2);
        for (final r in rs) {
          expect(r.midi, midi);
          expect(r.cents.abs(), lessThan(7), reason: '$midi');
        }
      }
    });

    test('Tiefe Saiten auch dann, wenn das Mikrofon den Grundton kaum hört', () {
      for (var midi = 38; midi <= 52; midi++) {
        final heard = notes(guitarString(midi.toDouble(), lowCut: 300, noise: 0.002, loud: 0.1));
        expect(heard, [midi]);
      }
    });

    test('Eigene Klänge der App', () {
      for (final midi in const [40, 47, 55, 64, 72]) {
        expect(notes(Sounds.pluckSamples(midi)), [midi]);
      }
    });

    test('Stille und Rauschen sind keine Töne', () {
      expect(notes(silence(0.5)), isEmpty);
      final hiss = guitarString(60, noise: 0.05, loud: 0);
      expect(notes(hiss), isEmpty);
    });
  });

  group('Gespielte Töne', () {
    test('Eine Tonleiter in raschen Achteln, jeder Ton genau einmal', () {
      const scale = [43, 44, 46, 47, 49, 51, 53, 55, 53, 51, 49, 47, 46, 44, 43];
      final x = joined([for (final (i, m) in scale.indexed) guitarString(m.toDouble(), seconds: 0.22, seed: i)]);
      expect(notes(x), scale);
    });

    test('Derselbe Ton zweimal angeschlagen zählt zweimal, Ausklingen nicht', () {
      final x = joined([guitarString(52, seconds: 0.8), guitarString(52, seconds: 0.8, seed: 2)]);
      expect(notes(x), [52, 52]);
    });

    test('Bleibt beim Ausklingen nur der Oberton, ist das kein neuer Ton', () {
      final t = NoteTracker(lowest: 40, highest: 79);
      PitchReading r(double hz, double level) => PitchReading(frequency: hz, clarity: 0.95, level: level);
      final out = [
        for (var i = 0; i < 6; i++) ?t.add(r(82.41, 0.1 - i * 0.01)),
        for (var i = 0; i < 10; i++) ?t.add(r(164.81, 0.04)),
        // Wirklich eine Oktave höher gespielt: Es wird lauter.
        for (var i = 0; i < 6; i++) ?t.add(r(164.81, 0.12)),
      ];
      expect(out, [40, 52]);
    });

    test('Unklares, Verstimmtes und zu Hohes wird überhört', () {
      final t = NoteTracker(lowest: 40, highest: 79);
      PitchReading r(double midi, double clarity) =>
          PitchReading(frequency: 440 * pow(2, (midi - 69) / 12).toDouble(), clarity: clarity, level: 0.1);
      expect([for (var i = 0; i < 10; i++) ?t.add(r(60, 0.6))], isEmpty);
      expect([for (var i = 0; i < 10; i++) ?t.add(r(60.48, 0.95))], isEmpty);
      expect([for (var i = 0; i < 10; i++) ?t.add(r(95, 0.95))], isEmpty);
    });
  });

  group('Stimmgerät', () {
    Tuner feed(Tuner t, double midi) {
      readings(guitarString(midi, seconds: 0.9)).forEach(t.add);
      return t;
    }

    test('Erkennt in jeder Stimmung jede Saite und die Richtung', () {
      for (final tuning in Tuning.presets) {
        for (var i = 0; i < 6; i++) {
          final midi = tuning.strings[i].midi;
          final low = feed(Tuner(tuning.strings), midi - 0.3);
          expect(low.string, i, reason: '${tuning.id} $i');
          expect(low.cents, closeTo(-30, 4));
          expect(low.tuned, isEmpty);
          final good = feed(Tuner(tuning.strings), midi.toDouble());
          expect(good.inTune, isTrue, reason: '${tuning.id} $i ${good.cents}');
          expect(good.tuned, {i});
        }
      }
    });

    test('Von Hand gewählte Saite: auch wenn sie weit daneben ist', () {
      final t = Tuner(Tuning.standard.strings)..choose(5);
      feed(t, 44);
      expect(t.string, 5);
      expect(t.cents, closeTo(400, 6));
      expect(t.shown, 50);
      t.choose(5);
      feed(t, 44);
      expect(t.string, 4);
    });

    test('Eine Saite, die wieder verstimmt ist, verliert den Haken', () {
      final t = feed(Tuner(Tuning.standard.strings), 45);
      expect(t.tuned, {4});
      feed(t, 44.8);
      expect(t.tuned, isEmpty);
    });
  });

  group('Ohr', () {
    test('Hört nur, solange es an ist, und nur für den, der es will', () async {
      final mic = FakeMic();
      final ear = Ear(input: mic);
      final a = Object(), b = Object();
      final heard = <int>[];
      ear.readings.listen((r) {
        if (r.hasPitch) heard.add(r.midi);
      });
      expect(mic.isOpen, isFalse);
      expect(await ear.start(a), isTrue);
      mic.feed(guitarString(60, seconds: 0.3));
      expect(heard.toSet(), {60});
      // Ein anderer darf es nicht ausschalten.
      await ear.stop(b);
      expect(mic.isOpen, isTrue);
      await ear.stop(a);
      expect(mic.isOpen, isFalse);
      expect(ear.level.value, 0);
      // Übergabe ohne aus und wieder ein.
      await ear.start(a);
      await ear.start(b);
      expect(mic.opened, 2);
      await ear.stop(a);
      expect(mic.isOpen, isTrue);
      await ear.stop(b);
      expect(mic.isOpen, isFalse);
    });

    test('Rasch ein und aus: Am Schluss ist es aus', () async {
      final mic = FakeMic();
      final ear = Ear(input: mic);
      final a = Object();
      final started = ear.start(a);
      final stopped = ear.stop(a);
      expect(await started, isFalse);
      await stopped;
      expect(mic.isOpen, isFalse);
      expect(ear.isOn, isFalse);
    });

    test('Nicht erlaubt: sagt es und lässt sich nochmals versuchen', () async {
      final mic = FakeMic()..problem = MicProblem.denied;
      final ear = Ear(input: mic);
      final a = Object();
      expect(await ear.start(a), isFalse);
      expect(ear.problem, MicProblem.denied);
      mic.problem = null;
      expect(await ear.start(a), isTrue);
      expect(ear.problem, isNull);
      await ear.stop(a);
    });
  });

  group('Tonleiter spielen', () {
    test('Hinauf und hinunter, in jeder Tonleiter und Lage spielbar', () {
      for (final t in Scales.all) {
        for (final position in const [null, 1, 5, 9]) {
          final s = ProvaSettings(scaleId: t.id, positionStart: position, practiceAllKeys: true);
          final runs = PlayRun.round(s);
          expect(runs, hasLength(12));
          for (final run in runs) {
            expect(run.midis.length, run.up.length * 2 - 1);
            expect(run.midis.first, run.midis.last);
            for (final m in run.midis) {
              expect(run.positions(m), isNotEmpty, reason: '${t.id} $position');
            }
            while (!run.done) {
              expect(run.hear(run.target), PlayVerdict.right);
            }
            expect(run.steps.values.toSet(), {true});
          }
        }
      }
    });

    test('In jeder Lage fehlt kein Ton, auch wenn vier Bünde nicht reichen', () {
      for (final t in Scales.all) {
        for (var position = 1; position <= 9; position++) {
          final run = PlayRun.round(ProvaSettings(scaleId: t.id, positionStart: position)).single;
          for (var i = 1; i < run.up.length; i++) {
            final step = run.scale.indexOf(run.up[i] % 12)!, before = run.scale.indexOf(run.up[i - 1] % 12)!;
            expect(step, (before + 1) % run.scale.notes.length, reason: '${t.id} $position');
          }
        }
      }
      // G-Superlokrisch, 3. Lage: Das Ces liegt einen Bund daneben.
      final run = PlayRun.round(ProvaSettings(positionStart: 3)).single;
      expect(run.up, contains(47));
      expect(run.positions(47), [const FretPosition(5, 2), const FretPosition(6, 7)]);
    });

    test('Fehler, Oktave, nachklingender Ton und Überspringen', () {
      final run = PlayRun.round(ProvaSettings()).single;
      expect(run.up, [43, 44, 46, 47, 49, 51, 53, 55]);
      expect(run.hear(43), PlayVerdict.right);
      expect(run.hear(43), PlayVerdict.again);
      expect(run.hear(56), PlayVerdict.octave);
      expect(run.missed, isEmpty);
      expect(run.hear(45), PlayVerdict.wrong);
      expect(run.missed, {1});
      expect(run.hear(44), PlayVerdict.right);
      run.skip();
      expect(run.missed, {1, 2});
      while (!run.done) {
        run.hear(run.target);
      }
      expect(run.steps, {0: true, 1: false, 2: false, 3: true, 4: true, 5: true, 6: true});
    });
  });

  group('Bildschirm', () {
    late FakeMic mic;
    setUp(() {
      mic = FakeMic();
      Ear.instance = Ear(input: mic);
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

    Set<String> labels(WidgetTester tester, DotKind kind) => {
      for (final d in tester.widget<Fretboard>(find.byType(Fretboard)).dots)
        if (d.kind == kind) d.label,
    };

    testWidgets('Zuhören: Der Ton leuchtet, ein falscher wird rot', (tester) async {
      await open(tester, ProvaSettings());
      expect(mic.isOpen, isFalse);
      await tester.tap(find.byTooltip('Mikrofon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beim Spielen zuhören'));
      await tester.pumpAndSettle();
      expect(mic.isOpen, isTrue);
      expect(find.text('Prova hört zu. Spiel einen Ton auf der Gitarre.'), findsOneWidget);
      await mic.play(tester, 47);
      expect(find.text('Ces, die ♭4'), findsOneWidget);
      expect(tester.widget<Fretboard>(find.byType(Fretboard)).sounding, {
        const FretPosition(5, 2),
        const FretPosition(6, 7),
      });
      await mic.play(tester, 48);
      expect(find.text('C gehört nicht zu G-Superlokrisch.'), findsOneWidget);
      expect(labels(tester, DotKind.wrong), {'C'});
      mic.feed(silence(0.3));
      await tester.pump(const Duration(milliseconds: 700));
      expect(labels(tester, DotKind.wrong), isEmpty);
      expect(find.text('Prova hört zu.'), findsOneWidget);
      await tester.tap(find.byTooltip('Mikrofon ausschalten'));
      await tester.pumpAndSettle();
      expect(mic.isOpen, isFalse);
      expect(find.textContaining('hört zu'), findsNothing);
    });

    testWidgets('Das Mikrofon geht aus, wenn Prova verschwindet oder man weggeht', (tester) async {
      await open(tester, ProvaSettings());
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(mic.isOpen, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(mic.isOpen, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(mic.isOpen, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(mic.isOpen, isTrue);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();
      expect(mic.isOpen, isFalse);
    });

    testWidgets('Mikrofon nicht erlaubt: Prova erklärt es', (tester) async {
      mic.problem = MicProblem.denied;
      await open(tester, ProvaSettings());
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(find.text('Prova darf das Mikrofon noch nicht benutzen.'), findsOneWidget);
      mic.problem = null;
      await tester.tap(find.text('Nochmals versuchen'));
      await tester.pumpAndSettle();
      expect(mic.isOpen, isTrue);
    });

    testWidgets('Übung mit der Gitarre: Fehler, Ende, Fortschritt', (tester) async {
      final state = await open(tester, ProvaSettings(positionStart: 3));
      await tester.tap(find.text('Üben'));
      await tester.pumpAndSettle();
      final start = find.byTooltip('Tonleiter spielen starten');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(mic.isOpen, isTrue);
      expect(find.text('Spiel G-Superlokrisch'), findsOneWidget);
      final run = PlayRun.round(state.settings).single;
      expect(labels(tester, DotKind.revealed), {'G'});
      await mic.play(tester, run.midis[0].toDouble());
      expect(find.text('Als Nächstes As (♭2).'), findsOneWidget);
      await mic.play(tester, 45);
      expect(find.text('Das war A. Gesucht ist As (♭2).'), findsOneWidget);
      expect(labels(tester, DotKind.wrong), {'A'});
      for (final m in run.midis.skip(1)) {
        await mic.play(tester, m.toDouble());
      }
      expect(find.text('Geschafft.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('${run.midis.length - 1} von ${run.midis.length} Tönen auf Anhieb richtig'), findsOneWidget);
      expect(find.text('Noch unsicher: ♭2.'), findsOneWidget);
      expect(mic.isOpen, isFalse);
      final type = state.settings.scaleType, p = state.settings.pattern;
      expect(state.progress.boxOf(PracticeProgress.stepKey('play', type, p, 0)), 2);
      expect(state.progress.boxOf(PracticeProgress.stepKey('play', type, p, 1)), 0);
      expect(state.progress.strengthOf(type, p!), 0);
      await tester.tap(find.text('Nochmals'));
      await tester.pumpAndSettle();
      expect(mic.isOpen, isTrue);
      await tester.tap(find.byTooltip('Übung beenden'));
      await tester.pumpAndSettle();
      expect(mic.isOpen, isFalse);
    });

    testWidgets('Auswendig: verrät den Ton erst nach zwei Fehlern', (tester) async {
      await open(tester, ProvaSettings(practiceByHeart: true));
      await tester.tap(find.text('Üben'));
      await tester.pumpAndSettle();
      final start = find.byTooltip('Tonleiter spielen starten');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(labels(tester, DotKind.faded), isEmpty);
      await mic.play(tester, 43);
      expect(find.text('Weiter hinauf.'), findsOneWidget);
      await mic.play(tester, 45);
      expect(find.text('Das war A. Versuch es nochmals.'), findsOneWidget);
      expect(labels(tester, DotKind.revealed), isEmpty);
      await mic.play(tester, 46);
      expect(find.text('Das war B. Gesucht ist As (♭2).'), findsOneWidget);
      expect(labels(tester, DotKind.revealed), {'As'});
      await tester.tap(find.text('Überspringen'));
      await tester.pump(const Duration(seconds: 2));
      expect(labels(tester, DotKind.revealed), isEmpty);
    });

    testWidgets('Stimmen: erkennt die Saite, sagt die Richtung, setzt den Haken', (tester) async {
      final state = await open(tester, ProvaSettings());
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      expect(find.text('Noch nichts gehört'), findsOneWidget);
      await mic.play(tester, 44.8, seconds: 0.6);
      expect(find.text('Zu tief, spann die Saite etwas'), findsOneWidget);
      await mic.play(tester, 45, seconds: 0.9);
      expect(find.text('Stimmt'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('Standard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drop D: D A D G H E'));
      await tester.pumpAndSettle();
      expect(state.settings.tuningId, 'drop_d');
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      await mic.play(tester, 38, seconds: 0.9);
      expect(find.text('Stimmt'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(mic.isOpen, isFalse);
    });

    testWidgets('Alles passt in jeder Grösse und Sprache, auch mit Fehlermeldung', (tester) async {
      for (final size in const [Size(1280, 800), Size(900, 600), Size(780, 360), Size(640, 340)]) {
        for (final lang in AppLanguage.values) {
          for (final problem in const [null, MicProblem.failed, MicProblem.blocked]) {
            final why = '$size ${lang.name} $problem';
            mic.problem = problem;
            L10n.language.value = lang;
            await open(
              tester,
              ProvaSettings(language: lang, practiceAllKeys: true, scaleId: 'ionian_s5'),
              size: size,
            );
            await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
            await tester.pumpAndSettle();
            if (problem == null) await mic.play(tester, 48);
            expect(tester.takeException(), isNull, reason: 'Griffbrett $why');
            await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
            await tester.pumpAndSettle();
            if (problem == null) await mic.play(tester, 44.5);
            expect(tester.takeException(), isNull, reason: 'Stimmgerät $why');
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'Üben $why');
            final start = find.byTooltip(
              lang == AppLanguage.de ? 'Tonleiter spielen starten' : 'Start: Play the scale',
            );
            await tester.scrollUntilVisible(start, 80, scrollable: find.byType(Scrollable).last);
            await tester.tap(start);
            await tester.pumpAndSettle();
            if (problem == null) await mic.play(tester, 48);
            expect(tester.takeException(), isNull, reason: 'Spielen $why');
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 5));
          }
        }
      }
    });
  });
}
