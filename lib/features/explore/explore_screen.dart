import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/window_buttons.dart';
import '../../core/audio/sounds.dart';
import '../../core/music/chords.dart';
import '../../core/music/compare.dart';
import '../../core/music/guitar.dart';
import '../../core/music/hand_position.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/patterns.dart';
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

  /// Gewählter Akkord (Stufe) in der Ansicht „Akkorde“, null = keiner. Gilt
  /// nur für die Tonleiter, zu der er gewählt wurde ([_chordKey]).
  int? _chord;
  String? _chordKey;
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

  /// Tonleiter hinauf und wieder hinunter spielen. Auf dem ganzen
  /// Griffbrett eine Oktave ab dem tiefsten Grundton, in einer Lage alle Töne
  /// der Lage von unten nach oben.
  Future<void> _togglePlay() async {
    if (_playing) {
      _stop();
      return;
    }
    final s = _state.settings;
    final pattern = s.pattern;
    if (pattern != null) {
      final cells = _patternRun(s.scale, s.guitar, pattern);
      if (cells.isEmpty) return;
      final run = [...cells, ...cells.reversed.skip(1)];
      await _playSteps([
        for (final c in run) (s.guitar.midiAt(c), {c}),
      ]);
      return;
    }
    final start = _lowestRoot(s.scale, s.guitar, null);
    if (start == null) return;
    final up = _octave(s.scale, start);
    await _playSteps([
      for (final m in [...up, ...up.reversed.skip(1)]) (m, null),
    ]);
  }

  /// Erst die Tonleiter, dann die zum Vergleichen, je eine Oktave hinauf.
  Future<void> _playBoth() async {
    if (_playing) _stop();
    final s = _state.settings;
    final start = _lowestRoot(s.scale, s.guitar, s.pattern) ?? _lowestRoot(s.scale, s.guitar, null);
    if (start == null) return;
    final other = Scale(s.root, s.compareType);
    await _playSteps([
      for (final m in _octave(s.scale, start)) (m, null),
      (null, null),
      for (final m in _octave(other, start)) (m, null),
    ]);
  }

  static List<int> _octave(Scale scale, int start) => [
    for (final i in scale.intervals) start + i.semitones,
    start + 12,
  ];

  /// Töne nacheinander spielen. Ein Schritt ohne Ton ist eine Pause. Ohne
  /// Stellen werden die nächstliegenden gezeigt (in der Lage, sonst alle).
  Future<void> _playSteps(List<(int?, Set<FretPosition>?)> steps) async {
    final id = ++_run;
    setState(() => _playing = true);
    final s = _state.settings;
    final guitar = s.guitar;
    final pattern = s.pattern;
    for (final (midi, at) in steps) {
      if (!mounted || id != _run) return;
      if (midi != null) {
        var where = at ?? guitar.positionsOfMidi(midi).toSet();
        if (at == null && pattern != null) {
          final inside = {
            for (final p in where)
              if (pattern.contains(p)) p,
          };
          if (inside.isNotEmpty) where = inside;
        }
        _sound(midi, at: where, hold: const Duration(milliseconds: 600));
      }
      await Future<void>.delayed(Duration(milliseconds: midi == null ? 500 : 360));
    }
    if (mounted && id == _run) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted && id == _run) _stop();
    }
  }

  /// Die Töne eines Musters von tief nach hoch, jeder Ton einmal (bei
  /// doppelten Tönen der auf der tieferen Saite).
  static List<FretPosition> _patternRun(Scale scale, Guitar guitar, BoardPattern pattern) {
    final byMidi = <int, FretPosition>{};
    for (var str = 6; str >= 1; str--) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(str, f);
        if (!pattern.contains(p) || !scale.contains(guitar.pitchClassAt(p))) continue;
        byMidi.putIfAbsent(guitar.midiAt(p), () => p);
      }
    }
    final keys = byMidi.keys.toList()..sort();
    return [for (final k in keys) byMidi[k]!];
  }

  /// Akkord anschlagen und auf dem Griffbrett zeigen (nochmals antippen: aus).
  void _tapChord(ScaleChord chord) {
    if (_chord == chord.degree) {
      setState(() => _chord = null);
      return;
    }
    setState(() => _chord = chord.degree);
    if (!_state.settings.sound) return;
    // Enge Lage ab dem Grundton zwischen A2 und Gis3.
    final base = 45 + mod(chord.root.pitchClass - 9, 12);
    final tones = [for (final st in chord.semitones) base + st];
    if (chord.isTriad) tones.add(base + 12);
    Sounds.instance.strum(tones);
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
  static int? _lowestRoot(Scale scale, Guitar guitar, BoardPattern? pos) {
    int? best;
    for (var s = 1; s <= 6; s++) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(s, f);
        if (pos != null && !pos.contains(p)) continue;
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
    final c = await pickPattern(
      context,
      kind: s.positionKind,
      currentId: s.pattern?.id,
      scale: s.scale,
      guitar: s.guitar,
    );
    if (c != null) _state.setPattern(c.kind, c.id);
    _focus.requestFocus();
  }

  Future<void> _chooseCompare() async {
    final s = _state.settings;
    final id = await pickScale(context, currentId: s.compareType.id);
    if (id != null && id != s.scaleId) _state.setCompare(id);
    _focus.requestFocus();
  }

  /// Auf dem Handy: Menü für die Ansicht unter dem Griffbrett.
  Future<void> _panelMenu(Offset at) async {
    final s = _state.settings;
    final other = ScaleText.full(Scale(s.root, s.compareType), s.naming);
    final choice = await showContextMenu<String>(
      context,
      at: at,
      actions: [
        MenuAction('notes', Icons.music_note_rounded, tr('Töne zeigen', 'Show the notes')),
        MenuAction('compare', Icons.compare_arrows_rounded, tr('Mit $other vergleichen', 'Compare with $other')),
        MenuAction('chords', Icons.piano_rounded, tr('Akkorde zeigen', 'Show the chords')),
        if (s.panel == BottomPanel.compare) ...[
          MenuAction(
            'pick',
            Icons.swap_horiz_rounded,
            tr('Andere Tonleiter zum Vergleichen', 'Compare with another scale'),
          ),
          MenuAction(
            'both',
            Icons.play_arrow_rounded,
            tr('Beide nacheinander anhören', 'Play both, one after the other'),
          ),
        ],
        if (s.panel == BottomPanel.chords && ScaleChords.available(s.scale))
          s.chordSize == 4
              ? MenuAction('size', Icons.filter_3_rounded, tr('Dreiklänge zeigen', 'Show triads'))
              : MenuAction('size', Icons.filter_4_rounded, tr('Vierklänge zeigen', 'Show seventh chords')),
      ],
    );
    switch (choice) {
      case 'notes':
        _state.setPanel(BottomPanel.notes);
      case 'compare':
        _state.setPanel(BottomPanel.compare);
      case 'chords':
        _state.setPanel(BottomPanel.chords);
      case 'pick':
        await _chooseCompare();
      case 'both':
        await _playBoth();
      case 'size':
        _state.setChordSize(s.chordSize == 4 ? 3 : 4);
    }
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
    final compact = context.compact;
    // Ein gewählter Akkord gilt nur für diese Tonleiter und Grösse.
    final key = '${s.root.key}/${s.scaleId}/${s.chordSize}';
    if (_chordKey != key) {
      _chordKey = key;
      _chord = null;
    }
    final view = _View.of(s, _chord);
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
                        final barH = compact ? 0.0 : 54.0;
                        final gap = compact ? 8.0 : 16.0;
                        // Unten Platz für die Infozeile (zwei Zeilen, falls sie umbricht).
                        final infoH = compact ? 0.0 : 74.0;
                        final maxBoard = c.maxWidth * 0.34 + 40;
                        final boardH = (c.maxHeight - stripH - barH - gap - infoH).clamp(140.0, maxBoard);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(height: boardH, child: _board(s, view)),
                            SizedBox(height: gap),
                            if (!compact) SizedBox(height: barH, child: _panelBar(s, view)),
                            SizedBox(
                              height: stripH,
                              child: compact
                                  ? Row(
                                      children: [
                                        _PanelPill(panel: s.panel, onMenu: _panelMenu),
                                        const SizedBox(width: 6),
                                        Expanded(child: _strip(s, view)),
                                      ],
                                    )
                                  : _strip(s, view),
                            ),
                            if (!compact) ...[
                              const SizedBox(height: 14),
                              Flexible(child: ClipRect(child: _info(s, view))),
                            ],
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
    final pattern = s.pattern;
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
                    value: pattern == null ? tr('ganzes Griffbrett', 'whole neck') : pattern.name,
                    strong: pattern != null,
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

  String _labelFor(ProvaSettings s, Scale scale, int idx) => switch (s.labels) {
    LabelMode.names => noteName(scale.notes[idx], s.naming),
    LabelMode.intervals => intervalLabel(scale.intervals[idx]),
    LabelMode.degrees => '${idx + 1}',
  };

  Widget _board(ProvaSettings s, _View view) {
    final scale = s.scale;
    final guitar = s.guitar;
    final pattern = s.pattern;
    final cmp = view.comparison;
    final chord = view.chord;
    final chordSteps = chord?.steps.toSet();
    final dots = <BoardDot>[];
    for (var str = 1; str <= 6; str++) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(str, f);
        final pc = guitar.pitchClassAt(p);
        final inside = pattern == null || pattern.contains(p);
        final idx = scale.indexOf(pc);
        if (idx == null) {
          // Beim Vergleich: hier läge ein Ton der anderen Tonleiter.
          if (cmp != null && inside) {
            final o = cmp.other.indexOf(pc);
            if (o != null && cmp.missing.contains(o)) {
              dots.add(BoardDot(p, _labelFor(s, cmp.other, o), DotKind.missing));
            }
          }
          continue;
        }
        final label = _labelFor(s, scale, idx);
        DotKind kind;
        if (!inside) {
          kind = DotKind.faded;
        } else if (chordSteps != null) {
          kind = !chordSteps.contains(idx) ? DotKind.faded : (idx == chord!.degree ? DotKind.chordRoot : DotKind.chord);
        } else if (idx == 0) {
          kind = DotKind.root;
        } else if (cmp != null && cmp.changed.contains(idx)) {
          kind = DotKind.changed;
        } else {
          kind = DotKind.note;
        }
        dots.add(BoardDot(p, label, kind));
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
        windowFrom: pattern?.from,
        windowTo: pattern?.to,
        sounding: _sounding,
        onTap: (p) => _sound(guitar.midiAt(p)),
        onMenu: _menu,
      ),
    );
  }

  /// Leiste über den Kärtchen (nur am Computer und Tablet): Ansicht wählen,
  /// dazu was zur Ansicht gehört.
  Widget _panelBar(ProvaSettings s, _View view) {
    final pill = 44.0;
    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            SegmentedButton<BottomPanel>(
              showSelectedIcon: false,
              segments: [
                for (final p in BottomPanel.values) ButtonSegment(value: p, label: Text(_PanelPill.nameOf(p))),
              ],
              selected: {s.panel},
              onSelectionChanged: (v) => _state.setPanel(v.first),
            ),
            if (s.panel == BottomPanel.compare) ...[
              const SizedBox(width: 12),
              InfoPill(
                height: pill,
                onTap: _chooseCompare,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 8),
                    Text(tr('mit', 'with'), style: body(14.5, color: ProvaColors.muted)),
                    const SizedBox(width: 6),
                    Text(ScaleText.full(view.comparison!.other, s.naming), style: body(15, weight: FontWeight.w600)),
                    const SizedBox(width: 4),
                    Icon(Icons.expand_more_rounded, size: 20, color: ProvaColors.muted),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InfoPill(
                height: pill,
                onTap: _playBoth,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 6),
                    Icon(Icons.play_arrow_rounded, size: 20, color: ProvaColors.teal),
                    const SizedBox(width: 6),
                    Text(tr('Beide anhören', 'Play both'), style: body(15, weight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
            if (s.panel == BottomPanel.chords && ScaleChords.available(s.scale)) ...[
              const SizedBox(width: 12),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 3, label: Text(tr('Dreiklänge', 'Triads'))),
                  ButtonSegment(value: 4, label: Text(tr('Vierklänge', 'Sevenths'))),
                ],
                selected: {s.chordSize},
                onSelectionChanged: (v) => _state.setChordSize(v.first),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Die Kärtchen unter dem Griffbrett: Töne (auch beim Vergleich) oder Akkorde.
  Widget _strip(ProvaSettings s, _View view) {
    if (s.panel == BottomPanel.chords) return _chordStrip(s, view);
    final scale = s.scale;
    final compact = context.compact;
    final guitar = s.guitar;
    final start = _lowestRoot(scale, guitar, s.pattern) ?? (48 + scale.root.pitchClass);
    final sounding = _soundingMidi == null ? null : scale.indexOf(_soundingMidi! % 12);
    final cmp = view.comparison;
    return Row(
      children: [
        for (var i = 0; i < scale.notes.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 5 : 8),
          Expanded(
            child: _NoteChip(
              name: noteName(scale.notes[i], s.naming),
              interval: intervalLabel(scale.intervals[i]),
              root: i == 0,
              changed: cmp != null && cmp.changed.contains(i),
              extra: cmp?.insteadLabel(i),
              sounding: sounding == i,
              compact: compact,
              onTap: () => _sound(start + scale.intervals[i].semitones),
            ),
          ),
        ],
      ],
    );
  }

  Widget _chordStrip(ProvaSettings s, _View view) {
    final compact = context.compact;
    final chords = view.chords;
    if (chords.isEmpty) {
      final fit = ScaleChords.fitText(s.scale, s.naming);
      return ProvaCard(
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            tr(
              'Aus dieser Tonleiter baut man keine Stufenakkorde.${fit == null ? '' : ' Sie $fit.'}',
              'This scale has no chords built in thirds.${fit == null ? '' : ' It $fit.'}',
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: body(compact ? 14 : 16),
          ),
        ),
      );
    }
    return Row(
      children: [
        for (var i = 0; i < chords.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 5 : 8),
          Expanded(
            child: _ChordChip(
              symbol: chords[i].symbol(s.naming),
              roman: chords[i].roman(s.scale),
              selected: _chord == chords[i].degree,
              compact: compact,
              onTap: () => _tapChord(chords[i]),
            ),
          ),
        ],
      ],
    );
  }

  /// Unter den Kärtchen: Name, Herkunft, passender Akkord, Hinweis auf
  /// leichtere Schreibweise; beim Vergleich was anders ist; bei den Akkorden
  /// die Töne des gewählten Akkords.
  Widget _info(ProvaSettings s, _View view) {
    final scale = s.scale;
    final muted = body(15.5, color: ProvaColors.muted);
    final cmp = view.comparison;
    final chord = view.chord;
    final children = <Widget>[Text(ScaleText.full(scale, s.naming), style: display(17))];
    if (cmp != null) {
      final other = ScaleText.full(cmp.other, s.naming);
      children.add(
        Text(
          cmp.same
              ? tr('Die gleichen Töne wie $other', 'The same notes as $other')
              : tr('Anders als $other: ${cmp.summary()}', 'Unlike $other: ${cmp.summary()}'),
          style: body(15.5, weight: FontWeight.w600),
        ),
      );
      if (!cmp.same) {
        children.add(
          Text(
            tr('Gelb: anders · Gestrichelt: der Ton aus $other', 'Yellow: different · Dashed: the note from $other'),
            style: muted,
          ),
        );
      }
    } else if (s.panel == BottomPanel.chords && view.chords.isNotEmpty) {
      if (chord == null) {
        children.add(
          Text(
            tr(
              'Tippe auf einen Akkord, um ihn auf dem Griffbrett zu sehen.',
              'Tap a chord to see it on the fretboard.',
            ),
            style: muted,
          ),
        );
      } else {
        final notes = chord.steps.map((k) => noteName(scale.notes[k], s.naming)).join(' · ');
        children.add(Text('${chord.symbol(s.naming)}: $notes', style: body(15.5, weight: FontWeight.w600)));
      }
    } else {
      final origin = ScaleText.origin(scale, s.naming);
      final fit = ScaleChords.fitText(scale, s.naming);
      if (origin != null) children.add(Text(origin, style: muted));
      if (fit != null) children.add(Text(fit, style: muted));
      final simpler = scale.simplerRoot;
      if (simpler != null) {
        children.add(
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
        );
      }
    }
    return Wrap(spacing: 18, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: children);
  }
}

