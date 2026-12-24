import 'dart:async';
import 'dart:math' hide log;

import 'package:flutter/material.dart' hide Interval;
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/screen_awake.dart';
import '../../app/theme.dart';
import '../../app/window_buttons.dart';
import '../../core/audio/ear.dart';
import '../../core/audio/note_tracker.dart';
import '../../core/audio/pitch_detector.dart';
import '../../core/audio/sounds.dart';
import '../../core/band/band_player.dart';
import '../../core/band/progressions.dart';
import '../../core/music/chords.dart';
import '../../core/music/compare.dart';
import '../../core/music/guitar.dart';
import '../../core/music/hand_position.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/patterns.dart';
import '../../core/music/scales.dart';
import '../../core/practice/play_run.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/context_menu.dart';
import '../../widgets/controls.dart';
import '../../widgets/fretboard.dart';
import '../../widgets/visuals.dart';
import '../band/band_sheet.dart';
import '../band/band_text.dart';
import '../band/band_widgets.dart';
import '../listen/mic_widgets.dart';
import '../listen/tuner_screen.dart';
import '../practice/practice_home.dart';
import '../practice/practice_text.dart';
import '../settings/settings_screen.dart';
import 'explore_widgets.dart';
import 'pickers.dart';
import 'scale_text.dart';

