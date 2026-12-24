import 'dart:async';
import 'dart:math' show min, max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/audio/ear.dart';
import '../../core/audio/note_tracker.dart';
import '../../core/audio/pitch_detector.dart';
import '../../core/audio/sounds.dart';
import '../../core/music/guitar.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/scales.dart';
import '../../core/practice/play_run.dart';
import '../../core/practice/progress.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/controls.dart';
import '../../widgets/fretboard.dart';
import '../../widgets/visuals.dart';
import '../explore/scale_text.dart';
import '../listen/mic_widgets.dart';
import 'practice_screen.dart';
import 'practice_text.dart';

/// Übung „Tonleiter spielen“: hinauf und wieder hinunter auf der echten
/// Gitarre. Prova hört zu und prüft Ton für Ton.
class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key});

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  final _ear = Ear.instance;
  late final StreamSubscription<PitchReading> _sub;
  late final AppLifecycleListener _lifecycle;
  final _focus = FocusNode(debugLabel: 'Spielen');
  late NoteTracker _tracker;

  late List<PlayRun> _runs;
  int _key = 0;
  bool _started = false;
  bool _finished = false;

  /// Kurze Pause zwischen zwei Tonarten: Nichts zählt.
  bool _between = false;

  /// Den gesuchten Ton zeigen (auswendig, nach zwei Fehlern).
  bool _show = false;

  int? _sounding;
  int? _wrong;
  String _message = '';
  Timer? _wrongTimer, _soundTimer, _advance;

  ProvaState get _state => ProvaScope.read(context);
  ProvaSettings get _s => _state.settings;
  PlayRun get _run => _runs[_key];

  @override
  void initState() {
    super.initState();
    _ear.addListener(_earChanged);
    _sub = _ear.readings.listen(_onReading);
    // Weg vom Bildschirm heisst: Mikrofon aus. Beim Zurückkommen wieder an.
    _lifecycle = AppLifecycleListener(
      onHide: () => _ear.stop(this),
      onShow: () {
        if (!_finished) _ear.start(this);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _tracker = NoteTracker(lowest: _s.guitar.lowestMidi, highest: _s.guitar.highestMidi);
    _begin();
  }

  @override
  void dispose() {
    _wrongTimer?.cancel();
    _soundTimer?.cancel();
    _advance?.cancel();
    _sub.cancel();
    _ear.removeListener(_earChanged);
    _ear.stop(this);
    _lifecycle.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _earChanged() {
    if (mounted) setState(() {});
  }

  void _begin() {
    _runs = PlayRun.round(_s);
    _key = 0;
    _finished = false;
    _open();
    // Nicht mitten im Aufbau: Das Ohr meldet sich bei allen, die zusehen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ear.start(this);
    });
  }

  /// Ein neuer Durchgang in der nächsten Tonart.
  void _open() {
    _tracker.reset();
    _between = false;
    _show = false;
    _wrong = null;
    _sounding = null;
    _message = '';
  }

  void _onReading(PitchReading r) {
    if (!mounted || _finished || !_ear.listensFor(this)) return;
    final midi = _tracker.add(r);
    if (midi == null || _between) return;
    _hear(midi);
  }

  void _hear(int midi) {
    final run = _run;
    switch (run.hear(midi)) {
      case PlayVerdict.right:
        _soundTimer?.cancel();
        _soundTimer = Timer(const Duration(milliseconds: 700), () {
          if (mounted) setState(() => _sounding = null);
        });
        setState(() {
          _sounding = midi;
          _wrong = null;
          _show = false;
          _message = '';
        });
        if (run.done) _close();
      case PlayVerdict.again:
        break;
      case PlayVerdict.octave:
        setState(() {
          _message = midi > run.target
              ? tr('Richtiger Ton, aber eine Oktave zu hoch.', 'Right note, but an octave too high.')
              : tr('Richtiger Ton, aber eine Oktave zu tief.', 'Right note, but an octave too low.');
        });
      case PlayVerdict.wrong:
        final played = PracticeText.noteOf(run.scale, mod(midi, 12), _s.naming);
        setState(() {
          _wrong = midi;
          _sounding = null;
          if (run.slips >= 2) _show = true;
          _message = !_s.practiceByHeart || _show
              ? tr('Das war $played. Gesucht ist ${_name(run)}.', 'That was $played. You need ${_name(run)}.')
              : tr('Das war $played. Versuch es nochmals.', 'That was $played. Try again.');
        });
        _wrongTimer?.cancel();
        _wrongTimer = Timer(const Duration(milliseconds: 1600), () {
          if (mounted) setState(() => _wrong = null);
        });
    }
  }

  /// „Ces (♭4)“, der gesuchte Ton.
  String _name(PlayRun run) {
    final step = run.stepAt(run.index);
    final note = noteName(run.scale.notes[step], _s.naming);
    return '$note (${intervalLabel(run.scale.intervals[step])})';
  }

  void _skip() {
    if (_finished || _between) return;
    setState(() {
      _run.skip();
      _show = false;
      _wrong = null;
      _message = '';
    });
    if (_run.done) _close();
  }

  /// Ein Durchgang ist fertig: merken, dann die nächste Tonart oder Schluss.
  void _close() {
    final run = _run;
    for (final e in run.steps.entries) {
      _state.recordPractice(PracticeProgress.stepKey('play', run.scale.type, run.pattern, e.key), correct: e.value);
    }
    _between = true;
    final last = _key + 1 >= _runs.length;
    _message = run.missed.isEmpty ? tr('Alles richtig.', 'All correct.') : tr('Geschafft.', 'Done.');
    _advance = Timer(Duration(milliseconds: last ? 900 : 1600), () {
      if (!mounted) return;
      setState(() {
        if (last) {
          _finished = true;
          _sounding = null;
        } else {
          _key++;
          _open();
        }
      });
      if (last) _ear.stop(this);
    });
  }

  void _tap(FretPosition p) {
    // Zum Vergleichen anhören. Solange der Ton klingt, zählt nichts.
    Sounds.instance.pluck(_s.guitar.midiAt(p));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (_finished && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space)) {
      setState(_begin);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------- Aufbau ----------

  @override
  Widget build(BuildContext context) {
    ProvaScope.of(context);
    final compact = context.compact;
    final run = _run;
    final keys = _runs.length;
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
                  PageHeader(
                    title: _title(),
                    subtitle: _subtitle(),
                    close: true,
                    trailing: [
                      if (!_finished) ...[
                        if (_ear.isOn)
                          Tooltip(message: tr('Prova hört zu', 'Prova is listening'), child: const MicSign(on: true)),
                        RoundCount(
                          text: keys > 1
                              ? tr('Tonart ${_key + 1} von $keys', 'Key ${_key + 1} of $keys')
                              : tr(
                                  '${min(run.index + 1, run.midis.length)} von ${run.midis.length}',
                                  '${min(run.index + 1, run.midis.length)} of ${run.midis.length}',
                                ),
                          value: (_key + run.index / run.midis.length) / keys,
                        ),
                      ],
                    ],
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final foot = compact ? 48.0 : 96.0;
                        final gap = compact ? 4.0 : 28.0;
                        final ratio = compact ? 0.243 : BoardGeometry.heightRatio;
                        final wood = min(
                          c.maxWidth * ratio,
                          max(110.0, c.maxHeight - foot - gap - BoardGeometry.numbersHeight - (compact ? 2 : 24)),
                        );
                        final board = SizedBox(height: wood + BoardGeometry.numbersHeight, child: _board());
                        final bottom = SizedBox(
                          height: foot,
                          child: Align(alignment: Alignment.topLeft, child: _foot()),
                        );
                        if (compact) {
                          return Column(
                            children: [
                              Expanded(child: Center(child: board)),
                              SizedBox(height: gap),
                              bottom,
                            ],
                          );
                        }
                        return Center(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                board,
                                SizedBox(height: gap),
                                bottom,
                              ],
                            ),
                          ),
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

  String _title() {
    if (_finished) {
      final all = _runs.fold(0, (a, r) => a + r.midis.length);
      final good = all - _runs.fold(0, (a, r) => a + r.missed.length);
      return tr('$good von $all Tönen auf Anhieb richtig', '$good of $all notes right first time');
    }
    final name = ScaleText.full(_run.scale, _s.naming);
    return tr('Spiel $name', 'Play $name');
  }

  String _subtitle() {
    if (_finished) {
      final unsure = <String>{
        for (final r in _runs)
          for (final e in r.steps.entries)
            if (!e.value) e.key == 0 ? tr('Grundton', 'root') : intervalLabel(r.scale.intervals[e.key]),
      }.toList();
      if (unsure.isEmpty) {
        return tr(
          'Alles sitzt. Zeit für die nächste Lage oder Tonleiter.',
          'All secure. Time for the next position or scale.',
        );
      }
      final list = PracticeText.list(unsure);
      return tr('Noch unsicher: $list.', 'Still unsure: $list.');
    }
    final pattern = _run.pattern;
    final where = pattern == null
        ? tr('Eine Oktave ab dem tiefsten Grundton', 'One octave from the lowest root')
        : pattern.name;
    return tr('$where, hinauf und wieder hinunter.', '$where, up and back down.');
  }

  String _hint() {
    if (_ear.isStarting) return tr('Das Mikrofon wird eingeschaltet.', 'Switching on the microphone.');
    if (_between) return _message;
    if (_message.isNotEmpty) return _message;
    final run = _run;
    if (!_s.practiceByHeart || _show) {
      return run.index == 0
          ? tr('Beginne mit ${_name(run)}.', 'Start with ${_name(run)}.')
          : tr('Als Nächstes ${_name(run)}.', 'Next: ${_name(run)}.');
    }
    if (run.index == 0) return tr('Beginne mit ${_name(run)}.', 'Start with ${_name(run)}.');
    return run.goingDown ? tr('Jetzt wieder hinunter.', 'Now back down.') : tr('Weiter hinauf.', 'Keep going up.');
  }

  String _dotLabel(Scale scale, int step) => switch (_s.labels) {
    LabelMode.names => noteName(scale.notes[step], _s.naming),
    LabelMode.intervals => intervalLabel(scale.intervals[step]),
    LabelMode.degrees => '${step + 1}',
  };

  Widget _board() {
    final run = _run;
    final guitar = _s.guitar;
    final scale = run.scale;
    // Was schon gespielt ist, steht voll da. Der gesuchte Ton ist ein leerer
    // Ring, was noch kommt, ist blass (auswendig: nicht zu sehen). Auf dem
    // Rückweg geht es von vorne los.
    final from = run.goingDown ? run.up.length - 1 : 0;
    final played = {for (var i = from; i < min(run.index, run.midis.length); i++) run.midis[i]};
    final help = !_s.practiceByHeart;
    final dots = <BoardDot>[];
    for (final midi in run.up) {
      final step = scale.indexOf(mod(midi, 12))!;
      final DotKind kind;
      if (played.contains(midi) || _finished || run.done) {
        kind = step == 0 ? DotKind.root : DotKind.note;
      } else if (midi == run.target && (help || _show || run.index == 0)) {
        kind = DotKind.revealed;
      } else if (help) {
        kind = DotKind.faded;
      } else {
        continue;
      }
      for (final p in run.positions(midi)) {
        dots.add(BoardDot(p, _dotLabel(scale, step), kind));
      }
    }
    final wrong = _wrong;
    if (wrong != null) {
      final label = _s.labels == LabelMode.names
          ? PracticeText.noteOf(scale, mod(wrong, 12), _s.naming)
          : PracticeText.intervalOf(scale, mod(wrong, 12));
      for (final p in run.positions(wrong)) {
        dots.removeWhere((d) => d.position == p);
        dots.add(BoardDot(p, label, DotKind.wrong));
      }
    }
    return Fretboard(
      guitar: guitar,
      dots: dots,
      naming: _s.naming,
      leftHanded: _s.leftHanded,
      lowStringOnTop: _s.lowStringOnTop,
      windowFrom: run.pattern?.from,
      windowTo: run.pattern?.to,
      sounding: _sounding == null ? const {} : run.positions(_sounding!).toSet(),
      onTap: _tap,
    );
  }

  Widget _foot() {
    final compact = context.compact;
    final h = compact ? 34.0 : 40.0;
    if (_finished) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ProvaButton(label: tr('Nochmals', 'Again'), solid: true, height: h, onTap: () => setState(_begin)),
          SizedBox(width: compact ? 8 : 12),
          ProvaButton(label: tr('Fertig', 'Done'), height: h, onTap: () => Navigator.of(context).pop()),
        ],
      );
    }
    final problem = _ear.problem;
    if (problem != null) return MicHelpPanel(problem: problem, onRetry: () => _ear.start(this));
    return SizedBox(
      height: compact ? 42 : h,
      child: Row(
        children: [
          Expanded(
            child: Text(
              _hint(),
              maxLines: compact ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: body(compact ? 13.5 : 16, weight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 12),
          if (!_between) ProvaButton(label: tr('Überspringen', 'Skip'), height: h, onTap: _skip),
        ],
      ),
    );
  }
}