/// Was gerade gezeigt wird: Vergleich und Akkorde, aus den Einstellungen
/// berechnet.
class _View {
  _View(this.comparison, this.chords, this.chord);

  factory _View.of(ProvaSettings s, int? chordDegree) {
    final scale = s.scale;
    final cmp = s.panel == BottomPanel.compare ? ScaleComparison(scale, Scale(s.root, s.compareType)) : null;
    final chords = s.panel == BottomPanel.chords ? ScaleChords.of(scale, s.chordSize) : const <ScaleChord>[];
    ScaleChord? chord;
    for (final c in chords) {
      if (c.degree == chordDegree) chord = c;
    }
    return _View(cmp, chords, chord);
  }

  final ScaleComparison? comparison;
  final List<ScaleChord> chords;
  final ScaleChord? chord;
}

/// Auf dem Handy: Pille vor den Kärtchen, öffnet das Menü der Ansicht.
class _PanelPill extends StatelessWidget {
  const _PanelPill({required this.panel, required this.onMenu});
  final BottomPanel panel;
  final void Function(Offset at) onMenu;

  static String nameOf(BottomPanel p) => switch (p) {
    BottomPanel.notes => tr('Töne', 'Notes'),
    BottomPanel.compare => tr('Vergleichen', 'Compare'),
    BottomPanel.chords => tr('Akkorde', 'Chords'),
  };

