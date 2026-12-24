import 'dart:math';

import 'package:flutter/material.dart' hide Interval;
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/music/guitar.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/patterns.dart';
import 'package:prova/core/music/scales.dart';
import 'package:prova/core/practice/progress.dart';
import 'package:prova/core/practice/round.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/features/practice/practice_screen.dart';
import 'package:prova/main.dart';
import 'package:prova/widgets/fretboard.dart';

void main() {
  setUp(() => L10n.language.value = AppLanguage.de);

  group('Fortschritt', () {
    test('Richtig steigt, falsch fällt, Unsicheres wiegt mehr', () {
      final p = PracticeProgress();
      expect(p.boxOf('a'), isNull);
      p.record('a', correct: true);
      expect(p.isSecure('a'), isFalse);
      p.record('a', correct: true);
      expect(p.isSecure('a'), isTrue);
      p.record('b', correct: false);
      expect(p.weight('b'), greaterThan(p.weight('a')));
      p.record('a', correct: false);
      expect(p.isSecure('a'), isFalse);
      for (var i = 0; i < 20; i++) {
        p.record('c', correct: true);
      }
      expect(p.boxOf('c'), PracticeProgress.top);
    });

    test('Speichern und Laden, auch mit kaputten Werten', () {
      final p = PracticeProgress()..record('x', correct: true);
      expect(PracticeProgress.fromJson(p.toJson()).boxOf('x'), 2);
      final odd = PracticeProgress.fromJson({
        'boxes': {'a': 99, 'b': 'nein', 'c': -3},
      });
      expect(odd.boxOf('a'), 5);
      expect(odd.boxOf('b'), isNull);
      expect(odd.boxOf('c'), 0);
      expect(PracticeProgress.fromJson({'boxes': 7}).isEmpty, isTrue);
    });
  });

  group('Runden', () {
    test('Quintenzirkel: zwölf verschiedene Tonarten, gut lesbar', () {
      final dur = PracticeRound.circleOfFifths(const Note(Letter.c), Scales.byId('ionian'));
      expect(dur.map((n) => noteName(n, NoteNaming.german)).toList(), [
        'C', 'G', 'D', 'A', 'E', 'H', 'Ges', 'Des', 'As', 'Es', 'B', 'F', //
      ]);
      for (final t in Scales.all) {
        final keys = PracticeRound.circleOfFifths(const Note(Letter.g), t);
        expect({for (final k in keys) k.pitchClass}, hasLength(12));
        for (final k in keys) {
          expect(
            Scale(k, t).accidentals,
            lessThanOrEqualTo(Scale(k.enharmonic ?? k, t).accidentals),
            reason: '$k ${t.id}',
          );
        }
      }
    });

    test('Fragen sind immer lösbar: alle Tonleitern, Lagen und Gitarren', () {
      final random = Random(7);
      for (final t in Scales.all) {
        for (final (kind, id) in [
          (PatternKind.frets, null),
          (PatternKind.frets, 5),
          (PatternKind.perString, 1),
          (PatternKind.caged, 3),
        ]) {
          for (final (tuning, capo, frets) in [('standard', 0, 15), ('dadgad', 2, 12), ('standard', 9, 12)]) {
            final s = ProvaSettings(
              scaleId: t.id,
              positionKind: kind,
              positionStart: kind == PatternKind.frets ? id : null,
              patternId: kind == PatternKind.frets ? null : id,
              tuningId: tuning,
              capo: capo,
              frets: frets,
              practiceAllKeys: random.nextBool(),
            );
            final why = '${t.id} ${kind.name} $id $tuning';
            final gaps = PracticeRound(Exercise.gaps, s, PracticeProgress(), random: random);
            final find = PracticeRound(Exercise.find, s, PracticeProgress(), random: random);
            for (var i = 0; i < 3; i++) {
              final g = gaps.question(i) as GapQuestion;
              expect(g.hidden, isNotEmpty, reason: why);
              expect(g.cells.keys, containsAll(g.hidden), reason: why);
              final f = find.question(i) as FindQuestion;
              expect(f.targets, isNotEmpty, reason: why);
              for (final p in f.targets) {
                expect(s.guitar.playable(p), isTrue, reason: why);
              }
            }
          }
        }
      }
    });

    test('Beim Lückenfüllen bleibt ein Grundton stehen', () {
      final round = PracticeRound(
        Exercise.gaps,
        ProvaSettings(positionStart: 5),
        PracticeProgress(),
        random: Random(1),
      );
      for (var i = 0; i < 60; i++) {
        final q = round.question(i) as GapQuestion;
        final roots = q.cells.entries.where((e) => e.value == 0).map((e) => e.key).toSet();
        if (roots.isNotEmpty) expect(roots.difference(q.hidden), isNotEmpty);
        expect(q.hidden, hasLength(4));
      }
    });

    test('Unsicheres kommt öfter dran, nie zweimal nacheinander dasselbe', () {
      final s = ProvaSettings(positionStart: 5);
      final progress = PracticeProgress();
      for (var i = 0; i < 7; i++) {
        final key = PracticeProgress.stepKey('find', s.scaleType, s.pattern!, i);
        for (var k = 0; k < 6; k++) {
          progress.record(key, correct: i != 3);
        }
      }
      final round = PracticeRound(Exercise.find, s, progress, random: Random(3));
      final counts = List.filled(7, 0);
      int? last;
      for (var i = 0; i < 400; i++) {
        final step = (round.question(i) as FindQuestion).step;
        expect(step, isNot(last));
        last = step;
        counts[step]++;
      }
      expect(counts[3], greaterThan(counts[1] * 2));
    });

    test('Erkennen: vier verschiedene Antworten, die sich unterscheiden lassen', () {
      for (final hear in [true, false]) {
        for (final all in [true, false]) {
          final s = ProvaSettings(practiceHear: hear, practiceAllScales: all, positionStart: 3);
          final round = PracticeRound(Exercise.name, s, PracticeProgress(), random: Random(5));
          for (var i = 0; i < 200; i++) {
            final q = round.question(i) as NameQuestion;
            expect({for (final o in q.options) o.id}, hasLength(4));
            expect(q.options.map((o) => o.id), contains(q.scale.type.id));
            expect(q.options.map((o) => o.id), isNot(contains('chromatic')));
            if (hear) continue;
            Set<FretPosition> shape(ScaleType t) => {
              for (var str = 1; str <= 6; str++)
                for (var f = q.pattern!.from; f <= q.pattern!.to; f++)
                  if (Scale(q.scale.root, t).contains(s.guitar.pitchClassAt(FretPosition(str, f))))
                    FretPosition(str, f),
            };
            for (final o in q.options.where((o) => o.id != q.scale.type.id)) {
              expect(shape(o), isNot(equals(shape(q.scale.type))));
            }
          }
        }
      }
    });
  });

  group('Griffbrett', () {
    test('Echte Bundabstände: jeder Bund ist schmaler, der 12. liegt in der Mitte der Saite', () {
      final g = BoardGeometry(const Size(1152, 252), frets: 24);
      final wide = BoardGeometry(const Size(2400, 300), frets: 24);
      for (final geo in [g, wide]) {
        for (var f = 2; f <= 24; f++) {
          expect(geo.widthOf(f), lessThan(geo.widthOf(f - 1)));
        }
      }
      final half = wide.wireX(12) - wide.nutX, end = wide.wireX(24) - wide.nutX;
      expect(half / end, closeTo(0.5 / 0.75, 1e-6));
    });

    test('Schmale Bildschirme: kein Bund wird zu schmal, jede Stelle ist zu treffen', () {
      for (final left in [false, true]) {
        for (final frets in Guitar.fretChoices) {
          final g = BoardGeometry(const Size(724, 200), frets: frets, leftHanded: left, lowStringOnTop: left);
          for (var f = 0; f <= frets; f++) {
            expect(g.widthOf(f), greaterThan(20));
            for (var str = 1; str <= 6; str++) {
              expect(g.positionAt(g.centerOf(FretPosition(str, f))), FretPosition(str, f));
            }
          }
        }
      }
    });
  });

  group('Bildschirm', () {
    Future<(ProvaState, BoardGeometry)> open(
      WidgetTester tester,
      Exercise e,
      ProvaSettings s, {
      Size size = const Size(1280, 800),
      int seed = 2,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      s.sound = false;
      final state = ProvaState.memory(s);
      final round = PracticeRound(e, s, state.progress, random: Random(seed));
      await tester.pumpWidget(
        ProvaApp(
          state: state,
          home: PracticeScreen(exercise: e, round: round),
        ),
      );
      await tester.pump();
      final geo = BoardGeometry(tester.getSize(find.byType(Fretboard)), frets: s.frets);
      return (state, geo);
    }

    Future<void> tapAt(WidgetTester tester, BoardGeometry geo, FretPosition p) async {
      await tester.tapAt(tester.getTopLeft(find.byType(Fretboard)) + geo.centerOf(p));
      await tester.pump();
    }

    /// Dieselbe Runde nochmals, um die Antworten zu kennen.
    Question peek(Exercise e, ProvaSettings s, [int seed = 2]) =>
        PracticeRound(e, s, PracticeProgress(), random: Random(seed)).question(0);

    testWidgets('Lücken füllen: finden, danebentippen, weiter', (tester) async {
      final s = ProvaSettings(positionStart: 5);
      final q = peek(Exercise.gaps, s) as GapQuestion;
      final (state, geo) = await open(tester, Exercise.gaps, s);
      expect(find.text('Welche Töne fehlen?'), findsOneWidget);
      expect(find.text('G-Superlokrisch, 5. Lage. Noch 4 Töne.'), findsOneWidget);
      // Ausserhalb der Lage: zählt nicht.
      await tapAt(tester, geo, const FretPosition(1, 1));
      expect(find.textContaining('gehört nicht'), findsNothing);
      // C gehört nicht zu G-Superlokrisch (Saite 3, Bund 5).
      await tapAt(tester, geo, const FretPosition(3, 5));
      expect(find.text('C gehört nicht zu G-Superlokrisch.'), findsOneWidget);
      for (final p in q.hidden) {
        await tapAt(tester, geo, p);
      }
      expect(find.text('Jetzt sind alle da.'), findsOneWidget);
      expect(state.progress.isEmpty, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('2 von 5'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Töne finden: auflösen bis zum Schluss, dann nochmals', (tester) async {
      final s = ProvaSettings(positionStart: 5);
      await open(tester, Exercise.find, s);
      expect(find.textContaining('Wo liegt'), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        await tester.tap(find.text('Auflösen'));
        await tester.pump();
        await tester.tap(find.text('Weiter'));
        await tester.pump();
      }
      expect(find.text('0 von 10 auf Anhieb richtig'), findsOneWidget);
      expect(find.textContaining('Noch unsicher'), findsOneWidget);
      await tester.tap(find.text('Nochmals'));
      await tester.pump();
      expect(find.text('1 von 10'), findsOneWidget);
    });

    testWidgets('Tonleiter erkennen: falsche Antwort erklärt den Unterschied', (tester) async {
      for (final size in const [Size(1280, 800), Size(780, 360)]) {
        final s = ProvaSettings(practiceHear: false);
        final q = peek(Exercise.name, s) as NameQuestion;
        final (state, _) = await open(tester, Exercise.name, s, size: size);
        final wrong = q.options.firstWhere((o) => o.id != q.scale.type.id);
        await tester.tap(find.text(wrong.shortName));
        await tester.pump();
        expect(find.textContaining('Es war ${q.scale.type.shortName}. Anders als ${wrong.shortName}:'), findsOneWidget);
        expect(state.progress.boxOf(PracticeProgress.nameKey(q.scale.type, hear: false)), 0);
        await tester.tap(find.text('Weiter'));
        await tester.pump();
        expect(find.text('2 von 10'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Vom Hauptbildschirm zum Üben, am Computer und auf dem Handy', (tester) async {
      for (final size in const [Size(1280, 800), Size(780, 360), Size(900, 600), Size(640, 340)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final state = ProvaState.memory(ProvaSettings(sound: false));
        await tester.pumpWidget(ProvaApp(state: state));
        await tester.tap(find.text('Üben'));
        await tester.pumpAndSettle();
        expect(find.text('Lücken füllen'), findsOneWidget);
        await tester.tap(find.text('Durch alle Tonarten'));
        await tester.pumpAndSettle();
        expect(state.settings.practiceAllKeys, isTrue);
        await tester.tap(find.text('Starten').first);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('1 von 12'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
