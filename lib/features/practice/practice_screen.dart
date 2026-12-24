import 'dart:async';
import 'dart:math' show min, max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/audio/sounds.dart';
import '../../core/music/compare.dart';
import '../../core/music/guitar.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/scales.dart';
import '../../core/practice/progress.dart';
import '../../core/practice/round.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/controls.dart';
import '../../widgets/fretboard.dart';
import '../../widgets/visuals.dart';
import '../explore/scale_text.dart';
import 'practice_text.dart';

/// Eine Runde einer Übung: Frage als Titel, Griffbrett in der Mitte, darunter
/// die Rückmeldung.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key, required this.exercise, this.round});
  final Exercise exercise;

  /// Für Tests: eine vorbereitete Runde.
  final PracticeRound? round;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

/// Antworten, auf die es ankommt: was gefragt war und ob es stimmte.
typedef _Result = ({String label, bool correct});

class _PracticeScreenState extends State<PracticeScreen> {
  late PracticeRound _round;
  late Question _q;
  int _index = 0;
  bool _finished = false;

  /// Ist die Frage beantwortet (gelöst oder aufgelöst)?
  bool _done = false;

  /// Aufgelöst oder falsch geantwortet: Dann geht es erst auf Knopfdruck weiter.
  bool _waits = false;

  final _found = <FretPosition>{};

  /// Stellen, bei denen vorher danebengetippt wurde.
  final _missed = <FretPosition>{};
  bool _slipped = false;
  FretPosition? _wrong;
  ScaleType? _answer;
  String _message = '';
  final _results = <_Result>[];

  Set<FretPosition> _sounding = const {};
  int _run = 0;
  Timer? _clear, _wrongTimer, _advance;
  final _focus = FocusNode(debugLabel: 'Übung');

