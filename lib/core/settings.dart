import 'package:flutter/material.dart';

import '../app/l10n.dart';
import 'band/groove.dart';
import 'band/progressions.dart';
import 'music/guitar.dart';
import 'music/compare.dart';
import 'music/names.dart';
import 'music/patterns.dart';
import 'music/note.dart';
import 'music/scales.dart';

/// Was unter dem Griffbrett steht.
enum BottomPanel {
  /// Die Töne der Tonleiter.
  notes,

  /// Vergleich mit einer anderen Tonleiter.
  compare,

  /// Die Akkorde der Tonleiter.
  chords,

  /// Die Begleitband und ihre Akkordfolge.
  band,
}

/// Alles, was Prova sich merkt. Gespeichert in `einstellungen.json`.
/// Die JSON-Schlüssel nie übersetzen oder umbenennen.
class ProvaSettings {
  ProvaSettings({
    this.root = const Note(Letter.g),
    this.scaleId = 'altered',
    this.positionStart,
    this.positionKind = PatternKind.frets,
    this.patternId,
    this.panel = BottomPanel.notes,
    this.compareId,
    this.chordSize = 4,
    this.labels = LabelMode.names,
    this.naming = NoteNaming.german,
    this.tuningId = 'standard',
    List<int>? customOffsets,
    this.capo = 0,
    this.frets = 15,
    this.leftHanded = false,
    this.lowStringOnTop = false,
    this.themeMode = ThemeMode.dark,
    this.language,
    this.sound = true,
    this.practiceAllKeys = false,
    this.practiceAskNames = false,
    this.practiceHear = true,
    this.practiceAllScales = false,
    this.practiceByHeart = false,
    this.bandStyle = BandStyle.swing,
    Map<String, int>? bandTempos,
    this.bandThree = false,
    this.bandRoundsPerKey = 0,
    Map<String, String>? bandProgressions,
    Map<Instrument, double>? bandVolumes,
    Set<Instrument>? bandMuted,
  }) : customOffsets = customOffsets ?? List.filled(6, 0),
       bandTempos = bandTempos ?? {},
       bandProgressions = bandProgressions ?? {},
       bandVolumes = bandVolumes ?? {},
       bandMuted = bandMuted ?? {};

  /// Grundton mit Schreibweise (G, As, Fis …).
  Note root;
  String scaleId;

  /// Gewählte Lage bei „Vier Bünde“ (Bund des Zeigefingers), null = ganzes
  /// Griffbrett.
  int? positionStart;

  /// Wie das Griffbrett geteilt wird: vier Bünde, Töne pro Saite oder CAGED.
  PatternKind positionKind;

  /// Gewähltes Muster bei „Töne pro Saite“ (Stufe) und CAGED (Form), null =
  /// ganzes Griffbrett.
  int? patternId;

  /// Was unter dem Griffbrett steht: Töne, Vergleich oder Akkorde.
  BottomPanel panel;

  /// Tonleiter zum Vergleichen, null = die nächstverwandte bekannte.
  String? compareId;

  /// Akkorde als Dreiklänge (3) oder Vierklänge (4).
  int chordSize;
  LabelMode labels;
  NoteNaming naming;
  String tuningId;

  /// Eigene Stimmung: Verschiebung jeder Saite gegenüber Standard (Index 0 = Saite 1).
  List<int> customOffsets;
  int capo;
  int frets;
  bool leftHanded;

  /// Tiefe E-Saite oben (Blick von oben auf die Gitarre). Sonst wie in der
  /// Tabulatur: hohe e-Saite oben.
  bool lowStringOnTop;
  ThemeMode themeMode;

  /// Gewählte Sprache, null = wie das Gerät.
  AppLanguage? language;
  bool sound;

  /// Üben: jede Frage in einer neuen Tonart (Quintenzirkel).
  bool practiceAllKeys;

  /// Üben: nach Notennamen fragen statt nach Intervallen.
  bool practiceAskNames;

  /// Üben: Tonleitern hören statt sehen.
  bool practiceHear;

  /// Üben: aus allen Tonleitern raten statt nur aus den bekannten.
  bool practiceAllScales;

  /// Üben: die Tonleiter auswendig spielen, ohne Punkte auf dem Griffbrett.
  bool practiceByHeart;

  /// Band: Stil.
  BandStyle bandStyle;

  /// Band: Tempo pro Stil (fehlt = das übliche des Stils).
  Map<String, int> bandTempos;

  /// Band: 3/4 statt 4/4.
  bool bandThree;

  /// Band: nach so vielen Durchgängen eine Quarte weiter, 0 = bleibt.
  int bandRoundsPerKey;

  /// Band: gewählte Akkordfolge pro Tonleiter (fehlt = die typische).
  Map<String, String> bandProgressions;

  /// Band: Lautstärke pro Instrument, 0 bis 1 (fehlt = 0.8).
  Map<Instrument, double> bandVolumes;
  Set<Instrument> bandMuted;

  static const minTempo = 50, maxTempo = 200;

  int get bandTempo => bandTempos[bandStyle.name] ?? bandStyle.defaultTempo;
  set bandTempo(int v) => bandTempos[bandStyle.name] = v.clamp(minTempo, maxTempo);

  Progression get bandProgression => Progressions.pick(scaleType, bandProgressions[scaleId]);

  double bandVolume(Instrument i) => bandVolumes[i] ?? 0.8;

  /// Was wirklich zu hören ist: stummgeschaltet = 0.
  Map<Instrument, double> get bandMix => {
    for (final i in Instrument.values) i: bandMuted.contains(i) ? 0 : bandVolume(i),
  };

