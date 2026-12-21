import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/music/note.dart';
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

  Future<ProvaState> start(WidgetTester tester, {Size size = const Size(1280, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = ProvaState.memory(ProvaSettings());
    await tester.pumpWidget(ProvaApp(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  testWidgets('Startet mit G-Superlokrisch', (tester) async {
    await start(tester);
    expect(find.text('Superlokrisch'), findsOneWidget);
    expect(find.text('7. Modus von As-Melodisch-Moll'), findsOneWidget);
    expect(find.text('Ces'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tonleiter und Grundton wählen', (tester) async {
    final state = await start(tester);
    await tapText(tester, 'Superlokrisch');
    expect(find.text('Tonleiter wählen'), findsOneWidget);
    await tapText(tester, 'Dorisch');
    expect(state.settings.scaleId, 'dorian');

    await tapText(tester, 'Grundton');
    await tapText(tester, 'Es');
    expect(state.settings.root, const Note(Letter.e, -1));
    expect(find.text('Es-Dorisch'), findsOneWidget);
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
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
