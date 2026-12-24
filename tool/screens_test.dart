// Bildschirmfotos für die Sichtprüfung und die Beschreibung (README).
// Aufruf: flutter test tool/screens_test.dart --dart-define=SHOTS=<ordner>
import 'dart:io';
import 'dart:math' show Random;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/patterns.dart';
import 'package:prova/app/window_buttons.dart';
import 'package:prova/core/audio/ear.dart';
import 'package:prova/core/band/band_player.dart';
import 'package:prova/core/music/guitar.dart';
import 'package:prova/core/music/scales.dart';
import 'package:prova/core/practice/play_run.dart';
import 'package:prova/core/practice/progress.dart';
import 'package:prova/core/practice/round.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/features/listen/tuner_screen.dart';
import 'package:prova/features/practice/play_screen.dart';
import 'package:prova/features/practice/practice_home.dart';
import 'package:prova/features/practice/practice_screen.dart';
import 'package:prova/features/settings/settings_screen.dart';
import 'package:prova/main.dart';
import 'package:prova/widgets/fretboard.dart';

import '../test/band_fakes.dart';
import '../test/listen_fakes.dart';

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
  PracticeProgress? progress,
  bool settle = true,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  debugWindowButtons = size.height > 520;
  final state = ProvaState.memory(settings, progress);
  await tester.pumpWidget(ProvaApp(state: state, home: home));
  // Bilder (Logo) laden, bevor fotografiert wird.
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  // Übungen gehen von selbst weiter: dort nur kurz warten.
  Future<void> wait() async {
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  await wait();
  if (after != null) {
    await after();
    await wait();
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
    await _shot(tester, 'gross', ProvaSettings(positionStart: 5), size: const Size(1920, 1040));
    await _shot(tester, 'klein', ProvaSettings(panel: BottomPanel.compare), size: const Size(900, 600));
    await _shot(tester, 'hell', ProvaSettings(themeMode: ThemeMode.light, panel: BottomPanel.compare));
    await _shot(
      tester,
      'chromatisch',
      ProvaSettings(scaleId: 'chromatic', root: const Note(Letter.f, -1), panel: BottomPanel.notes, frets: 24),
    );
    await _shot(tester, 'handy_24', ProvaSettings(frets: 24), size: const Size(780, 360));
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
    await _shot(tester, 'grundton', ProvaSettings(), after: () => tester.tap(find.text('G').first));
    await _shot(tester, 'tonleiter', ProvaSettings(), after: () => tester.tap(find.text('Superlokrisch')));
    await _shot(
      tester,
      'lage_handy',
      ProvaSettings(),
      size: const Size(800, 370),
      after: () => tester.tap(find.text('Ganzes Griffbrett')),
    );
    await _shot(tester, 'einstellungen', ProvaSettings(tuningId: 'custom'), home: const SettingsScreen());
    // Paket 2: Muster, Vergleich, Akkorde
    await _shot(tester, 'vergleich', ProvaSettings(panel: BottomPanel.compare));
    await _shot(
      tester,
      'akkorde',
      ProvaSettings(panel: BottomPanel.chords),
      after: () => tester.tap(find.text('Gm7♭5')),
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
      after: () => tester.tap(find.text('G°')),
    );
    await _shot(
      tester,
      'lage_wahl',
      ProvaSettings(positionKind: PatternKind.perString, patternId: 1),
      after: () => tester.tap(find.text('Muster 2')),
    );
    await _shot(
      tester,
      'handy_menue',
      ProvaSettings(panel: BottomPanel.compare),
      size: const Size(800, 370),
      after: () => tester.tap(find.text('Vergleichen')),
    );
  });
  // Paket 3: Üben
  testWidgets('Bildschirmfotos: Üben', (tester) async {
    // Ein paar Tage geübt: die unteren Lagen sitzen, weiter oben wird es dünner.
    PracticeProgress practised() {
      final p = PracticeProgress();
      final random = Random(4);
      final g = const Guitar();
      for (final t in ['altered', 'ionian', 'dorian', 'minor_pentatonic']) {
        final type = Scales.byId(t);
        for (final pos in Patterns.frets(g)) {
          for (final e in ['gaps', 'find']) {
            for (var i = 0; i < type.length; i++) {
              for (var k = 0; k < 7 - pos.id && k < 5; k++) {
                p.record(PracticeProgress.stepKey(e, type, pos, i), correct: random.nextDouble() < 0.86);
              }
            }
          }
        }
        for (var k = 0; k < 3; k++) {
          p.record(PracticeProgress.nameKey(type, hear: true), correct: true);
        }
      }
      return p;
    }

    PracticeRound round(Exercise e, ProvaSettings s) => PracticeRound(e, s, PracticeProgress(), random: Random(12));

    Future<void> tapCell(FretPosition p) async {
      final board = find.byType(Fretboard);
      final geo = BoardGeometry(tester.getSize(board), frets: tester.widget<Fretboard>(board).guitar.frets);
      await tester.tapAt(tester.getTopLeft(board) + geo.centerOf(p));
      await tester.pump(const Duration(milliseconds: 100));
    }

    for (final (suffix, size, mode) in [
      ('', const Size(1280, 800), ThemeMode.dark),
      ('_handy', const Size(780, 360), ThemeMode.dark),
      ('_hell', const Size(1280, 800), ThemeMode.light),
    ]) {
      ProvaSettings s({bool hear = false, int? position = 5}) =>
          ProvaSettings(positionStart: position, practiceHear: hear, themeMode: mode, sound: false);
      await _shot(
        tester,
        'ueben$suffix',
        s()..sound = true,
        home: const PracticeHome(),
        size: size,
        progress: practised(),
      );
      final a = s();
      final gaps = (round(Exercise.gaps, a).question(0) as GapQuestion).hidden.toList();
      await _shot(
        tester,
        'luecken$suffix',
        a,
        size: size,
        home: PracticeScreen(exercise: Exercise.gaps, round: round(Exercise.gaps, a)),
        settle: false,
        after: () async {
          await tapCell(gaps[0]);
          await tapCell(gaps[1]);
          await tapCell(const FretPosition(3, 5));
        },
      );
      final b = s();
      await _shot(
        tester,
        'finden$suffix',
        b,
        size: size,
        home: PracticeScreen(exercise: Exercise.find, round: round(Exercise.find, b)),
        settle: false,
        after: () async => tapCell((round(Exercise.find, b).question(0) as FindQuestion).targets.first),
      );
      await _shot(
        tester,
        'finden_loesung$suffix',
        b,
        size: size,
        home: PracticeScreen(exercise: Exercise.find, round: round(Exercise.find, b)),
        settle: false,
        after: () => tester.tap(find.text('Auflösen')),
      );
      final c = s(position: null);
      final name = round(Exercise.name, c).question(0) as NameQuestion;
      await _shot(
        tester,
        'erkennen$suffix',
        c,
        size: size,
        home: PracticeScreen(exercise: Exercise.name, round: round(Exercise.name, c)),
        settle: false,
      );
      await _shot(
        tester,
        'erkennen_falsch$suffix',
        c,
        size: size,
        home: PracticeScreen(exercise: Exercise.name, round: round(Exercise.name, c)),
        settle: false,
        after: () => tester.tap(find.text(name.options.firstWhere((o) => o.id != name.scale.type.id).shortName)),
      );
      await _shot(
        tester,
        'schluss$suffix',
        b,
        size: size,
        home: PracticeScreen(exercise: Exercise.find, round: round(Exercise.find, b)),
        settle: false,
        after: () async {
          for (var i = 0; i < 10; i++) {
            await tester.tap(find.text('Auflösen'));
            await tester.pump();
            await tester.tap(find.text('Weiter'));
            await tester.pump();
          }
        },
      );
    }
  });

  // Paket 4: Band
  testWidgets('Bildschirmfotos: Band', (tester) async {
    for (final (suffix, size, mode) in [
      ('', const Size(1280, 800), ThemeMode.dark),
      ('_handy', const Size(780, 360), ThemeMode.dark),
      ('_hell', const Size(1280, 800), ThemeMode.light),
      ('_klein', const Size(900, 600), ThemeMode.dark),
    ]) {
      ProvaSettings s([String scale = 'altered', int? position]) =>
          ProvaSettings(scaleId: scale, panel: BottomPanel.band, themeMode: mode, positionStart: position);
      for (final (name, settings, time) in [
        ('band', s(), 0),
        ('band_g7alt', s(), 3200),
        ('band_cmaj7', s(), 6800),
        ('band_dorisch', s('dorian', 5), 4500),
        ('band_blues', s('minor_blues'), 4500),
      ]) {
        final out = FakeOutput();
        BandPlayer.instance = BandPlayer(output: out, renderer: FakeRenderer());
        await _shot(
          tester,
          '$name$suffix',
          settings,
          size: size,
          after: () async {
            if (time == 0) return;
            await BandPlayer.instance.start(BandSpec.of(settings));
            await advance(tester, out, Duration(milliseconds: time));
          },
        );
        BandPlayer.instance.stop();
        await tester.pump(const Duration(seconds: 1));
      }
      await _shot(
        tester,
        'band_einstellen$suffix',
        s()..bandRoundsPerKey = 1,
        size: size,
        after: () => tester.tap(find.byTooltip('Band einstellen').first),
      );
    }
  });

  // Paket 5: Zuhören
  testWidgets('Bildschirmfotos: Zuhören', (tester) async {
    for (final (suffix, size, mode) in [
      ('', const Size(1280, 800), ThemeMode.dark),
      ('_handy', const Size(780, 360), ThemeMode.dark),
      ('_hell', const Size(1280, 800), ThemeMode.light),
      ('_klein', const Size(900, 600), ThemeMode.dark),
      ('_mini', const Size(640, 340), ThemeMode.light),
    ]) {
      ProvaSettings s({int? position, bool heart = false}) =>
          ProvaSettings(positionStart: position, themeMode: mode, practiceByHeart: heart);
      Future<void> shot(
        String name,
        ProvaSettings settings,
        List<double> notes, {
        Widget? home,
        MicProblem? problem,
        bool listen = false,
      }) async {
        final mic = FakeMic()..problem = problem;
        Ear.instance = Ear(input: mic);
        await _shot(
          tester,
          '$name$suffix',
          settings,
          size: size,
          home: home,
          settle: false,
          after: () async {
            if (listen) {
              await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
              await tester.pump(const Duration(milliseconds: 400));
            }
            for (final n in notes) {
              await mic.play(tester, n, seconds: 0.9);
            }
          },
        );
        await tester.pump(const Duration(seconds: 6));
      }

      await shot('hoeren_an', s(), const [], listen: true);
      await shot('hoeren_richtig', s(), const [51], listen: true);
      await shot('hoeren_falsch', s(position: 3), const [48], listen: true);
      await shot('hoeren_fehler', s(), const [], listen: true, problem: MicProblem.failed);
      await shot('spielen', s(position: 3), const [43, 44, 46, 47, 49, 51], home: const PlayScreen());
      await shot('spielen_falsch', s(position: 3), const [43, 44, 46, 48], home: const PlayScreen());
      await shot('spielen_auswendig', s(heart: true), const [43, 44, 46, 47], home: const PlayScreen());
      await shot('spielen_gesperrt', s(), const [], home: const PlayScreen(), problem: MicProblem.blocked);
      final run = PlayRun.round(s(position: 3)).single;
      await shot('stimmen', s(), const [], home: const TunerScreen());
      await shot('stimmen_tief', s(), const [40, 44.75], home: const TunerScreen());
      await shot('stimmen_gut', s(), const [40, 45, 50], home: const TunerScreen());
      // Ganz am Schluss mit einem Fehler unterwegs.
      final mic = FakeMic();
      Ear.instance = Ear(input: mic);
      await _shot(
        tester,
        'spielen_ende$suffix',
        s(position: 3),
        size: size,
        home: const PlayScreen(),
        settle: false,
        after: () async {
          await mic.play(tester, run.midis[0].toDouble());
          await mic.play(tester, 45);
          for (final m in run.midis.skip(1)) {
            await mic.play(tester, m.toDouble());
          }
          await tester.pump(const Duration(seconds: 1));
        },
      );
    }
  });
}
