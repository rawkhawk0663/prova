import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/window_buttons.dart';
import '../../core/audio/sounds.dart';
import '../../core/music/guitar.dart';
import '../../core/music/hand_position.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/scales.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/context_menu.dart';
import '../../widgets/fretboard.dart';
import '../../widgets/visuals.dart';
import '../settings/settings_screen.dart';
import 'pickers.dart';
import 'scale_text.dart';

/// Der Hauptbildschirm: oben Grundton, Tonleiter und Lage, darunter das
/// ganze Griffbrett und die Töne der Tonleiter.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  /// Stellen, die gerade klingen, und der Ton dazu.
  Set<FretPosition> _sounding = const {};
  int? _soundingMidi;

  /// Läuft die Tonleiter gerade? Jede neue Wiedergabe bekommt eine neue
  /// Nummer, eine alte hört dann von selbst auf.
  bool _playing = false;
  int _run = 0;
  Timer? _clear;
  final _focus = FocusNode(debugLabel: 'Griffbrett');

  @override
  void dispose() {
    _run++;
    _clear?.cancel();
    _focus.dispose();
    super.dispose();
  }

  ProvaState get _state => ProvaScope.read(context);

  // ---------- Klang ----------

  /// Einen Ton spielen und alle Stellen zeigen, an denen er genau so klingt.
  void _sound(int midi, {Set<FretPosition>? at, Duration hold = const Duration(milliseconds: 900)}) {
    final guitar = _state.settings.guitar;
    Sounds.instance.pluck(midi);
    _clear?.cancel();
    setState(() {
      _soundingMidi = midi;
      _sounding = at ?? guitar.positionsOfMidi(midi).toSet();
    });
    _clear = Timer(hold, () {
      if (mounted && !_playing) setState(() => _sounding = const {});
      if (mounted && !_playing) setState(() => _soundingMidi = null);
    });
  }

  /// Tonleiter einmal hinauf und wieder hinunter spielen, vom tiefsten
  /// Grundton aus (in der Lage: vom tiefsten Grundton in der Lage).
  Future<void> _togglePlay() async {
    if (_playing) {
      _stop();
      return;
    }
    final s = _state.settings;
    final scale = s.scale;
    final guitar = s.guitar;
    final pos = s.position;
    final start = _lowestRoot(scale, guitar, pos);
    if (start == null) return;
    final up = [for (final i in scale.intervals) start + i.semitones, start + 12];
    final run = [...up, ...up.reversed.skip(1)];
    final id = ++_run;
    setState(() => _playing = true);
    for (final midi in run) {
      if (!mounted || id != _run) return;
      var at = guitar.positionsOfMidi(midi);
      if (pos != null) {
        final inside = [
          for (final p in at)
            if (pos.contains(p.fret, capo: guitar.capo)) p,
        ];
        if (inside.isNotEmpty) at = inside;
      }
      _sound(midi, at: at.toSet(), hold: const Duration(milliseconds: 600));
      await Future<void>.delayed(const Duration(milliseconds: 360));
    }
    if (mounted && id == _run) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted && id == _run) _stop();
    }
  }

  void _stop() {
    _run++;
    _clear?.cancel();
    setState(() {
      _playing = false;
      _sounding = const {};
      _soundingMidi = null;
    });
  }

  /// Tiefster Grundton, der sich spielen lässt (und eine Oktave darüber).
  static int? _lowestRoot(Scale scale, Guitar guitar, HandPosition? pos) {
    int? best;
    for (var s = 1; s <= 6; s++) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(s, f);
        if (pos != null && !pos.contains(f, capo: guitar.capo)) continue;
        final midi = guitar.midiAt(p);
        if (midi % 12 != scale.root.pitchClass) continue;
        if (best == null || midi < best) best = midi;
      }
    }
    return best;
  }

  // ---------- Bedienung ----------

  Future<void> _chooseRoot() async {
    final s = _state.settings;
    final n = await pickRoot(context, current: s.root, type: s.scaleType, naming: s.naming);
    if (n != null) _state.setRoot(n);
    _focus.requestFocus();
  }

  Future<void> _chooseScale() async {
    final id = await pickScale(context, currentId: _state.settings.scaleId);
    if (id != null) _state.setScale(id);
    _focus.requestFocus();
  }

  Future<void> _choosePosition() async {
    final s = _state.settings;
    final c = await pickPosition(context, current: s.position?.start, guitar: s.guitar);
    if (c != null) _state.setPosition(c.start);
    _focus.requestFocus();
  }

  Future<void> _openSettings() async {
    _stop();
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    _focus.requestFocus();
  }

  /// Menü zu einer Stelle (Rechtsklick oder langes Drücken).
  Future<void> _menu(FretPosition p, Offset? at) async {
    final s = _state.settings;
    final guitar = s.guitar;
    final scale = s.scale;
    final pc = guitar.pitchClassAt(p);
    final idx = scale.indexOf(pc);
    final note = idx != null ? scale.notes[idx] : commonSpelling(pc);
    final name = noteName(note, s.naming);
    final choice = await showContextMenu<String>(
      context,
      at: at,
      actions: [
        MenuAction('hear', Icons.volume_up_rounded, tr('$name anhören', 'Play $name')),
        if (idx != 0)
          MenuAction('root', Icons.adjust_rounded, tr('$name als Grundton nehmen', 'Use $name as the root')),
        if (p.fret > guitar.capo && HandPosition.lastStart(guitar) >= p.fret)
          MenuAction(
            'pos',
            Icons.back_hand_outlined,
            tr('Lage hier beginnen (Bund ${p.fret})', 'Start the position here (fret ${p.fret})'),
          ),
      ],
    );
    switch (choice) {
      case 'hear':
        _sound(guitar.midiAt(p));
      case 'root':
        _state.setRoot(note);
      case 'pos':
        _state.setPosition(p.fret);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight) {
      _state.stepPosition(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _state.stepPosition(-1);
      return KeyEventResult.handled;
    }
    if (e is KeyRepeatEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.space) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    final ch = e.character?.toLowerCase();
    if (ch == null) return KeyEventResult.ignored;
    final s = _state.settings;
    // Stammton: c d e f g a h; b ist deutsch das B (H mit ♭), international das H.
    const letters = {
      'c': Letter.c,
      'd': Letter.d,
      'e': Letter.e,
      'f': Letter.f,
      'g': Letter.g,
      'a': Letter.a,
      'h': Letter.b,
    };
    if (letters.containsKey(ch)) {
      _state.setRoot(Note(letters[ch]!));
      return KeyEventResult.handled;
    }
    if (ch == 'b') {
      _state.setRoot(s.naming == NoteNaming.german ? const Note(Letter.b, -1) : const Note(Letter.b));
      return KeyEventResult.handled;
    }
    if ((ch == '#' || ch == '+') && s.root.alter < 1) {
      _state.setRoot(Note(s.root.letter, s.root.alter + 1));
      return KeyEventResult.handled;
    }
    if (ch == '-' && s.root.alter > -1) {
      _state.setRoot(Note(s.root.letter, s.root.alter - 1));
      return KeyEventResult.handled;
    }
    const labels = {'1': LabelMode.names, '2': LabelMode.intervals, '3': LabelMode.degrees};
    if (labels.containsKey(ch)) {
      _state.setLabels(labels[ch]!);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------- Aufbau ----------

  @override
  Widget build(BuildContext context) {
    final state = ProvaScope.of(context);
    final s = state.settings;
    final scale = s.scale;
    final guitar = s.guitar;
    final compact = context.compact;
    return Scaffold(
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: AppBackground(
          child: SafeArea(
            child: Padding(
              padding: context.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WindowDragArea(doubleTapMaximizes: false, child: _header(s, scale)),
                  SizedBox(height: compact ? 8 : 18),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        // Auf grossen Bildschirmen nicht zu hoch: sonst liegen die Saiten weit auseinander.
                        final stripH = compact ? 58.0 : 96.0;
                        final gap = compact ? 8.0 : 16.0;
                        final maxBoard = c.maxWidth * 0.34 + 40;
                        final boardH = (c.maxHeight - stripH - gap).clamp(140.0, maxBoard);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(height: boardH, child: _board(s, scale, guitar)),
                            SizedBox(height: gap),
                            SizedBox(height: stripH, child: _strip(s, scale)),
                            if (!compact) ...[const SizedBox(height: 14), _notes(s, scale)],
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(ProvaSettings s, Scale scale) {
    final compact = context.compact;
    final pos = s.position;
    return SizedBox(
      height: compact ? 44 : 52,
      child: Row(
        children: [
          ProvaLogo(size: compact ? 36 : 42),
          SizedBox(width: compact ? 10 : 16),
          Expanded(
            child: Row(
              children: [
                _Selector(
                  label: tr('Grundton', 'Root'),
                  value: noteName(s.root, s.naming),
                  strong: true,
                  onTap: _chooseRoot,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: _Selector(
                    label: tr('Tonleiter', 'Scale'),
                    value: scale.type.shortName,
                    strong: true,
                    onTap: _chooseScale,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: _Selector(
                    label: tr('Lage', 'Position'),
                    value: pos == null ? tr('ganzes Griffbrett', 'whole neck') : pos.name,
                    strong: pos != null,
                    onTap: _choosePosition,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _LabelSwitch(mode: s.labels, onChanged: _state.setLabels),
          const SizedBox(width: 8),
          _PlayButton(playing: _playing, onTap: _togglePlay),
          const SizedBox(width: 8),
          RoundIconButton(
            icon: Icons.settings_rounded,
            tooltip: tr('Einstellungen', 'Settings'),
            size: compact ? 42 : 48,
            onPressed: _openSettings,
          ),
          if (hasWindowButtons) const SizedBox(width: windowButtonsWidth),
        ],
      ),
    );
  }

  Widget _board(ProvaSettings s, Scale scale, Guitar guitar) {
    final pos = s.position;
    final dots = <BoardDot>[];
    for (var str = 1; str <= 6; str++) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(str, f);
        final idx = scale.indexOf(guitar.pitchClassAt(p));
        if (idx == null) continue;
        final label = switch (s.labels) {
          LabelMode.names => noteName(scale.notes[idx], s.naming),
          LabelMode.intervals => intervalLabel(scale.intervals[idx]),
          LabelMode.degrees => '${idx + 1}',
        };
        final inside = pos == null || pos.contains(f, capo: guitar.capo);
        dots.add(BoardDot(p, label, !inside ? DotKind.faded : (idx == 0 ? DotKind.root : DotKind.note)));
      }
    }
    final compact = context.compact;
    return ProvaCard(
      padding: EdgeInsets.fromLTRB(compact ? 8 : 16, compact ? 8 : 14, compact ? 10 : 18, compact ? 2 : 6),
      child: Fretboard(
        guitar: guitar,
        dots: dots,
        naming: s.naming,
        leftHanded: s.leftHanded,
        lowStringOnTop: s.lowStringOnTop,
        windowFrom: pos == null ? null : (pos.start == guitar.capo + 1 ? guitar.capo : pos.start),
        windowTo: pos?.last,
        sounding: _sounding,
        onTap: (p) => _sound(guitar.midiAt(p)),
        onMenu: _menu,
      ),
    );
  }

  /// Leiste mit den Tönen der Tonleiter; antippen spielt den Ton.
  Widget _strip(ProvaSettings s, Scale scale) {
    final compact = context.compact;
    final guitar = s.guitar;
    final start = _lowestRoot(scale, guitar, s.position) ?? (48 + scale.root.pitchClass);
    final sounding = _soundingMidi == null ? null : scale.indexOf(_soundingMidi! % 12);
    return Row(
      children: [
        for (var i = 0; i < scale.notes.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 5 : 8),
          Expanded(
            child: _NoteChip(
              name: noteName(scale.notes[i], s.naming),
              interval: intervalLabel(scale.intervals[i]),
              root: i == 0,
              sounding: sounding == i,
              compact: compact,
              onTap: () => _sound(start + scale.intervals[i].semitones),
            ),
          ),
        ],
      ],
    );
  }

  /// Unter der Leiste: Name, Herkunft, Hinweis auf leichtere Schreibweise.
  Widget _notes(ProvaSettings s, Scale scale) {
    final origin = ScaleText.origin(scale, s.naming);
    final simpler = scale.simplerRoot;
    return Wrap(
      spacing: 18,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(ScaleText.full(scale, s.naming), style: display(17)),
        if (origin != null) Text(origin, style: body(15.5, color: ProvaColors.muted)),
        if (simpler != null)
          IntrinsicWidth(
            child: InfoPill(
              height: 36,
              onTap: () => _state.setRoot(simpler),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 8),
                  Icon(Icons.auto_fix_high_rounded, size: 18, color: ProvaColors.teal),
                  const SizedBox(width: 8),
                  Text(
                    tr(
                      'Leichter zu lesen als ${ScaleText.full(Scale(simpler, scale.type), s.naming)}',
                      'Easier to read as ${ScaleText.full(Scale(simpler, scale.type), s.naming)}',
                    ),
                    style: body(14.5, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Auswahl in der Kopfzeile: kleine Beschriftung, darunter der Wert.
class _Selector extends StatelessWidget {
  const _Selector({required this.label, required this.value, required this.onTap, this.strong = false});
  final String label;
  final String value;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final h = compact ? 44.0 : 52.0;
    final fg = strong ? Colors.white : ProvaColors.ink;
    final r = BorderRadius.circular(h);
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: h,
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: strong ? gradientOf(ProvaColors.brand, horizontal: true) : null,
          color: strong ? null : ProvaColors.card,
          border: strong ? null : Border.all(color: ProvaColors.line),
        ),
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          // Bei sehr wenig Platz: weniger Rand, ohne Pfeil, notfalls abgeschnitten.
          child: LayoutBuilder(
            builder: (context, c) {
              final tight = c.maxWidth < 110;
              return ClipRect(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: tight ? 10 : (compact ? 14 : 18)),
                  child: _content(fg, compact, tight),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _content(Color fg, bool compact, bool tight) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                style: body(
                  compact ? 11.5 : 12.5,
                  color: strong ? Colors.white.withValues(alpha: 0.82) : ProvaColors.muted,
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: display(compact ? 15 : 17, color: fg),
              ),
            ],
          ),
        ),
        if (!tight) ...[
          const SizedBox(width: 6),
          Icon(Icons.expand_more_rounded, size: 20, color: strong ? Colors.white : ProvaColors.muted),
        ],
      ],
    );
  }
}

/// Was in den Punkten steht: Noten, Intervalle oder Stufen. Wenig Platz:
/// eine Pille, die beim Antippen weiterschaltet.
class _LabelSwitch extends StatelessWidget {
  const _LabelSwitch({required this.mode, required this.onChanged});
  final LabelMode mode;
  final ValueChanged<LabelMode> onChanged;

  static String _name(LabelMode m) => switch (m) {
    LabelMode.names => tr('Noten', 'Notes'),
    LabelMode.intervals => tr('Intervalle', 'Intervals'),
    LabelMode.degrees => tr('Stufen', 'Degrees'),
  };

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    if (compact || MediaQuery.sizeOf(context).width < 1100) {
      final next = LabelMode.values[(mode.index + 1) % LabelMode.values.length];
      return Tooltip(
        message: tr('Beschriftung: weiter zu ${_name(next)}', 'Labels: switch to ${_name(next)}'),
        child: InfoPill(
          height: compact ? 42 : 48,
          onTap: () => onChanged(next),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 8),
              Icon(Icons.label_outline_rounded, size: 18, color: ProvaColors.muted),
              const SizedBox(width: 6),
              Text(_name(mode), style: body(compact ? 14 : 15, weight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }
    return SegmentedButton<LabelMode>(
      showSelectedIcon: false,
      segments: [for (final m in LabelMode.values) ButtonSegment(value: m, label: Text(_name(m)))],
      selected: {mode},
      onSelectionChanged: (v) => onChanged(v.first),
      style: const ButtonStyle(visualDensity: VisualDensity(vertical: 1)),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onTap});
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final label = playing ? tr('Anhalten', 'Stop') : tr('Abspielen', 'Play');
    if (compact) {
      return RoundIconButton(
        icon: playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
        tooltip: label,
        size: 42,
        onPressed: onTap,
      );
    }
    return GradientButton(
      label: label,
      icon: playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
      secondary: true,
      height: 48,
      fontSize: 17,
      onPressed: onTap,
    );
  }
}

/// Ein Ton der Tonleiter: Name gross, Intervall klein darunter.
class _NoteChip extends StatelessWidget {
  const _NoteChip({
    required this.name,
    required this.interval,
    required this.root,
    required this.sounding,
    required this.compact,
    required this.onTap,
  });
  final String name;
  final String interval;
  final bool root;
  final bool sounding;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(compact ? 14 : 18);
    final fg = root ? Colors.white : ProvaColors.ink;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: sounding ? [BoxShadow(color: ProvaColors.teal.withValues(alpha: 0.45), blurRadius: 16)] : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            gradient: root ? gradientOf(ProvaColors.brand) : null,
            color: root ? null : ProvaColors.card,
            border: Border.all(
              color: sounding ? ProvaColors.teal : (root ? Colors.transparent : ProvaColors.line),
              width: sounding ? 2.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: compact
                      ? Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: name,
                                style: display(17, color: fg),
                              ),
                              TextSpan(
                                text: '  $interval',
                                style: body(13, color: root ? Colors.white.withValues(alpha: 0.85) : ProvaColors.muted),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(name, style: display(24, color: fg)),
                            const SizedBox(height: 4),
                            Text(
                              interval,
                              style: body(
                                15,
                                color: root ? Colors.white.withValues(alpha: 0.85) : ProvaColors.muted,
                                weight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