/// Der Hauptbildschirm: oben Grundton und Tonleiter als Titel, darunter das
/// Griffbrett, die Lage und die Töne der Tonleiter.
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

  // Zuhören: der Ton, den die Gitarre gerade spielt.
  final _ear = Ear.instance;
  late final StreamSubscription<PitchReading> _readings;
  final _tracker = NoteTracker(lowest: 40, highest: 88);
  int? _heard;
  bool _heardAny = false;
  Timer? _heardTimer;
  bool _headphoneHint = false;

  final _band = BandPlayer.instance;
  late final AppLifecycleListener _lifecycle;

  /// In der Ansicht „Band“ angetippter Akkord (erster Takt), solange sie
  /// nicht spielt.
  int? _bandPick;
  bool _bandWasOn = false;

  /// Die Akkorde der Folge nach ihrem ersten Takt: Auf dem Handy rollt die
  /// Reihe mit, wenn nicht alle Platz haben.
  final _chordKeys = <int, GlobalKey>{};
  BandChord? _bandChord;
  bool _bandCounting = false;
  Note? _bandNext;

  @override
  void initState() {
    super.initState();
    _band.addListener(_bandChanged);
    _band.onKey = (n) => _state.setRoot(n);
    // Auf dem Handy: Die App ist weg, dann hört auch die Band auf.
    // Das Mikrofon geht schon aus, sobald Prova nicht mehr zu sehen ist.
    _lifecycle = AppLifecycleListener(onPause: _band.stop, onHide: () => _ear.stop(this));
    _ear.addListener(_earChanged);
    _readings = _ear.readings.listen(_onReading);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Läuft bei jeder Änderung der Einstellungen: Die Band zieht mit.
    final s = ProvaScope.of(context).settings;
    _band.setMix(s.bandMix);
    if (!_band.isOn) return;
    if (s.sound) {
      _band.sync(BandSpec.of(s));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _band.stop());
    }
  }

  /// Nur neu zeichnen, wenn sich etwas Sichtbares ändert, nicht bei jedem
  /// Schlag (die Punkte für die Schläge zeichnen sich selbst).
  void _bandChanged() {
    if (!mounted) return;
    final m = _band.moment;
    final on = _band.isOn;
    if (on == _bandWasOn &&
        identical(m?.chord, _bandChord) &&
        (m?.counting ?? false) == _bandCounting &&
        m?.nextRoot == _bandNext) {
      return;
    }
    if (on != _bandWasOn) ScreenAwake.set(_band, on);
    setState(() {
      _bandWasOn = on;
      _bandChord = m?.chord;
      _bandCounting = m?.counting ?? false;
      _bandNext = m?.nextRoot;
    });
    if (on && context.compact) WidgetsBinding.instance.addPostFrameCallback((_) => _showSoundingChord());
    if (_band.failed) _say(tr('Der Ton lässt sich nicht starten.', 'Sound could not be started.'));
  }

  void _showSoundingChord() {
    final bar = _band.moment?.bar;
    if (!mounted || bar == null || _state.settings.panel != BottomPanel.band) return;
    for (final (_, from, n) in _state.settings.bandProgression.spans) {
      final item = _chordKeys[from]?.currentContext;
      if (bar < from || bar >= from + n || item == null) continue;
      Scrollable.ensureVisible(item, alignment: 0.5, duration: const Duration(milliseconds: 250));
    }
  }

  // ---------- Zuhören ----------

  bool get _listening => _ear.listensFor(this);

  void _earChanged() {
    if (mounted) setState(() {});
  }

  /// Der Knopf mit dem Mikrofon: aus = Menü, an = ausschalten.
  Future<void> _micButton(Offset at) async {
    if (_listening) {
      await _stopListening();
      return;
    }
    final choice = await showContextMenu<String>(
      context,
      at: at,
      actions: [
        MenuAction('listen', Icons.mic_rounded, tr('Beim Spielen zuhören', 'Listen while I play')),
        MenuAction('tune', Icons.tune_rounded, tr('Gitarre stimmen', 'Tune the guitar')),
      ],
    );
    if (choice == 'listen') await _listen();
    if (choice == 'tune') await _openTuner();
    _focus.requestFocus();
  }

  Future<void> _listen() async {
    final guitar = _state.settings.guitar;
    _tracker
      ..lowest = guitar.lowestMidi
      ..highest = guitar.highestMidi
      ..reset();
    _heard = null;
    _heardAny = false;
    final ok = await _ear.start(this);
    if (!mounted) return;
    final problem = _ear.problem;
    if (problem != null) {
      _say(
        MicHelp.text(problem),
        action: SnackBarAction(label: MicHelp.action(problem), onPressed: () => MicHelp.act(problem, _listen)),
      );
      return;
    }
    if (ok) _hintHeadphones();
  }

  Future<void> _stopListening() async {
    _heardTimer?.cancel();
    _heard = null;
    await _ear.stop(this);
  }

  /// Band und Mikrofon zusammen: einmal darauf hinweisen.
  void _hintHeadphones() {
    if (_headphoneHint || !_listening || !_band.isOn) return;
    _headphoneHint = true;
    _say(
      tr(
        'Mit Kopfhörern hört Prova nur deine Gitarre und nicht auch die Band.',
        'With headphones, Prova hears only your guitar and not the band as well.',
      ),
    );
  }

  void _onReading(PitchReading r) {
    if (!mounted || !_listening) return;
    final midi = _tracker.add(r);
    if (midi != null) {
      _heardTimer?.cancel();
      _heardTimer = null;
      if (midi == _heard) return;
      setState(() {
        _heard = midi;
        _heardAny = true;
      });
    } else if (_heard != null && _tracker.current == null && _heardTimer == null) {
      // Verklungen: noch einen Moment stehen lassen, damit man es sieht.
      _heardTimer = Timer(const Duration(milliseconds: 600), () {
        _heardTimer = null;
        if (mounted) setState(() => _heard = null);
      });
    }
  }

  /// Gehört der gespielte Ton nicht hierher? Bei der Auflösung der Band sind
  /// auch die Akkordtöne richtig.
  bool _isWrong(int midi, Scale scale, _View view) {
    final pc = mod(midi, 12);
    if (scale.contains(pc)) return false;
    return !(view.bandChord?.notesIn(scale).any((n) => n.pitchClass == pc) ?? false);
  }

  String _heardText(ProvaSettings s, _View view) {
    final midi = _heard;
    if (midi == null) {
      return _heardAny
          ? tr('Prova hört zu.', 'Prova is listening.')
          : tr('Prova hört zu. Spiel einen Ton auf der Gitarre.', 'Prova is listening. Play a note on your guitar.');
    }
    final scale = s.scale;
    final pc = mod(midi, 12);
    final note = PracticeText.noteOf(scale, pc, s.naming);
    if (_isWrong(midi, scale, view)) {
      final name = ScaleText.full(scale, s.naming);
      return tr('$note gehört nicht zu $name.', '$note isn’t in $name.');
    }
    final interval = PracticeText.intervalOf(scale, pc);
    return interval == '1'
        ? tr('$note, der Grundton', '$note, the root')
        : tr('$note, die $interval', '$note, the $interval');
  }

  Future<void> _openTuner() async {
    _stop();
    _band.stop();
    await _stopListening();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TunerScreen()));
    _focus.requestFocus();
  }

  void _say(String text, {SnackBarAction? action}) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _startBand() async {
    if (_playing) _stop();
    final s = _state.settings;
    if (!s.sound) {
      _say(
        tr('Der Ton ist ausgeschaltet.', 'Sound is off.'),
        action: SnackBarAction(
          label: tr('Einschalten', 'Turn on'),
          onPressed: () {
            _state.update((x) => x.sound = true);
            _startBand();
          },
        ),
      );
      return;
    }
    setState(() => _bandPick = null);
    _band.setMix(s.bandMix);
    await _band.start(BandSpec.of(s));
    if (mounted) _hintHeadphones();
  }

  Future<void> _openBand() async {
    await showBandSheet(context);
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _run++;
    _band.removeListener(_bandChanged);
    _band.onKey = null;
    _band.stop();
    _heardTimer?.cancel();
    _readings.cancel();
    _ear.removeListener(_earChanged);
    _ear.stop(this);
    _lifecycle.dispose();
    ScreenAwake.set(_band, false);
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
    if (_band.isOn) {
      _band.stop();
      return;
    }
    if (_playing) {
      _stop();
      return;
    }
    final s = _state.settings;
    if (s.panel == BottomPanel.band) {
      await _startBand();
      return;
    }
    final pattern = s.pattern;
    if (pattern != null) {
      final cells = Patterns.run(s.scale, s.guitar, pattern);
      if (cells.isEmpty) return;
      final run = [...cells, ...cells.reversed.skip(1)];
      await _playSteps([
        for (final c in run) (s.guitar.midiAt(c), {c}),
      ]);
      return;
    }
    final start = Patterns.lowestRoot(s.scale, s.guitar, null);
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
    final start = Patterns.lowestRoot(s.scale, s.guitar, s.pattern) ?? Patterns.lowestRoot(s.scale, s.guitar, null);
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

  /// Akkord anschlagen und auf dem Griffbrett zeigen (nochmals antippen: aus).
  void _tapChord(ScaleChord chord) {
    if (_chord == chord.degree) {
      setState(() => _chord = null);
      return;
    }
    setState(() => _chord = chord.degree);
    if (!_state.settings.sound) return;
    _strum(chord.root.pitchClass, chord.semitones);
  }

  /// Enge Lage ab dem Grundton zwischen A2 und Gis3.
  void _strum(int root, List<int> semitones) {
    final base = 45 + mod(root - 9, 12);
    final tones = [for (final st in semitones) base + st];
    if (tones.length == 3) tones.add(base + 12);
    Sounds.instance.strum(tones);
  }

  /// In der Ansicht „Band“: Akkord zeigen und anschlagen, solange sie nicht spielt.
  void _tapBandChord(BandChord chord, int bar) {
    if (_bandPick == bar) {
      setState(() => _bandPick = null);
      return;
    }
    setState(() => _bandPick = bar);
    final s = _state.settings;
    if (s.sound) _strum(chord.rootIn(s.scale).pitchClass, chord.semitones);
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
        MenuAction('band', Icons.groups_rounded, tr('Mit der Band spielen', 'Play with the band')),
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
      case 'band':
        _state.setPanel(BottomPanel.band);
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
    _band.stop();
    await _stopListening();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    _focus.requestFocus();
  }

  Future<void> _openPractice() async {
    _stop();
    _band.stop();
    await _stopListening();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PracticeHome()));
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
    if (_state.settings.panel == BottomPanel.band &&
        (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown)) {
      TempoStepper.step(_state, key == LogicalKeyboardKey.arrowUp ? 1 : -1);
      return KeyEventResult.handled;
    }
    if (e is KeyRepeatEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.space) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    final ch = e.character?.toLowerCase();
    if (ch == null) return KeyEventResult.ignored;
    if (ch == 'ü' || ch == 'p') {
      _openPractice();
      return KeyEventResult.handled;
    }
    if (ch == 'm') {
      _listening ? _stopListening() : _listen();
      return KeyEventResult.handled;
    }
    if (ch == 't') {
      _openTuner();
      return KeyEventResult.handled;
    }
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
    final compact = context.compact;
    // Ein gewählter Akkord gilt nur für diese Tonleiter und Grösse.
    final key = '${s.root.key}/${s.scaleId}/${s.chordSize}';
    if (_chordKey != key) {
      _chordKey = key;
      _chord = null;
      _bandPick = null;
    }
    final view = _View.of(s, _chord, _bandChordNow(s));
    return Scaffold(
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: AppBackground(
          child: SafeArea(
            child: Padding(padding: context.screenPadding, child: compact ? _phone(s, view) : _desktop(s, view)),
          ),
        ),
      ),
    );
  }

  /// Der Akkord, der in der Ansicht „Band“ auf dem Griffbrett leuchtet: der
  /// klingende oder der angetippte.
  BandChord? _bandChordNow(ProvaSettings s) {
    if (s.panel != BottomPanel.band) return null;
    final m = _band.moment;
    if (_band.isOn) {
      // Eben umgestellt und noch nicht zu hören: nichts Falsches zeigen.
      final fits = m != null && !m.counting && m.scale.root == s.root && m.scale.type.id == s.scaleId;
      return fits ? m.chord : null;
    }
    final bars = s.bandProgression.bars;
    final pick = _bandPick;
    return pick == null || pick >= bars.length ? null : bars[pick];
  }

  /// Computer und Tablet: Kopfzeile oben, Griffbrett mit Lage und Tönen als
  /// ein Block in der Mitte, rundherum Luft.
  Widget _desktop(ProvaSettings s, _View view) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WindowDragArea(doubleTapMaximizes: false, child: _header(s, view)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              // Flach wie ein echter Hals. Bei wenig Höhe noch etwas flacher.
              const rest = 24 + 24 + 36 + 24 + 58.0;
              final wood = min(c.maxWidth * BoardGeometry.heightRatio, max(130.0, c.maxHeight - rest));
              return Center(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(height: wood + BoardGeometry.numbersHeight, child: _board(s, view)),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 24,
                        runSpacing: 12,
                        children: [
                          PositionStepper(state: _state, onChoose: _choosePosition),
                          Transform.translate(
                            offset: const Offset(8, 0),
                            child: TextTabs<BottomPanel>(
                              values: BottomPanel.values,
                              labelOf: panelName,
                              selected: s.panel,
                              onChanged: _state.setPanel,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 24,
                        runSpacing: 16,
                        children: [
                          // Der erste Name steht bündig mit dem linken Rand.
                          Transform.translate(
                            offset: const Offset(-11.5, 0),
                            child: Wrap(spacing: 18, runSpacing: 4, children: _strip(s, view)),
                          ),
                          if (view.comparison case final cmp?) _compareTools(s, cmp),
                          if (view.chords.isNotEmpty)
                            Segments<int>(
                              values: const [3, 4],
                              labelOf: (n) => n == 3 ? tr('Dreiklänge', 'Triads') : tr('Vierklänge', 'Sevenths'),
                              selected: s.chordSize,
                              onChanged: _state.setChordSize,
                            ),
                          if (s.panel == BottomPanel.band)
                            Wrap(
                              spacing: 20,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                BeatDots(player: _band, beats: s.bandThree ? 3 : 4),
                                TempoStepper(state: _state),
                                _bandButton(s),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Handy quer: das Griffbrett so gross wie möglich, darüber und darunter
  /// je eine Zeile.
  Widget _phone(ProvaSettings s, _View view) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WindowDragArea(doubleTapMaximizes: false, child: _header(s, view)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => Center(
              child: SizedBox(
                height: min(c.maxWidth * 0.243 + BoardGeometry.numbersHeight, c.maxHeight),
                child: _board(s, view),
              ),
            ),
          ),
        ),
        Row(
          children: [
            Builder(
              builder: (context) => ProvaButton(
                label: panelName(s.panel),
                tooltip: tr('Ansicht wählen', 'Choose the view'),
                chevron: true,
                onTap: () {
                  final box = context.findRenderObject()! as RenderBox;
                  _panelMenu(box.localToGlobal(Offset.zero));
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: view.chords.isEmpty && s.panel == BottomPanel.chords
                  ? Text(
                      _subtitle(s, view),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: body(13, color: ProvaColors.muted),
                    )
                  : Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(mainAxisSize: MainAxisSize.min, children: _strip(s, view)),
                      ),
                    ),
            ),
            if (s.panel == BottomPanel.band) ...[
              const SizedBox(width: 10),
              BeatDots(player: _band, beats: s.bandThree ? 3 : 4),
              const SizedBox(width: 12),
              _bandButton(s),
            ],
          ],
        ),
      ],
    );
  }

  Widget _bandButton(ProvaSettings s) => ProvaButton(
    label: context.compact ? '${s.bandStyle.label} ${s.bandTempo}' : s.bandStyle.label,
    tooltip: tr('Band einstellen', 'Set up the band'),
    chevron: true,
    onTap: _openBand,
  );

  Widget _header(ProvaSettings s, _View view) {
    final compact = context.compact;
    final scale = s.scale;
    final style = display(compact ? 18 : 28, weight: FontWeight.w600);
    final root = noteName(s.root, s.naming);
    final title = Transform.translate(
      // Der Text steht bündig, die Fläche beim Darüberfahren ragt hinaus.
      offset: const Offset(-8, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PickerText(
            text: root,
            style: style,
            hitHeight: compact ? 42 : 0,
            label: tr('Grundton wählen, jetzt $root', 'Choose the root, now $root'),
            onTap: _chooseRoot,
          ),
          Flexible(
            child: PickerText(
              text: scale.type.shortName,
              style: style,
              hitHeight: compact ? 42 : 0,
              label: tr(
                'Tonleiter wählen, jetzt ${scale.type.shortName}',
                'Choose the scale, now ${scale.type.shortName}',
              ),
              onTap: _chooseScale,
            ),
          ),
        ],
      ),
    );
    final busy = _playing || _band.isOn;
    final play = compact || context.screenSize.width < 1000
        ? IconAction(
            icon: busy ? Icons.stop_rounded : Icons.play_arrow_rounded,
            tooltip: busy ? tr('Anhalten', 'Stop') : tr('Abspielen', 'Play'),
            solid: true,
            onTap: _togglePlay,
          )
        : ProvaButton(
            label: busy ? tr('Anhalten', 'Stop') : tr('Abspielen', 'Play'),
            icon: busy ? Icons.stop_rounded : Icons.play_arrow_rounded,
            solid: true,
            onTap: _togglePlay,
          );
    final gap = SizedBox(width: compact ? 8 : 12);
    return Row(
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (!compact) ...[
          const Padding(padding: EdgeInsets.only(top: 4), child: ProvaLogo(size: 30)),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: compact
              ? title
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, _subline(s, view)]),
        ),
        const SizedBox(width: 12),
        if (compact) ...[
          ProvaButton(
            label: s.pattern == null && context.screenSize.width < 720
                ? tr('Alle Bünde', 'All frets')
                : PositionStepper.nameOf(s.pattern),
            tooltip: tr('Lage wählen', 'Choose a position'),
            chevron: true,
            onTap: _choosePosition,
          ),
          gap,
        ],
        LabelSwitch(mode: s.labels, onChanged: _state.setLabels),
        gap,
        ProvaButton(label: tr('Üben', 'Practise'), onTap: _openPractice),
        gap,
        play,
        SizedBox(width: compact ? 4 : 8),
        Builder(
          builder: (context) => Pressable(
            tooltip: _listening
                ? tr('Mikrofon ausschalten', 'Switch the microphone off')
                : tr('Mikrofon', 'Microphone'),
            hitHeight: compact ? 42 : 34,
            onTap: () {
              final box = context.findRenderObject()! as RenderBox;
              _micButton(box.localToGlobal(Offset(0, box.size.height + 4)));
            },
            builder: (context, active) => MicSign(on: _listening && _ear.isOn, active: active),
          ),
        ),
        SizedBox(width: compact ? 0 : 4),
        IconAction(icon: Icons.settings_outlined, tooltip: tr('Einstellungen', 'Settings'), onTap: _openSettings),
        if (hasWindowButtons) const SizedBox(width: windowButtonsWidth),
      ],
    );
  }

  /// Die Zeile unter dem Titel, wenn nötig mit dem Hinweis auf eine leichter
  /// lesbare Tonart.
  Widget _subline(ProvaSettings s, _View view) {
    final scale = s.scale;
    final simpler = s.panel == BottomPanel.notes && !_listening ? scale.simplerRoot : null;
    final text = _subtitle(s, view);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(
        spacing: 10,
        runSpacing: 2,
        children: [
          if (text.isNotEmpty || simpler == null)
            Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: body(14, color: ProvaColors.muted),
            ),
          if (simpler != null)
            LinkText(
              tr(
                'Leichter zu lesen als ${ScaleText.full(Scale(simpler, scale.type), s.naming)}',
                'Easier to read as ${ScaleText.full(Scale(simpler, scale.type), s.naming)}',
              ),
              onTap: () => _state.setRoot(simpler),
            ),
        ],
      ),
    );
  }

  /// Ein, zwei kurze Sätze zu dem, was gerade zu sehen ist.
  String _subtitle(ProvaSettings s, _View view) {
    final scale = s.scale;
    // Zu den Akkorden der Band bleibt deren Text stehen, ausser es war falsch.
    if (_listening && _ear.isOn) {
      final heard = _heard;
      if (!_band.isOn || (heard != null && _isWrong(heard, scale, view))) return _heardText(s, view);
    }
    if (s.panel == BottomPanel.band) {
      final next = _band.moment?.nextRoot;
      if (next != null) {
        final name = noteName(next, s.naming);
        return tr('Gleich geht es in $name weiter.', '$name is next.');
      }
      final chord = view.bandChord;
      return chord == null
          ? BandText.overview(s.bandProgression, scale, s.naming)
          : BandText.chord(chord, scale, s.naming);
    }
    final cmp = view.comparison;
    if (cmp != null) {
      final other = ScaleText.full(cmp.other, s.naming);
      if (cmp.same) return tr('Die gleichen Töne wie $other.', 'The same notes as $other.');
      return tr(
        'Anders als $other: ${cmp.summary()}. Sonst gleich.',
        'Unlike $other: ${cmp.summary()}. Otherwise the same.',
      );
    }
    final fit = ScaleChords.fitText(scale, s.naming);
    final fitSentence = fit == null ? '' : '${fit[0].toUpperCase()}${fit.substring(1)}.';
    if (s.panel == BottomPanel.chords) {
      final chord = view.chord;
      if (chord != null) {
        final notes = chord.steps.map((k) => noteName(scale.notes[k], s.naming)).join(', ');
        return '${chord.symbol(s.naming)}: $notes';
      }
      if (view.chords.isEmpty) {
        return tr(
          'Aus dieser Tonleiter baut man keine Akkorde in Terzen. $fitSentence',
          'This scale has no chords built in thirds. $fitSentence',
        ).trim();
      }
      return tr(
        'Tippe auf einen Akkord, um ihn auf dem Griffbrett zu sehen.',
        'Tap a chord to see it on the fretboard.',
      );
    }
    final origin = ScaleText.origin(scale, s.naming);
    return [if (origin != null) '$origin.', if (fitSentence.isNotEmpty) fitSentence].join(' ');
  }

  String _labelFor(ProvaSettings s, Scale scale, int idx) => switch (s.labels) {
    LabelMode.names => noteName(scale.notes[idx], s.naming),
    LabelMode.intervals => intervalLabel(scale.intervals[idx]),
    LabelMode.degrees => '${idx + 1}',
  };

  /// Beschriftung für einen Ton ausserhalb der Tonleiter. Eine Stufe hat er
  /// nicht, dann steht das Intervall.
  String _labelOutside(ProvaSettings s, Scale scale, Note n) {
    if (s.labels == LabelMode.names) return noteName(n, s.naming);
    final degree = mod(n.letter.index - scale.root.letter.index, 7) + 1;
    return intervalLabel(Interval(degree, mod(n.pitchClass - scale.root.pitchClass, 12)));
  }

  Widget _board(ProvaSettings s, _View view) {
    final scale = s.scale;
    final guitar = s.guitar;
    final pattern = s.pattern;
    final cmp = view.comparison;
    final chord = view.chord;
    final chordSteps = chord?.steps.toSet();
    final band = view.bandChord;
    final bandRoot = band?.rootIn(scale).pitchClass;
    final bandNotes = {for (final n in band?.notesIn(scale) ?? const <Note>[]) n.pitchClass: n};
    final dots = <BoardDot>[];
    for (var str = 1; str <= 6; str++) {
      for (var f = guitar.capo; f <= guitar.frets; f++) {
        final p = FretPosition(str, f);
        final pc = guitar.pitchClassAt(p);
        final inside = pattern == null || pattern.contains(p);
        final idx = scale.indexOf(pc);
        if (idx == null) {
          // Akkordton der Band, der nicht zur Tonleiter gehört.
          final n = bandNotes[pc];
          if (n != null && inside) {
            dots.add(BoardDot(p, _labelOutside(s, scale, n), pc == bandRoot ? DotKind.chordRoot : DotKind.chord));
          }
          // Beim Vergleich: hier läge ein Ton der anderen Tonleiter.
          if (cmp != null && inside) {
            final o = cmp.other.indexOf(pc);
            if (o != null && cmp.missing.contains(o)) {
              dots.add(BoardDot(p, _labelFor(s, cmp.other, o), DotKind.missing));
            }
          }
          continue;
        }
        final own = band != null && band.away ? bandNotes[pc] : null;
        final label = own != null ? _labelOutside(s, scale, own) : _labelFor(s, scale, idx);
        DotKind kind;
        if (!inside) {
          kind = DotKind.faded;
        } else if (band != null && (band.away || bandNotes.containsKey(pc))) {
          kind = !bandNotes.containsKey(pc) ? DotKind.faded : (pc == bandRoot ? DotKind.chordRoot : DotKind.chord);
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
    final heard = _listening ? _heard : null;
    var sounding = _sounding;
    if (heard != null) {
      // In einer Lage nur dort, wo man gerade spielt.
      final at = PlayRun.near(guitar.positionsOfMidi(heard), s.pattern);
      if (_isWrong(heard, scale, view)) {
        final pc = mod(heard, 12);
        final label = s.labels == LabelMode.names
            ? PracticeText.noteOf(scale, pc, s.naming)
            : PracticeText.intervalOf(scale, pc);
        for (final p in at) {
          dots.removeWhere((d) => d.position == p);
          dots.add(BoardDot(p, label, DotKind.wrong));
        }
      } else {
        sounding = {...sounding, ...at};
      }
    }
    return Fretboard(
      guitar: guitar,
      dots: dots,
      naming: s.naming,
      leftHanded: s.leftHanded,
      lowStringOnTop: s.lowStringOnTop,
      windowFrom: pattern?.from,
      windowTo: pattern?.to,
      sounding: sounding,
      onTap: (p) => _sound(guitar.midiAt(p)),
      onMenu: _menu,
    );
  }

  /// Beim Vergleichen rechts neben den Tönen: womit, was die Farben heissen,
  /// beide anhören.
  Widget _compareTools(ProvaSettings s, ScaleComparison cmp) {
    final other = ScaleText.full(cmp.other, s.naming);
    final small = body(13, color: ProvaColors.muted, weight: FontWeight.w500);
    Widget legend(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 7),
        Text(text, style: small),
      ],
    );
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (cmp.changed.isNotEmpty) legend(ColourDot(ProvaColors.sun, size: 10), tr('anders', 'different')),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cmp.missing.isNotEmpty) ...[const DashedDot(), const SizedBox(width: 7)],
            Text(cmp.missing.isEmpty ? tr('mit', 'with') : tr('nur in', 'only in'), style: small),
            PickerText(
              text: other,
              label: tr('Andere Tonleiter wählen, jetzt $other', 'Choose the other scale, now $other'),
              onTap: _chooseCompare,
            ),
          ],
        ),
        ProvaButton(
          label: tr('Beide anhören', 'Play both'),
          icon: Icons.play_arrow_rounded,
          height: 32,
          onTap: _playBoth,
        ),
      ],
    );
  }

  /// Die Reihe unter dem Griffbrett: Töne (auch beim Vergleich) oder Akkorde.
  List<Widget> _strip(ProvaSettings s, _View view) {
    final scale = s.scale;
    if (s.panel == BottomPanel.band) {
      final m = _band.moment;
      final live = _band.isOn && view.bandChord != null ? m?.bar : null;
      return [
        for (final (c, from, n) in s.bandProgression.spans)
          StripItem(
            key: _chordKeys.putIfAbsent(from, GlobalKey.new),
            title: c.symbol(scale, s.naming),
            detail: BandText.bars(from, n),
            mark: view.bandChord != null && (live ?? _bandPick ?? -1) >= from && (live ?? _bandPick ?? -1) < from + n
                ? ProvaColors.mint
                : null,
            sounding: live != null && live >= from && live < from + n,
            selected: _band.isOn ? null : _bandPick == from,
            onTap: _band.isOn ? null : () => _tapBandChord(c, from),
          ),
      ];
    }
    if (s.panel == BottomPanel.chords) {
      return [
        for (final c in view.chords)
          StripItem(
            title: c.symbol(s.naming),
            detail: c.roman(scale),
            selected: _chord == c.degree,
            mark: _chord == c.degree ? ProvaColors.mint : null,
            onTap: () => _tapChord(c),
          ),
      ];
    }
    final start = Patterns.lowestRoot(scale, s.guitar, s.pattern) ?? (48 + scale.root.pitchClass);
    final tone = _soundingMidi ?? (_listening ? _heard : null);
    final sounding = tone == null ? null : scale.indexOf(tone % 12);
    final cmp = view.comparison;
    return [
      for (var i = 0; i < scale.notes.length; i++)
        StripItem(
          title: noteName(scale.notes[i], s.naming),
          detail: intervalLabel(scale.intervals[i]),
          extra: cmp?.insteadLabel(i),
          mark: i == 0 ? ProvaColors.brand : (cmp != null && cmp.changed.contains(i) ? ProvaColors.sun : null),
          sounding: sounding == i,
          onTap: () => _sound(start + scale.intervals[i].semitones),
        ),
    ];
  }
}

/// Was gerade gezeigt wird: Vergleich und Akkorde, aus den Einstellungen
/// berechnet.
class _View {
  _View(this.comparison, this.chords, this.chord, this.bandChord);

  factory _View.of(ProvaSettings s, int? chordDegree, BandChord? bandChord) {
    final scale = s.scale;
    final cmp = s.panel == BottomPanel.compare ? ScaleComparison(scale, Scale(s.root, s.compareType)) : null;
    final chords = s.panel == BottomPanel.chords ? ScaleChords.of(scale, s.chordSize) : const <ScaleChord>[];
    ScaleChord? chord;
    for (final c in chords) {
      if (c.degree == chordDegree) chord = c;
    }
    return _View(cmp, chords, chord, bandChord);
  }

  final ScaleComparison? comparison;
  final List<ScaleChord> chords;
  final ScaleChord? chord;
  final BandChord? bandChord;
}
