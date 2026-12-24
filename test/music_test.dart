import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/music/chords.dart';
import 'package:prova/core/music/compare.dart';
import 'package:prova/core/music/guitar.dart';
import 'package:prova/core/music/hand_position.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
import 'package:prova/core/music/patterns.dart';
import 'package:prova/core/music/scales.dart';
import 'package:prova/core/prova_state.dart';
import 'package:prova/core/settings.dart';
import 'package:prova/features/explore/scale_text.dart';

/// Alle Grundtöne, die man in Prova wählen kann (wie auf der Klaviatur).
const roots = [
  Note(Letter.c),
  Note(Letter.c, 1),
  Note(Letter.d, -1),
  Note(Letter.d),
  Note(Letter.d, 1),
  Note(Letter.e, -1),
  Note(Letter.e),
  Note(Letter.f),
  Note(Letter.f, 1),
  Note(Letter.g, -1),
  Note(Letter.g),
  Note(Letter.g, 1),
  Note(Letter.a, -1),
  Note(Letter.a),
  Note(Letter.a, 1),
  Note(Letter.b, -1),
  Note(Letter.b),
];

String names(Scale s, [NoteNaming n = NoteNaming.german]) => s.notes.map((x) => noteName(x, n)).join(' ');

Scale scale(String root, String id) => Scale(Note.tryParse(root)!, Scales.byId(id));