  ProvaState get _state => ProvaScope.read(context);
  ProvaSettings get _s => _state.settings;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _start(widget.round);
  }

  @override
  void dispose() {
    _run++;
    _clear?.cancel();
    _wrongTimer?.cancel();
    _advance?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _start([PracticeRound? round]) {
    _round = round ?? PracticeRound(widget.exercise, _s, _state.progress);
    _index = 0;
    _finished = false;
    _results.clear();
    _ask();
  }

  void _ask() {
    _run++;
    _advance?.cancel();
    _wrongTimer?.cancel();
    _q = _round.question(_index);
    _done = false;
    _waits = false;
    _found.clear();
    _missed.clear();
    _slipped = false;
    _wrong = null;
    _answer = null;
    _message = '';
    _sounding = const {};
    if (_q is NameQuestion && _s.practiceHear) _playScale(delay: 350);
  }

  void _next() {
    _advance?.cancel();
    if (_finished) return;
    setState(() {
      if (_index + 1 >= _round.length) {
        _finished = true;
        _run++;
        _sounding = const {};
      } else {
        _index++;
        _ask();
      }
    });
  }

  // ---------- Klang ----------

  void _sound(int midi, Set<FretPosition> at) {
    Sounds.instance.pluck(midi);
    _clear?.cancel();
    setState(() => _sounding = at);
    _clear = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _sounding = const {});
    });
  }

  /// Tonleitern eine Oktave hinauf spielen, mit Pause dazwischen. Auf dem
  /// Griffbrett leuchten die Töne erst, wenn die Antwort da ist.
  Future<void> _playScale({int delay = 0, ScaleType? then}) async {
    final id = ++_run;
    if (!_s.sound) return;
    await Future<void>.delayed(Duration(milliseconds: delay));
    final guitar = _s.guitar;
    final root = 45 + mod(_q.scale.root.pitchClass - 9, 12);
    for (final type in [_q.scale.type, ?then]) {
      for (final semitones in [...type.intervals.map((i) => i.semitones), 12]) {
        if (!mounted || id != _run) return;
        final midi = root + semitones;
        _sound(midi, _done ? guitar.positionsOfMidi(midi).toSet() : const {});
        await Future<void>.delayed(const Duration(milliseconds: 360));
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  // ---------- Antworten ----------

  Set<FretPosition> get _targets => switch (_q) {
    GapQuestion q => q.hidden,
    FindQuestion q => q.targets,
    NameQuestion _ => const {},
  };

  void _tap(FretPosition p) {
    if (_finished || _q is NameQuestion) return;
    final guitar = _s.guitar;
    final pattern = _q.pattern;
    // Nur in der Lage zählt ein Tippen. In einem Muster mit festen Stellen
    // gilt sein ganzer Bereich, sonst wäre jeder Fehler verraten.
    if (pattern != null && (p.fret < pattern.from || p.fret > pattern.to)) return;
    final at = {p};
    if (_done) {
      if (_q.cells.containsKey(p)) _sound(guitar.midiAt(p), at);
      return;
    }
    if (_targets.contains(p)) {
      setState(() {
        _found.add(p);
        _wrong = null;
      });
      _sound(guitar.midiAt(p), at);
      if (_found.length == _targets.length) {
        _solve(revealed: false);
      } else {
        setState(() => _message = '');
      }
      return;
    }
    _sound(guitar.midiAt(p), at);
    // Ein sichtbarer Ton: nur anhören, kein Fehler.
    if (_visible(p)) return;
    final pc = guitar.pitchClassAt(p);
    setState(() {
      _slipped = true;
      _wrong = p;
      _message = _wrongMessage(p, pc);
      // Beim Lückenfüllen gilt der Fehler dem nächstliegenden fehlenden Ton.
      if (_q is GapQuestion) {
        final rest = _targets.difference(_found).toList()..sort((a, b) => _distance(a, p).compareTo(_distance(b, p)));
        _missed.add(rest.first);
      }
    });
    _wrongTimer?.cancel();
    _wrongTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _wrong = null);
    });
  }

  static int _distance(FretPosition a, FretPosition b) => (a.string - b.string).abs() * 3 + (a.fret - b.fret).abs();

  /// Steht an der Stelle schon ein Punkt?
  bool _visible(FretPosition p) => switch (_q) {
    GapQuestion q => q.cells.containsKey(p) && (!q.hidden.contains(p) || _found.contains(p)),
    FindQuestion q => _found.contains(p) || (q.step != 0 && q.cells[p] == 0),
    NameQuestion _ => true,
  };

  String _wrongMessage(FretPosition p, int pc) {
    final scale = _q.scale;
    final note = PracticeText.noteOf(scale, pc, _s.naming);
    if (_q is GapQuestion) {
      // Bei „drei Töne pro Saite“ kann der Ton stimmen, aber die Stelle nicht.
      if (scale.contains(pc)) {
        return tr(
          '$note stimmt, gehört hier aber auf eine andere Saite.',
          '$note is right, but belongs on another string here.',
        );
      }
      final name = ScaleText.full(scale, _s.naming);
      return tr('$note gehört nicht zu $name.', '$note isn’t in $name.');
    }
    if (scale.indexOf(pc) == (_q as FindQuestion).step) {
      return tr('Der Ton stimmt, liegt hier aber ausserhalb des Musters.', 'Right note, but outside this pattern.');
    }
    final what = _s.practiceAskNames ? note : _theInterval(PracticeText.intervalOf(scale, pc));
    return tr('Das ist $what.', 'That’s $what.');
  }

  static String _theInterval(String label) =>
      label == '1' ? tr('der Grundton', 'the root') : tr('die $label', 'the $label');

  void _reveal() => _solve(revealed: true);

  void _solve({required bool revealed}) {
    final q = _q;
    final scale = q.scale;
    final pattern = q.pattern!;
    _wrongTimer?.cancel();
    setState(() {
      _wrong = null;
      _done = true;
      _waits = revealed;
      switch (q) {
        case GapQuestion():
          // Jede Lücke zählt einzeln. Derselbe Ton kann zweimal fehlen: Dann
          // zählt er im Fortschritt nur als sicher, wenn beide stimmten.
          final ok = <int, bool>{};
          for (final p in q.hidden) {
            final good = _found.contains(p) && !_missed.contains(p);
            final step = q.cells[p]!;
            ok[step] = (ok[step] ?? true) && good;
            _results.add((label: _stepLabel(scale, step), correct: good));
          }
          for (final e in ok.entries) {
            _state.recordPractice(PracticeProgress.stepKey('gaps', scale.type, pattern, e.key), correct: e.value);
          }
          _message = revealed
              ? tr('Hier lagen sie.', 'This is where they were.')
              : (_missed.isEmpty
                    ? tr('Alle gefunden.', 'All found.')
                    : tr('Jetzt sind alle da.', 'That’s all of them.'));
        case FindQuestion():
          final good = !revealed && !_slipped;
          _results.add((label: _stepLabel(scale, q.step), correct: good));
          _state.recordPractice(PracticeProgress.stepKey('find', scale.type, pattern, q.step), correct: good);
          final note = noteName(scale.notes[q.step], _s.naming);
          final interval = _theInterval(intervalLabel(scale.intervals[q.step]));
          _message = q.step == 0
              ? tr('Der Grundton ist $note.', 'The root is $note.')
              : (_s.practiceAskNames
                    ? tr('$note ist $interval.', '$note is $interval.')
                    : tr('Hier ist $interval ein $note.', 'Here $interval is $note.'));
        case NameQuestion():
          break;
      }
    });
    if (!revealed) _advance = Timer(const Duration(milliseconds: 1500), _next);
  }

  /// So heisst ein Ton in der Auswertung.
  String _stepLabel(Scale scale, int step) => _s.practiceAskNames && !_round.allKeys
      ? noteName(scale.notes[step], _s.naming)
      : (step == 0 ? tr('Grundton', 'root') : intervalLabel(scale.intervals[step]));

  void _choose(ScaleType t) {
    final q = _q;
    if (q is! NameQuestion || _done) return;
    final good = t.id == q.scale.type.id;
    _run++;
    _state.recordPractice(PracticeProgress.nameKey(q.scale.type, hear: _s.practiceHear), correct: good);
    setState(() {
      _answer = t;
      _done = true;
      _waits = !good;
      _results.add((label: q.scale.type.shortName, correct: good));
      if (good) {
        _message = '${q.scale.type.shortName}: ${q.scale.type.formulaLabel}';
      } else {
        final cmp = ScaleComparison(q.scale, Scale(q.scale.root, t));
        _message = tr(
          'Es war ${q.scale.type.shortName}. Anders als ${t.shortName}: ${cmp.summary()}.',
          'It was ${q.scale.type.shortName}. Unlike ${t.shortName}: ${cmp.summary()}.',
        );
      }
    });
    if (good) _advance = Timer(const Duration(milliseconds: 1900), _next);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      if (_finished) {
        setState(_start);
      } else if (_done) {
        _next();
      } else if (_q is NameQuestion && _s.practiceHear) {
        _playScale();
      }
      return KeyEventResult.handled;
    }
    final n = int.tryParse(e.character ?? '');
    final q = _q;
    if (q is NameQuestion && n != null && n >= 1 && n <= q.options.length) {
      _choose(q.options[n - 1]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------- Aufbau ----------

  @override
  Widget build(BuildContext context) {
    ProvaScope.of(context);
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
                  PageHeader(
                    title: _title(),
                    subtitle: _subtitle(),
                    close: true,
                    trailing: [
                      if (!_finished)
                        RoundCount(
                          text: tr('${_index + 1} von ${_round.length}', '${_index + 1} of ${_round.length}'),
                          value: (_index + (_done ? 1 : 0)) / _round.length,
                        ),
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
      final good = _results.where((r) => r.correct).length;
      return tr('$good von ${_results.length} auf Anhieb richtig', '$good of ${_results.length} right first time');
    }
    switch (_q) {
      case GapQuestion():
        return tr('Welche Töne fehlen?', 'Which notes are missing?');
      case FindQuestion q:
        if (_s.practiceAskNames) {
          final note = noteName(q.scale.notes[q.step], _s.naming);
          return tr('Wo liegt $note?', 'Where is $note?');
        }
        return tr(
          'Wo liegt ${_theInterval(intervalLabel(q.scale.intervals[q.step]))}?',
          'Where is ${_theInterval(intervalLabel(q.scale.intervals[q.step]))}?',
        );
      case NameQuestion():
        return _s.practiceHear
            ? tr('Welche Tonleiter klingt hier?', 'Which scale is this?')
            : tr('Welche Tonleiter siehst du?', 'Which scale do you see?');
    }
  }

  String _subtitle() {
    if (_finished) {
      final unsure = {
        for (final r in _results)
          if (!r.correct) r.label,
      }.toList();
      if (unsure.isEmpty) {
        return tr(
          'Alles sitzt. Zeit für die nächste Lage oder Tonleiter.',
          'All secure. Time for the next position or scale.',
        );
      }
      final list = PracticeText.list(unsure);
      return tr(
        'Noch unsicher: $list. Das kommt beim nächsten Mal öfter dran.',
        'Still unsure: $list. You’ll see more of that next time.',
      );
    }
    final q = _q;
    if (q is NameQuestion) {
      final root = noteName(q.scale.root, _s.naming);
      return tr('Der Grundton ist $root.', 'The root is $root.');
    }
    final where = '${ScaleText.full(q.scale, _s.naming)}, ${q.pattern!.name}.';
    if (_done) return where;
    final left = _targets.length - _found.length;
    final rest = q is GapQuestion
        ? (left == 1 ? tr('Noch ein Ton.', 'One note to go.') : tr('Noch $left Töne.', '$left notes to go.'))
        : (left == 1 ? tr('Noch eine Stelle.', 'One place to go.') : tr('Noch $left Stellen.', '$left places to go.'));
    return '$where $rest';
  }

  /// Beschriftung der Punkte. Beim Finden steht das andere: Gefragt ist die
  /// ♭5, im Punkt steht Des. So lernt man beides zusammen.
  String _dotLabel(Scale scale, int step) {
    final names = switch (_q) {
      GapQuestion() => _s.labels == LabelMode.names,
      FindQuestion() => !_s.practiceAskNames,
      NameQuestion() => false,
    };
    if (names) return noteName(scale.notes[step], _s.naming);
    if (_q is GapQuestion && _s.labels == LabelMode.degrees) return '${step + 1}';
    return intervalLabel(scale.intervals[step]);
  }

  Widget _board() {
    final q = _q;
    final guitar = _s.guitar;
    final scale = q.scale;
    final dots = <BoardDot>[];
    final naming = _s.naming;
    if (!(q is NameQuestion && _s.practiceHear && !_done) || _finished) {
      for (final e in q.cells.entries) {
        final step = e.value;
        final kind = step == 0 ? DotKind.root : DotKind.note;
        var label = _dotLabel(scale, step);
        var show = true;
        var as = kind;
        if (!_finished) {
          switch (q) {
            case GapQuestion():
              if (q.hidden.contains(e.key) && !_found.contains(e.key)) {
                show = _done;
                as = DotKind.revealed;
              }
            case FindQuestion():
              if (step == q.step) {
                if (!_found.contains(e.key)) {
                  show = _done;
                  as = DotKind.revealed;
                }
              } else {
                show = step == 0;
              }
            case NameQuestion():
              if (!_done) label = '';
          }
        }
        if (show) dots.add(BoardDot(e.key, label, as));
      }
    }
    final wrong = _wrong;
    if (wrong != null) {
      final pc = guitar.pitchClassAt(wrong);
      dots.add(
        BoardDot(
          wrong,
          q is FindQuestion && !_s.practiceAskNames
              ? PracticeText.intervalOf(scale, pc)
              : PracticeText.noteOf(scale, pc, naming),
          DotKind.wrong,
        ),
      );
    }
    return Fretboard(
      guitar: guitar,
      dots: dots,
      naming: naming,
      leftHanded: _s.leftHanded,
      lowStringOnTop: _s.lowStringOnTop,
      windowFrom: q.pattern?.from,
      windowTo: q.pattern?.to,
      sounding: _sounding,
      onTap: q is NameQuestion ? null : _tap,
    );
  }

  Widget _foot() {
    final compact = context.compact;
    final h = compact ? 34.0 : 40.0;
    if (_finished) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ProvaButton(label: tr('Nochmals', 'Again'), solid: true, height: h, onTap: () => setState(_start)),
          SizedBox(width: compact ? 8 : 12),
          ProvaButton(label: tr('Fertig', 'Done'), height: h, onTap: () => Navigator.of(context).pop()),
        ],
      );
    }
    final q = _q;
    final message = Text(
      _message,
      maxLines: compact ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: body(compact ? 13.5 : 16, weight: FontWeight.w500),
    );
    if (q is NameQuestion) {
      final again = _s.practiceHear
          ? ProvaButton(
              label: _done && _answer!.id != q.scale.type.id
                  ? tr('Beide anhören', 'Play both')
                  : tr('Nochmals', 'Again'),
              icon: Icons.play_arrow_rounded,
              height: h,
              onTap: () => _playScale(then: _done && _answer!.id != q.scale.type.id ? _answer : null),
            )
          : null;
      // Nach einer falschen Antwort weicht die Auswahl der Erklärung.
      if (_done && _waits && compact) {
        return Row(
          children: [
            Expanded(child: message),
            const SizedBox(width: 8),
            if (again != null) ...[again, const SizedBox(width: 8)],
            ProvaButton(label: tr('Weiter', 'Next'), solid: true, height: h, onTap: _next),
          ],
        );
      }
      final options = Row(
        children: [
          if (again != null && (compact || !_done)) ...[again, SizedBox(width: compact ? 8 : 16)],
          for (final (i, t) in q.options.indexed) ...[
            if (i > 0) SizedBox(width: compact ? 6 : 10),
            Expanded(
              child: _Option(
                label: t.shortName,
                height: h,
                state: !_done
                    ? _OptionState.open
                    : (t.id == q.scale.type.id
                          ? _OptionState.right
                          : (t.id == _answer?.id ? _OptionState.wrong : _OptionState.other)),
                onTap: _done ? null : () => _choose(t),
              ),
            ),
          ],
        ],
      );
      if (compact) return options;
      return Column(
        children: [
          options,
          const SizedBox(height: 16),
          SizedBox(
            height: 40,
            child: _done
                ? Row(
                    children: [
                      Expanded(child: message),
                      if (_waits) ...[
                        if (again != null) ...[again, const SizedBox(width: 12)],
                        ProvaButton(label: tr('Weiter', 'Next'), solid: true, height: h, onTap: _next),
                      ],
                    ],
                  )
                : null,
          ),
        ],
      );
    }
    return SizedBox(
      height: compact ? 42 : h,
      child: Row(
        children: [
          Expanded(child: message),
          const SizedBox(width: 12),
          if (!_done)
            ProvaButton(label: tr('Auflösen', 'Show me'), height: h, onTap: _reveal)
          else if (_waits)
            ProvaButton(label: tr('Weiter', 'Next'), solid: true, height: h, onTap: _next),
        ],
      ),
    );
  }
}

