import 'package:flutter_test/flutter_test.dart';
import 'package:prova/app/l10n.dart';
import 'package:prova/core/music/guitar.dart';
import 'package:prova/core/music/hand_position.dart';
import 'package:prova/core/music/names.dart';
import 'package:prova/core/music/note.dart';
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
}