  static IconData iconOf(BottomPanel p) => switch (p) {
    BottomPanel.notes => Icons.music_note_rounded,
    BottomPanel.compare => Icons.compare_arrows_rounded,
    BottomPanel.chords => Icons.piano_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(14);
    return Tooltip(
      message: tr('Ansicht wählen', 'Choose the view'),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          width: 64,
          decoration: BoxDecoration(
            borderRadius: r,
            color: ProvaColors.card,
            border: Border.all(color: ProvaColors.line),
          ),
          child: InkWell(
            borderRadius: r,
            onTap: () {
              final box = context.findRenderObject()! as RenderBox;
              onMenu(box.localToGlobal(Offset(0, box.size.height * 0.2)));
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(iconOf(panel), size: 20, color: ProvaColors.ink),
                const SizedBox(height: 2),
                FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(nameOf(panel), style: body(11.5, weight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ein Akkord der Tonleiter: Zeichen gross, Stufe klein darunter.
class _ChordChip extends StatelessWidget {
  const _ChordChip({
    required this.symbol,
    required this.roman,
    required this.selected,
    required this.compact,
    required this.onTap,
  });
  final String symbol;
  final String roman;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(compact ? 14 : 18);
    final fg = selected ? Colors.white : ProvaColors.ink;
    final sub = selected ? Colors.white.withValues(alpha: 0.85) : ProvaColors.muted;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: selected ? gradientOf(ProvaColors.mint) : null,
          color: selected ? null : ProvaColors.card,
          border: Border.all(color: selected ? Colors.transparent : ProvaColors.line),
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
                              text: symbol,
                              style: display(16, color: fg),
                            ),
                            TextSpan(
                              text: '  $roman',
                              style: body(12.5, color: sub),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(symbol, style: display(21, color: fg)),
                          const SizedBox(height: 4),
                          Text(
                            roman,
                            style: body(15, color: sub, weight: FontWeight.w500),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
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
    this.changed = false,
    this.extra,
  });
  final String name;
  final String interval;
  final bool root;

  /// Beim Vergleich: anders als in der anderen Tonleiter (gelb).
  final bool changed;

  /// Beim Vergleich: „statt 4“.
  final String? extra;
  final bool sounding;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(compact ? 14 : 18);
    final fg = root ? Colors.white : (changed ? const Color(0xFF16171C) : ProvaColors.ink);
    final sub = root
        ? Colors.white.withValues(alpha: 0.85)
        : (changed ? const Color(0xFF16171C).withValues(alpha: 0.72) : ProvaColors.muted);
    final interval = extra == null ? this.interval : '${this.interval} · $extra';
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
            gradient: root ? gradientOf(ProvaColors.brand) : (changed ? gradientOf(ProvaColors.sun) : null),
            color: root || changed ? null : ProvaColors.card,
            border: Border.all(
              color: sounding ? ProvaColors.teal : (root || changed ? Colors.transparent : ProvaColors.line),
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
                                style: body(13, color: sub),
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
                              style: body(15, color: sub, weight: FontWeight.w500),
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
