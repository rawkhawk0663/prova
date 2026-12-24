import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../app/error_log.dart';
import '../app/l10n.dart';
import 'music/hand_position.dart';
import 'music/names.dart';
import 'music/note.dart';
import 'music/patterns.dart';
import 'settings.dart';
import 'store/json_files.dart';

/// Zustand der App: die Einstellungen. Jede Änderung wird kurz danach
/// gespeichert (alles nur auf diesem Gerät).
class ProvaState extends ChangeNotifier {
  ProvaState(String dir) : _file = JsonFile(p.join(dir, 'einstellungen.json'));

  /// Für Tests: ohne Datei.
  ProvaState.memory([ProvaSettings? settings]) : _file = null {
    if (settings != null) this.settings = settings;
  }

  final JsonFile? _file;
  ProvaSettings settings = ProvaSettings();
  Timer? _saveTimer;

  Future<void> load() async {
    final f = _file;
    if (f == null) return;
    final j = await f.read();
    if (j.isNotEmpty) settings = ProvaSettings.fromJson(j);
    L10n.set(settings.language ?? AppLanguage.system);
  }

  /// Etwas ändern, neu zeichnen und bald speichern.
  void update(void Function(ProvaSettings s) change) {
    change(settings);
    _keepPositionValid();
    notifyListeners();
    if (_file == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), save);
  }

  Future<void> save() async {
    _saveTimer?.cancel();
    final f = _file;
    if (f == null) return;
    try {
      await f.write(settings.toJson());
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Einstellungen speichern');
    }
  }

  /// Nach Änderungen an Kapodaster, Bünden oder Tonleiter muss die Lage noch
  /// passen.
  void _keepPositionValid() {
    final s = settings.positionStart;
    if (s != null) settings.positionStart = HandPosition.clampTo(s, settings.guitar).start;
    if (settings.positionKind != PatternKind.frets && settings.patternId != null) {
      settings.patternId = settings.pattern?.id;
    }
  }

  // ---------- Kurze Wege für die Bedienung ----------

  void setRoot(Note n) => update((s) => s.root = n);

  void setScale(String id) => update((s) => s.scaleId = id);

  /// Lage mit vier Bünden wählen (null = ganzes Griffbrett).
  void setPosition(int? start) => update((s) {
    s.positionKind = PatternKind.frets;
    s.positionStart = start;
  });

  /// Art und Muster wählen. [id] null = ganzes Griffbrett.
  void setPattern(PatternKind kind, int? id) => update((s) {
    s.positionKind = kind;
    if (kind == PatternKind.frets) {
      s.positionStart = id;
    } else {
      s.patternId = id;
    }
  });

  void setPanel(BottomPanel p) => update((s) => s.panel = p);

  void setCompare(String id) => update((s) => s.compareId = id);

  void setChordSize(int n) => update((s) => s.chordSize = n);

  void setLabels(LabelMode m) => update((s) => s.labels = m);

  /// Lage oder Muster eins weiter (+1) oder zurück (−1). Vor dem ersten
  /// kommt das ganze Griffbrett.
  void stepPosition(int delta) {
    final s = settings;
    final kind = s.positionKind;
    final all = Patterns.of(kind, s.scale, s.guitar);
    if (all.isEmpty) return;
    final current = s.pattern;
    if (current == null) {
      if (delta > 0) setPattern(kind, all.first.id);
      return;
    }
    final i = all.indexOf(current) + delta;
    if (i < 0) {
      setPattern(kind, null);
    } else if (i < all.length) {
      setPattern(kind, all[i].id);
    }
  }

  void setLanguage(AppLanguage? l) {
    update((s) => s.language = l);
    L10n.set(l ?? AppLanguage.system);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}

/// Macht den Zustand überall erreichbar: `ProvaScope.of(context)`.
class ProvaScope extends InheritedNotifier<ProvaState> {
  const ProvaScope({super.key, required ProvaState state, required super.child}) : super(notifier: state);

  static ProvaState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ProvaScope>()!.notifier!;

  /// Ohne neu zu zeichnen, wenn sich etwas ändert (für Knöpfe).
  static ProvaState read(BuildContext context) => context.getInheritedWidgetOfExactType<ProvaScope>()!.notifier!;
}
