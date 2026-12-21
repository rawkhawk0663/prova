import 'package:flutter/material.dart';

import '../app/l10n.dart';
import 'music/guitar.dart';
import 'music/hand_position.dart';
import 'music/names.dart';
import 'music/note.dart';
import 'music/scales.dart';

/// Alles, was Prova sich merkt. Gespeichert in `einstellungen.json`.
/// Die JSON-Schlüssel nie übersetzen oder umbenennen.
class ProvaSettings {
  ProvaSettings({
    this.root = const Note(Letter.g),
    this.scaleId = 'altered',
    this.positionStart,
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
  }) : customOffsets = customOffsets ?? List.filled(6, 0);

  /// Grundton mit Schreibweise (G, As, Fis …).
  Note root;
  String scaleId;

  /// Gewählte Lage (Bund des Zeigefingers), null = ganzes Griffbrett.
  int? positionStart;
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

  ScaleType get scaleType => Scales.byId(scaleId);
  Scale get scale => Scale(root, scaleType);
  Tuning get tuning => Tuning.byId(tuningId, customOffsets: customOffsets);
  Guitar get guitar => Guitar(tuning: tuning, capo: capo, frets: frets);

  HandPosition? get position {
    final s = positionStart;
    return s == null ? null : HandPosition.clampTo(s, guitar);
  }

  Map<String, dynamic> toJson() => {
    'format': 'prova-einstellungen',
    'version': 1,
    'root': root.key,
    'scale': scaleId,
    'position': positionStart,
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
  };

  factory ProvaSettings.fromJson(Map<String, dynamic> j) {
    T byName<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return fallback;
    }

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
    );
  }
}
