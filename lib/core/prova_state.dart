import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../app/error_log.dart';
import '../app/l10n.dart';
import 'music/hand_position.dart';
import 'music/names.dart';
import 'music/note.dart';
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

  /// Nach Änderungen an Kapodaster oder Bünden muss die Lage noch passen.
  void _keepPositionValid() {
    final s = settings.positionStart;
    if (s == null) return;
    settings.positionStart = HandPosition.clampTo(s, settings.guitar).start;
  }

  // ---------- Kurze Wege für die Bedienung ----------

  void setRoot(Note n) => update((s) => s.root = n);

  void setScale(String id) => update((s) => s.scaleId = id);

  void setPosition(int? start) => update((s) => s.positionStart = start);

  void setLabels(LabelMode m) => update((s) => s.labels = m);

  /// Lage eins weiter (+1) oder zurück (−1). Vor der ersten Lage kommt das
  /// ganze Griffbrett.
  void stepPosition(int delta) {
    final g = settings.guitar;
    final current = settings.positionStart;
    if (current == null) {
      if (delta > 0) setPosition(HandPosition.first(g));
      return;
    }
    final next = current + delta;
    if (next < HandPosition.first(g)) {
      setPosition(null);
    } else if (next <= HandPosition.lastStart(g)) {
      setPosition(next);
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
