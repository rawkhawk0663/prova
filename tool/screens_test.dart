// Bildschirmfotos für die Sichtprüfung und die Beschreibung (README).
// Aufruf: flutter test tool/screens_test.dart --dart-define=SHOTS=<ordner>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/patterns.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/features/settings/settings_screen.dart';
import 'package:prova/main.dart';

const _out = String.fromEnvironment('SHOTS', defaultValue: 'build/screens');

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }

  await family('Sora', ['Sora-SemiBold.ttf', 'Sora-Bold.ttf']);
  await family('Plex', [
    'IBMPlexSans-Light.ttf',
    'IBMPlexSans-Regular.ttf',
    'IBMPlexSans-Medium.ttf',
    'IBMPlexSans-SemiBold.ttf',
  ]);
  await family('ProvaSigns', ['ProvaSigns.otf']);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await loader.load();
  }
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  ProvaSettings settings, {
  Size size = const Size(1280, 800),
  Widget? home,
  Future<void> Function()? after,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  final state = ProvaState.memory(settings);
  await tester.pumpWidget(ProvaApp(state: state, home: home));
  // Bilder (Logo) laden, bevor fotografiert wird.
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pumpAndSettle();
  if (after != null) {
    await after();
    await tester.pumpAndSettle();
  }
  await tester.runAsync(() async {
    final ui.Image img = await captureImage(find.byType(MaterialApp).evaluate().first);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await Directory(_out).create(recursive: true);
    await File('$_out/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
  await tester.pumpWidget(const SizedBox());
  tester.view.reset();
}

void main() {
  setUpAll(_loadFonts);
  setUp(() => L10n.language.value = AppLanguage.de);

  testWidgets('Bildschirmfotos', (tester) async {
    await _shot(tester, 'dunkel', ProvaSettings());
    await _shot(
      tester,
      'hell_intervalle_lage',
      ProvaSettings(themeMode: ThemeMode.light, labels: LabelMode.intervals, positionStart: 5),
    );
    await _shot(tester, 'handy', ProvaSettings(), size: const Size(800, 370));
    await _shot(
      tester,
      'handy_hell_dur',
      ProvaSettings(
        themeMode: ThemeMode.light,
        root: const Note(Letter.a),
        scaleId: 'minor_pentatonic',
        positionStart: 5,
      ),
      size: const Size(780, 360),
    );
    await _shot(
      tester,
      'links_kapo',
      ProvaSettings(
        leftHanded: true,
        capo: 3,
        frets: 22,
        scaleId: 'ionian',
        root: const Note(Letter.g, 1),
        naming: NoteNaming.international,
      ),
    );
    await _shot(
      tester,
      'grundton',
      ProvaSettings(),
      after: () => tester.tap(find.ancestor(of: find.text('Grundton'), matching: find.byType(InkWell)).first),
    );
    await _shot(
      tester,
      'tonleiter',
      ProvaSettings(),
      after: () => tester.tap(find.ancestor(of: find.text('Superlokrisch'), matching: find.byType(InkWell)).first),
    );
    await _shot(
      tester,
      'lage_handy',
      ProvaSettings(),
      size: const Size(800, 370),
      after: () => tester.tap(find.ancestor(of: find.text('Lage'), matching: find.byType(InkWell)).first),
    );
    await _shot(tester, 'einstellungen', ProvaSettings(tuningId: 'custom'), home: const SettingsScreen());
    // Paket 2: Muster, Vergleich, Akkorde
    await _shot(tester, 'vergleich', ProvaSettings(panel: BottomPanel.compare));
    await _shot(
      tester,
      'akkorde',
      ProvaSettings(panel: BottomPanel.chords),
      after: () => tester.tap(find.ancestor(of: find.text('Gm7♭5'), matching: find.byType(InkWell)).first),
    );
    await _shot(
      tester,
      'muster_3nps',
      ProvaSettings(root: const Note(Letter.g), scaleId: 'ionian', positionKind: PatternKind.perString, patternId: 0),
    );
    await _shot(
      tester,
      'caged_hell',
      ProvaSettings(
        themeMode: ThemeMode.light,
        root: const Note(Letter.a),
        scaleId: 'minor_pentatonic',
        positionKind: PatternKind.caged,
        patternId: 3,
        labels: LabelMode.intervals,
      ),
    );
    await _shot(
      tester,
      'handy_vergleich',
      ProvaSettings(panel: BottomPanel.compare, positionKind: PatternKind.perString, patternId: 0),
      size: const Size(800, 370),
    );
    await _shot(
      tester,
      'handy_akkorde',
      ProvaSettings(panel: BottomPanel.chords, chordSize: 3),
      size: const Size(780, 360),
      after: () => tester.tap(find.textContaining('G°', findRichText: true).first),
    );
    await _shot(
      tester,
      'lage_wahl',
      ProvaSettings(positionKind: PatternKind.perString, patternId: 1),
      after: () => tester.tap(find.ancestor(of: find.text('Lage'), matching: find.byType(InkWell)).first),
    );
    await _shot(
      tester,
      'handy_menue',
      ProvaSettings(panel: BottomPanel.compare),
      size: const Size(800, 370),
      after: () => tester.tap(find.text('Vergleichen')),
    );
  });
}