/// „3 von 10“ mit einem feinen Balken.
class RoundCount extends StatelessWidget {
  const RoundCount({super.key, required this.text, required this.value});
  final String text;

  /// Füllung des Balkens, 0 bis 1.
  final double value;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return SizedBox(
      width: compact ? 84 : 120,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(height: compact ? 0 : 4),
          Text(
            text,
            maxLines: 1,
            style: body(compact ? 12.5 : 14, color: ProvaColors.muted, weight: FontWeight.w500),
          ),
          SizedBox(height: compact ? 5 : 7),
          Meter(value: value),
        ],
      ),
    );
  }
}

/// Feiner Balken, neutral.
class Meter extends StatelessWidget {
  const Meter({super.key, required this.value, this.height = 3});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: Container(
      height: height,
      color: ProvaColors.isDark ? ProvaColors.track : const Color(0xFFD5D8E0),
      alignment: Alignment.centerLeft,
      child: AnimatedFractionallySizedBox(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        widthFactor: value.clamp(0.0, 1.0),
        child: Container(color: ProvaColors.ink),
      ),
    ),
  );
}

enum _OptionState { open, right, wrong, other }

/// Eine Antwort beim Erkennen.
class _Option extends StatelessWidget {
  const _Option({required this.label, required this.height, required this.state, required this.onTap});
  final String label;
  final double height;
  final _OptionState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final right = state == _OptionState.right, wrong = state == _OptionState.wrong;
    final fg = right ? ProvaColors.background : (state == _OptionState.other ? ProvaColors.muted : ProvaColors.ink);
    return Pressable(
      onTap: onTap,
      label: right ? tr('$label, richtig', '$label, correct') : (wrong ? tr('$label, falsch', '$label, wrong') : label),
      radius: 10,
      hitHeight: compact ? 42 : height,
      builder: (context, active) => Container(
        height: height,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: right ? ProvaColors.ink : (active ? ProvaColors.chosen : ProvaColors.cardHigh),
          border: Border.all(color: wrong ? ProvaColors.wrong : Colors.transparent, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (right || wrong) ...[
              Icon(right ? Icons.check_rounded : Icons.close_rounded, size: 16, color: wrong ? ProvaColors.wrong : fg),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: body(compact ? 13 : 15, color: fg, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