  ScaleType get scaleType => Scales.byId(scaleId);
  Scale get scale => Scale(root, scaleType);
  Tuning get tuning => Tuning.byId(tuningId, customOffsets: customOffsets);
  Guitar get guitar => Guitar(tuning: tuning, capo: capo, frets: frets);

  /// Gewählte Lage oder gewähltes Muster, null = ganzes Griffbrett.
  int? get patternChoice => positionKind == PatternKind.frets ? positionStart : patternId;

  /// Das Stück Griffbrett, das gerade gilt. Null = ganzes Griffbrett.
  BoardPattern? get pattern => Patterns.pick(positionKind, patternChoice, scale, guitar);

  /// Tonleiter zum Vergleichen (gleicher Grundton).
  ScaleType get compareType {
    final chosen = Scales.tryById(compareId);
    if (chosen != null && chosen.id != scaleId) return chosen;
    return ScaleComparison.suggestions(scaleType, count: 1).first;
  }

  Map<String, dynamic> toJson() => {
    'format': 'prova-einstellungen',
    'version': 1,
    'root': root.key,
    'scale': scaleId,
    'position': positionStart,
    'positionKind': positionKind.name,
    'pattern': patternId,
    'panel': panel.name,
    'compare': compareId,
    'chordSize': chordSize,
    'labels': labels.name,
    'naming': naming.name,
    'tuning': tuningId,
    'customOffsets': customOffsets,
    'capo': capo,
    'frets': frets,
    'leftHanded': leftHanded,
    'lowStringOnTop': lowStringOnTop,
    'theme': themeMode.name,
    'language': language?.name,
    'sound': sound,
    'practiceAllKeys': practiceAllKeys,
    'practiceAskNames': practiceAskNames,
    'practiceHear': practiceHear,
    'practiceAllScales': practiceAllScales,
    'practiceByHeart': practiceByHeart,
    'bandStyle': bandStyle.name,
    'bandTempos': bandTempos,
    'bandThree': bandThree,
    'bandRoundsPerKey': bandRoundsPerKey,
    'bandProgressions': bandProgressions,
    'bandVolumes': {for (final e in bandVolumes.entries) e.key.name: e.value},
    'bandMuted': [for (final i in bandMuted) i.name],
  };

  factory ProvaSettings.fromJson(Map<String, dynamic> j) {
    T byName<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return fallback;
    }

    Map<String, dynamic> map(Object? v) => v is Map<String, dynamic> ? v : const {};
    int intOr(Object? v, int fallback) => v is num ? v.toInt() : fallback;
    final offsets = (j['customOffsets'] is List)
        ? [
            for (final v in (j['customOffsets'] as List).take(6))
              intOr(v, 0).clamp(-Tuning.customRange, Tuning.customRange),
          ]
        : <int>[];
    while (offsets.length < 6) {
      offsets.add(0);
    }
    final frets = intOr(j['frets'], 15);
    return ProvaSettings(
      root: Note.tryParse(j['root'] as String?) ?? const Note(Letter.g),
      scaleId: Scales.tryById(j['scale'] as String?)?.id ?? 'altered',
      positionStart: j['position'] is num ? (j['position'] as num).toInt() : null,
      positionKind: byName(PatternKind.values, j['positionKind'], PatternKind.frets),
      patternId: j['pattern'] is num ? (j['pattern'] as num).toInt() : null,
      panel: byName(BottomPanel.values, j['panel'], BottomPanel.notes),
      compareId: Scales.tryById(j['compare'] as String?)?.id,
      chordSize: j['chordSize'] == 3 ? 3 : 4,
      labels: byName(LabelMode.values, j['labels'], LabelMode.names),
      naming: byName(NoteNaming.values, j['naming'], NoteNaming.german),
      tuningId: j['tuning'] as String? ?? 'standard',
      customOffsets: offsets,
      capo: intOr(j['capo'], 0).clamp(0, Guitar.maxCapo),
      frets: Guitar.fretChoices.contains(frets) ? frets : 15,
      leftHanded: j['leftHanded'] == true,
      lowStringOnTop: j['lowStringOnTop'] == true,
      themeMode: byName(ThemeMode.values, j['theme'], ThemeMode.dark),
      language: AppLanguage.fromCode(j['language'] as String?),
      sound: j['sound'] != false,
      practiceAllKeys: j['practiceAllKeys'] == true,
      practiceAskNames: j['practiceAskNames'] == true,
      practiceHear: j['practiceHear'] != false,
      practiceAllScales: j['practiceAllScales'] == true,
      practiceByHeart: j['practiceByHeart'] == true,
      bandStyle: byName(BandStyle.values, j['bandStyle'], BandStyle.swing),
      bandTempos: {
        for (final e in map(j['bandTempos']).entries)
          if (e.value is num) e.key: (e.value as num).toInt().clamp(minTempo, maxTempo),
      },
      bandThree: j['bandThree'] == true,
      bandRoundsPerKey: intOr(j['bandRoundsPerKey'], 0).clamp(0, 2),
      bandProgressions: {
        for (final e in map(j['bandProgressions']).entries)
          if (e.value is String) e.key: e.value as String,
      },
      bandVolumes: {
        for (final i in Instrument.values)
          if (map(j['bandVolumes'])[i.name] case final num v) i: v.toDouble().clamp(0.0, 1.0),
      },
      bandMuted: {
        for (final i in Instrument.values)
          if (j['bandMuted'] is List && (j['bandMuted'] as List).contains(i.name)) i,
      },
    );
  }
}