void main() {
  setUp(() => L10n.language.value = AppLanguage.de);

  group('Schreibweise', () {
    test('G-Superlokrisch hat Ces, nicht H', () {
      expect(names(scale('G', 'altered')), 'G As B Ces Des Es F');
      expect(names(scale('G', 'altered'), NoteNaming.international), 'G A♭ B♭ C♭ D♭ E♭ F');
      expect(Scales.byId('altered').formulaLabel, '1 ♭2 ♭3 ♭4 ♭5 ♭6 ♭7');
    });

    test('Dur-Tonleitern', () {
      expect(names(scale('D', 'ionian')), 'D E Fis G A H Cis');
      expect(names(scale('F', 'ionian')), 'F G A B C D E');
      expect(names(scale('F#', 'ionian')), 'Fis Gis Ais H Cis Dis Eis');
      expect(names(scale('Gb', 'ionian')), 'Ges As B Ces Des Es F');
      expect(names(scale('Eb', 'aeolian')), 'Es F Ges As B Ces Des');
    });

    test('Doppelte Vorzeichen, wo sie hingehören', () {
      expect(names(scale('C', 'ultralocrian')), 'C Des Es Fes Ges As Heses');
      expect(names(scale('C', 'ultralocrian'), NoteNaming.international), 'C D♭ E♭ F♭ G♭ A♭ B𝄫');
      expect(names(scale('G#', 'ionian')), 'Gis Ais His Cis Dis Eis Fisis');
    });

    test('Jede siebentönige Tonleiter nutzt in jeder Tonart jeden Stammton genau einmal', () {
      for (final t in Scales.all.where((t) => t.length == 7)) {
        for (final r in roots) {
          final s = Scale(r, t);
          expect(s.notes.map((n) => n.letter).toSet().length, 7, reason: '${r.key} ${t.id}');
          for (var i = 0; i < 7; i++) {
            expect(s.notes[i].pitchClass, (r.pitchClass + s.intervals[i].semitones) % 12, reason: '${r.key} ${t.id}');
          }
        }
      }
    });

    test('Keine Tonleiter hat zweimal denselben Klang, Intervalle steigen', () {
      for (final t in Scales.all) {
        final iv = t.intervals;
        expect(iv.first.semitones, 0, reason: t.id);
        for (var i = 1; i < iv.length; i++) {
          expect(iv[i].semitones, greaterThan(iv[i - 1].semitones), reason: t.id);
        }
        for (final r in roots) {
          final s = Scale(r, t);
          expect(s.notes.map((n) => n.pitchClass).toSet().length, t.length, reason: '${r.key} ${t.id}');
          for (var i = 0; i < s.notes.length; i++) {
            expect(s.indexOf(s.notes[i].pitchClass), i);
          }
        }
      }
    });

    test('Schlüssel und Namen', () {
      for (final r in roots) {
        expect(Note.tryParse(r.key), r);
      }
      expect(Note.tryParse('Cbb'), const Note(Letter.c, -2));
      expect(Note.tryParse('X'), isNull);
      expect(noteName(const Note(Letter.b, -1), NoteNaming.german), 'B');
      expect(noteName(const Note(Letter.b), NoteNaming.german), 'H');
      expect(noteName(const Note(Letter.a, -1), NoteNaming.german), 'As');
      expect(noteName(const Note(Letter.e, -1), NoteNaming.german), 'Es');
      expect(noteName(const Note(Letter.b, -2), NoteNaming.german), 'Heses');
      expect(noteName(const Note(Letter.f, 2), NoteNaming.german), 'Fisis');
      expect(const Note(Letter.c, 1).enharmonic, const Note(Letter.d, -1));
      expect(const Note(Letter.b, -1).enharmonic, const Note(Letter.a, 1));
    });

    test('Leichter lesbare Schreibweise wird vorgeschlagen', () {
      expect(scale('G#', 'ionian').simplerRoot, const Note(Letter.a, -1));
      expect(scale('Ab', 'ionian').simplerRoot, isNull);
      expect(scale('G', 'altered').simplerRoot, isNull);
    });
  });

  group('Herkunft der Modi', () {
    test('G-Superlokrisch ist der 7. Modus von As-Melodisch-Moll', () {
      final s = scale('G', 'altered');
      expect(s.parent!.root, const Note(Letter.a, -1));
      expect(s.parent!.type.id, 'melodic_minor');
      expect(ScaleText.full(s, NoteNaming.german), 'G-Superlokrisch');
      expect(ScaleText.origin(s, NoteNaming.german), '7. Modus von As-Melodisch-Moll');
      L10n.language.value = AppLanguage.en;
      expect(ScaleText.origin(s, NoteNaming.international), '7th mode of A♭ melodic minor');
      expect(ScaleText.full(scale('D', 'dorian'), NoteNaming.international), 'D Dorian');
    });

    test('Jeder Modus hat dieselben Töne wie seine Herkunft', () {
      for (final t in Scales.all.where((t) => t.parentId != null && t.mode! > 1)) {
        for (final r in roots) {
          final s = Scale(r, t);
          final p = s.parent!;
          // Die Herkunft, ab dem Modus gelesen, ergibt genau unsere Tonleiter.
          final rotated = [...p.notes.skip(t.mode! - 1), ...p.notes.take(t.mode! - 1)];
          expect(rotated, s.notes, reason: '${r.key} ${t.id}');
        }
      }
    });
  });

  group('Gitarre', () {
    test('Standardstimmung und Kapodaster', () {
      const g = Guitar(capo: 2, frets: 15);
      expect(g.midiAt(const FretPosition(6, 0)), 40);
      expect(g.midiAt(const FretPosition(1, 12)), 76);
      expect(g.playable(const FretPosition(3, 1)), isFalse);
      expect(g.playable(const FretPosition(3, 2)), isTrue);
      expect(g.positionsOfMidi(47), [const FretPosition(5, 2), const FretPosition(6, 7)]);
      // A auf der leeren A-Saite liegt hinter dem Kapodaster: nur noch im 5. Bund der E-Saite.
      expect(g.positionsOfMidi(45), [const FretPosition(6, 5)]);
      expect(g.lowestMidi, 42);
    });

    test('Stimmungen', () {
      expect(Tuning.byId('open_d').label(NoteNaming.german), 'D A D Fis A D');
      expect(Tuning.byId('half_down').label(NoteNaming.german), 'Es As Des Ges B Es');
      expect(Tuning.byId('dadgad').label(NoteNaming.international), 'D A D G A D');
      final custom = Tuning.custom([0, 0, 0, 0, 0, -2]);
      expect(custom.strings[5].midi, 38);
      expect(Tuning.byId('gibt_es_nicht').id, 'standard');
    });

    test('Lagen', () {
      const g = Guitar(frets: 15);
      expect(HandPosition.first(g), 1);
      expect(HandPosition.lastStart(g), 12);
      expect(const HandPosition(1).contains(0), isTrue);
      expect(const HandPosition(5).contains(0), isFalse);
      expect(const HandPosition(5).contains(8), isTrue);
      expect(const HandPosition(5).contains(9), isFalse);
      expect(const HandPosition(3).contains(2, capo: 2), isTrue);
      expect(HandPosition.clampTo(20, g).start, 12);
      expect(const HandPosition(5).detail(), 'Bund 5 bis 8');
      expect(const HandPosition(1).detail(), 'Bund 0 bis 4');
    });
  });

  group('Einstellungen', () {
    test('Speichern und Laden', () {
      final s = ProvaSettings(
        root: const Note(Letter.e, -1),
        scaleId: 'dorian',
        positionStart: 5,
        tuningId: 'custom',
        customOffsets: [0, 0, 0, 0, 0, -2],
        capo: 3,
        frets: 22,
        leftHanded: true,
      );
      final back = ProvaSettings.fromJson(s.toJson());
      expect(back.root, s.root);
      expect(back.scaleId, 'dorian');
      expect(back.positionStart, 5);
      expect(back.tuning.strings[5].midi, 38);
      expect(back.capo, 3);
      expect(back.frets, 22);
      expect(back.leftHanded, isTrue);
    });

    test('Unsinnige Werte fallen auf Standard zurück', () {
      final s = ProvaSettings.fromJson({'root': 'Q', 'scale': 'nichts', 'frets': 7, 'capo': 40});
      expect(s.root, const Note(Letter.g));
      expect(s.scaleId, 'altered');
      expect(s.frets, 15);
      expect(s.capo, Guitar.maxCapo);
    });

    test('Lage wechseln mit den Pfeiltasten', () {
      final state = ProvaState.memory(ProvaSettings(frets: 12));
      state.stepPosition(-1);
      expect(state.settings.positionStart, isNull);
      state.stepPosition(1);
      expect(state.settings.positionStart, 1);
      for (var i = 0; i < 20; i++) {
        state.stepPosition(1);
      }
      expect(state.settings.positionStart, 9);
      state.update((s) => s.capo = 9);
      // Mit Kapodaster im 9. Bund passt keine ganze Lage mehr: die erste mögliche.
      expect(state.settings.positionStart, 10);
      state.dispose();
    });
  });

  group('Muster', () {
    const g = Guitar();
    Set<String> cells(BoardPattern p) => {for (final c in p.cells!) '${c.string}/${c.fret}'};

    test('G-Dur, 3 Töne pro Saite, Muster 1', () {
      final all = Patterns.perString(Scale(const Note(Letter.g), Scales.byId('ionian')), g);
      expect(all.length, 7);
      final p1 = all.first;
      expect(p1.id, 0);
      expect(cells(p1), {
        '6/3', '6/5', '6/7', //
        '5/3', '5/5', '5/7',
        '4/4', '4/5', '4/7',
        '3/4', '3/5', '3/7',
        '2/5', '2/7', '2/8',
        '1/5', '1/7', '1/8',
      });
      expect((p1.from, p1.to), (3, 8));
    });

    test('A-Moll-Pentatonik: zwei Töne pro Saite, Box 1 ab dem 5. Bund', () {
      final s = Scale(const Note(Letter.a), Scales.byId('minor_pentatonic'));
      expect(Patterns.notesPerString(s), 2);
      final all = Patterns.perString(s, g);
      expect(all.length, 5);
      expect(cells(all.first), {'6/5', '6/8', '5/5', '5/7', '4/5', '4/7', '3/5', '3/7', '2/5', '2/8', '1/5', '1/8'});
    });

    test('Jedes Muster hat jeden Ton am richtigen Ort und passt aufs Griffbrett', () {
      for (final t in Scales.all) {
        final s = Scale(const Note(Letter.e), t);
        for (final p in Patterns.perString(s, g)) {
          for (final c in p.cells!) {
            expect(s.contains(g.pitchClassAt(c)), isTrue, reason: '${t.id} ${p.name}');
            expect(g.playable(c), isTrue);
          }
          expect(p.cells!.length, 6 * Patterns.notesPerString(s));
        }
      }
    });

    test('CAGED in G: G-, E-, D-, C- und A-Form der Reihe nach', () {
      final all = Patterns.caged(Scale(const Note(Letter.g), Scales.byId('ionian')), g);
      expect([for (final p in all) Patterns.cagedNames[p.id]], ['G', 'E', 'D', 'C', 'A']);
      expect([for (final p in all) (p.from, p.to)], [(0, 3), (2, 5), (4, 8), (7, 10), (9, 12)]);
    });

    test('CAGED in Moll: E-Form von A-Moll im 5. bis 8. Bund, A-Form am Sattel', () {
      final s = Scale(const Note(Letter.a), Scales.byId('minor_pentatonic'));
      final all = Patterns.caged(s, g);
      expect(all.firstWhere((p) => p.id == 3).from, 5);
      expect(all.firstWhere((p) => p.id == 3).to, 8);
      expect(all.firstWhere((p) => p.id == 1).from, 0);
      // Superlokrisch hat die grosse Terz (♭4): die Formen von Dur.
      final alt = Patterns.caged(Scale(const Note(Letter.g), Scales.byId('altered')), g);
      expect(alt.firstWhere((p) => p.id == 3).from, 2);
    });

    test('CAGED mit Kapodaster und einen Halbton tiefer', () {
      final s = Scale(const Note(Letter.g), Scales.byId('ionian'));
      final capo = Patterns.caged(s, const Guitar(capo: 2));
      // Ein G liegt mit Kapodaster am selben Ort: Die E-Form bleibt im 2. bis 5. Bund.
      expect(capo.any((p) => p.id == 3 && (p.from, p.to) == (2, 5)), isTrue);
      expect(capo.every((p) => p.from >= 2), isTrue);
      final down = Patterns.caged(s, Guitar(tuning: Tuning.byId('half_down')));
      expect(down.any((p) => p.id == 3 && (p.from, p.to) == (3, 6)), isTrue);
      expect(Patterns.caged(s, Guitar(tuning: Tuning.byId('dadgad'))), isEmpty);
    });

    test('Pfeiltasten gehen durch die Muster', () {
      final state = ProvaState.memory(ProvaSettings(root: const Note(Letter.g), scaleId: 'ionian'));
      state.setPattern(PatternKind.caged, null);
      state.stepPosition(1);
      expect(state.settings.pattern!.name, 'G-Form');
      state.stepPosition(1);
      expect(state.settings.pattern!.name, 'E-Form');
      state.stepPosition(-1);
      state.stepPosition(-1);
      expect(state.settings.pattern, isNull);
      // Wechsel zur Pentatonik: Muster 7 gibt es dort nicht mehr.
      state.setPattern(PatternKind.perString, 6);
      state.setScale('minor_pentatonic');
      expect(state.settings.pattern!.id, 0);
      state.dispose();
    });

    test('Einstellungen merken Art, Muster, Ansicht und Vergleich', () {
      final s = ProvaSettings(
        positionKind: PatternKind.caged,
        patternId: 3,
        panel: BottomPanel.compare,
        compareId: 'locrian',
        chordSize: 3,
      );
      final back = ProvaSettings.fromJson(s.toJson());
      expect(back.positionKind, PatternKind.caged);
      expect(back.patternId, 3);
      expect(back.panel, BottomPanel.compare);
      expect(back.compareId, 'locrian');
      expect(back.chordSize, 3);
      final old = ProvaSettings.fromJson({'position': 5});
      expect(old.positionKind, PatternKind.frets);
      expect(old.pattern!.name, '5. Lage');
    });
  });

  group('Akkorde', () {
    test('C-Dur: Drei- und Vierklänge', () {
      final c = Scale(const Note(Letter.c), Scales.byId('ionian'));
      expect(ScaleChords.of(c, 3).map((x) => x.symbol(NoteNaming.international)), [
        'C',
        'Dm',
        'Em',
        'F',
        'G',
        'Am',
        'B°',
      ]);
      expect(ScaleChords.of(c, 4).map((x) => x.symbol(NoteNaming.german)), [
        'Cmaj7',
        'Dm7',
        'Em7',
        'Fmaj7',
        'G7',
        'Am7',
        'Hm7♭5',
      ]);
      expect(ScaleChords.of(c, 3).map((x) => x.roman(c)), ['I', 'ii', 'iii', 'IV', 'V', 'vi', 'vii']);
    });

    test('Jeder Vierklang aus Dur, Moll und ihren Modi hat einen Namen', () {
      for (final t in Scales.all) {
        final s = Scale(const Note(Letter.c), t);
        if (!ScaleChords.available(s)) continue;
        if (t.family == ScaleFamily.more) continue;
        for (final ch in ScaleChords.of(s, 4)) {
          expect(ch.suffix, isNotNull, reason: '${t.id} Stufe ${ch.degree + 1}: ${ch.semitones}');
        }
      }
    });

    test('Superlokrisch: passt zu G7alt, Stufenakkorde mit Schreibweise', () {
      final s = Scale(const Note(Letter.g), Scales.byId('altered'));
      expect(ScaleChords.fitText(s, NoteNaming.german), 'passt zu G7alt');
      final chords = ScaleChords.of(s, 4);
      expect(chords.first.symbol(NoteNaming.german), 'Gm7♭5');
      expect(chords[1].symbol(NoteNaming.german), 'Asm(maj7)');
      expect(ScaleChords.available(Scale(const Note(Letter.a), Scales.byId('minor_pentatonic'))), isFalse);
    });
  });

  group('Vergleich', () {
    test('Superlokrisch gegen Lokrisch: nur die Quarte', () {
      expect(ScaleComparison.suggestions(Scales.byId('altered')).first.id, 'locrian');
      final g = const Note(Letter.g);
      final c = ScaleComparison(Scale(g, Scales.byId('altered')), Scale(g, Scales.byId('locrian')));
      expect(c.changed, [3]);
      expect(c.missing, [3]);
      expect(c.insteadLabel(3), 'statt 4');
      expect(c.summary(), '♭4 statt 4');
    });

    test('Dorisch gegen Moll, Pentatonik gegen Moll', () {
      final a = const Note(Letter.a);
      expect(ScaleComparison.suggestions(Scales.byId('dorian')).first.id, 'aeolian');
      final c = ScaleComparison(Scale(a, Scales.byId('dorian')), Scale(a, Scales.byId('aeolian')));
      expect(c.summary(), '6 statt ♭6');
      final p = ScaleComparison(Scale(a, Scales.byId('minor_pentatonic')), Scale(a, Scales.byId('aeolian')));
      expect(p.changed, isEmpty);
      expect(p.summary(), 'ohne 2, ohne ♭6');
    });

    test('Vorschlag ist nie die Tonleiter selbst', () {
      for (final t in Scales.all) {
        expect(ScaleComparison.suggestions(t).map((x) => x.id), isNot(contains(t.id)));
      }
      expect(ProvaSettings(scaleId: 'locrian', compareId: 'locrian').compareType.id, isNot('locrian'));
    });
  });
}
