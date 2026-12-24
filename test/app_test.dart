import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/app/window_buttons.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/patterns.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/main.dart';

/// Antippen über die Fläche um einen Text (der Text selbst nimmt keine Berührung an).
Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.ancestor(of: find.text(text).last, matching: find.byType(InkWell)).first);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => L10n.language.value = AppLanguage.de);

  Future<ProvaState> start(WidgetTester tester, {Size size = const Size(1280, 800), ProvaSettings? settings}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = ProvaState.memory(settings ?? ProvaSettings());
    await tester.pumpWidget(ProvaApp(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  testWidgets('Startet mit G-Superlokrisch', (tester) async {
    await start(tester);
    expect(find.text('Superlokrisch'), findsOneWidget);
    expect(find.text('7. Modus von As-Melodisch-Moll. Passt zu G7alt.'), findsOneWidget);
    expect(find.text('Ces'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tonleiter und Grundton wählen', (tester) async {
    final state = await start(tester);
    await tapText(tester, 'Superlokrisch');
    expect(find.text('Tonleiter wählen'), findsOneWidget);
    await tapText(tester, 'Dorisch');
    expect(state.settings.scaleId, 'dorian');

    await tester.tap(find.text('G').first);
    await tester.pumpAndSettle();
    expect(find.text('Grundton wählen'), findsOneWidget);
    await tapText(tester, 'Es');
    expect(state.settings.root, const Note(Letter.e, -1));
    expect(find.text('Es'), findsWidgets);
    expect(find.text('2. Modus von Des-Dur. Passt zu Esm7.'), findsOneWidget);
  });

  testWidgets('Tastenkürzel', (tester) async {
    final state = await start(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(state.settings.root, const Note(Letter.d));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(state.settings.positionStart, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    expect(find.text('Intervalle'), findsWidgets);
  });

  testWidgets('Handy quer: alles passt ohne Überlauf', (tester) async {
    await start(tester, size: const Size(780, 360));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kleine Handys und Fenster: lange Namen, beide Sprachen', (tester) async {
    for (final (size, buttons) in const [
      (Size(640, 340), false),
      (Size(760, 480), true),
      (Size(780, 540), true),
      (Size(1100, 640), true),
    ]) {
      debugWindowButtons = buttons;
      addTearDown(() => debugWindowButtons = null);
      for (final lang in AppLanguage.values) {
        for (final panel in BottomPanel.values) {
          await start(
            tester,
            size: size,
            settings: ProvaSettings(
              root: const Note(Letter.g, 1),
              scaleId: 'lydian_augmented',
              panel: panel,
              language: lang,
              labels: LabelMode.intervals,
            ),
          );
          L10n.language.value = lang;
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size ${lang.name} ${panel.name}');
        }
      }
    }
  });

  testWidgets('Vergleichen und Akkorde', (tester) async {
    final state = await start(tester);
    await tester.tap(find.text('Vergleichen'));
    await tester.pumpAndSettle();
    expect(state.settings.panel, BottomPanel.compare);
    expect(find.text('Anders als G-Lokrisch: ♭4 statt 4. Sonst gleich.'), findsOneWidget);
    expect(find.text('♭4 statt 4', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Akkorde'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Gm7♭5');
    expect(find.text('Gm7♭5: G, B, Des, F'), findsOneWidget);
    await tapText(tester, 'Dreiklänge');
    expect(state.settings.chordSize, 3);
    expect(find.text('G°'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Lage wählen: 3 Töne pro Saite und CAGED', (tester) async {
    final state = await start(tester);
    await tapText(tester, 'Ganzes Griffbrett');
    await tester.tap(find.text('3 Töne pro Saite'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Muster 2');
    expect(state.settings.positionKind, PatternKind.perString);
    expect(find.text('Muster 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Muster 3'), findsOneWidget);

    await tapText(tester, 'Muster 3');
    await tester.tap(find.text('CAGED'));
    await tester.pumpAndSettle();
    await tapText(tester, 'E-Form');
    expect(state.settings.pattern!.name, 'E-Form');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Handy quer: Vergleich und Akkorde passen', (tester) async {
    for (final panel in BottomPanel.values) {
      await start(
        tester,
        size: const Size(780, 360),
        settings: ProvaSettings(panel: panel, positionKind: PatternKind.perString, patternId: 0),
      );
      expect(tester.takeException(), isNull, reason: panel.name);
    }
    await start(
      tester,
      size: const Size(780, 360),
      settings: ProvaSettings(panel: BottomPanel.chords, positionKind: PatternKind.perString, patternId: 0),
    );
    await tester.tap(find.text('Akkorde'));
    await tester.pumpAndSettle();
    expect(find.text('Dreiklänge zeigen'), findsOneWidget);
    await tester.tap(find.text('Mit G-Lokrisch vergleichen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('statt 4', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
