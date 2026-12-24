import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/music/names.dart';
import '../../core/music/patterns.dart';
import '../../core/practice/progress.dart';
import '../../core/practice/round.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';
import '../explore/explore_widgets.dart';
import '../explore/pickers.dart';
import 'play_screen.dart';
import 'practice_screen.dart';
import 'practice_text.dart';

/// Üben: womit (Tonleiter, Lage, Tonarten), dann die drei Übungen und wie
/// sicher die Lagen schon sind.
class PracticeHome extends StatelessWidget {
  const PracticeHome({super.key});

  Future<void> _root(BuildContext context, ProvaState state) async {
    final s = state.settings;
    final n = await pickRoot(context, current: s.root, type: s.scaleType, naming: s.naming);
    if (n != null) state.setRoot(n);
  }

  Future<void> _scale(BuildContext context, ProvaState state) async {
    final id = await pickScale(context, currentId: state.settings.scaleId);
    if (id != null) state.setScale(id);
  }

  Future<void> _position(BuildContext context, ProvaState state) async {
    final s = state.settings;
    final c = await pickPattern(
      context,
      kind: s.positionKind,
      currentId: s.pattern?.id,
      scale: s.scale,
      guitar: s.guitar,
    );
    if (c != null) state.setPattern(c.kind, c.id);
  }

  Future<void> _clear(BuildContext context, ProvaState state) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Fortschritt löschen?', 'Delete your progress?')),
        content: Text(
          tr(
            'Alles, was Prova sich beim Üben gemerkt hat, ist dann weg. Das lässt sich nicht rückgängig machen.',
            'Everything Prova has remembered from practising will be gone. This can’t be undone.',
          ),
          style: body(15),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Behalten', 'Keep'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Löschen', 'Delete'))),
        ],
      ),
    );
    if (yes == true) state.clearProgress();
  }

  @override
  Widget build(BuildContext context) {
    final state = ProvaScope.of(context);
    final s = state.settings;
    final compact = context.compact;
    final root = noteName(s.root, s.naming);
    final style = display(compact ? 15 : 18, weight: FontWeight.w600);
    final selection = Wrap(
      spacing: compact ? 4 : 8,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Transform.translate(
          offset: const Offset(-8, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PickerText(
                text: root,
                style: style,
                hitHeight: compact ? 42 : 0,
                label: tr('Grundton wählen, jetzt $root', 'Choose the root, now $root'),
                onTap: () => _root(context, state),
              ),
              Flexible(
                child: PickerText(
                  text: s.scaleType.shortName,
                  style: style,
                  hitHeight: compact ? 42 : 0,
                  label: tr(
                    'Tonleiter wählen, jetzt ${s.scaleType.shortName}',
                    'Choose the scale, now ${s.scaleType.shortName}',
                  ),
                  onTap: () => _scale(context, state),
                ),
              ),
              PickerText(
                text: PositionStepper.nameOf(s.pattern),
                style: style.copyWith(color: ProvaColors.muted),
                hitHeight: compact ? 42 : 0,
                label: tr('Lage wählen', 'Choose a position'),
                onTap: () => _position(context, state),
              ),
            ],
          ),
        ),
        Segments<bool>(
          values: const [false, true],
          labelOf: (all) => all ? tr('Durch alle Tonarten', 'Through all keys') : tr('Nur in $root', 'Only in $root'),
          selected: s.practiceAllKeys,
          onChanged: (v) => state.update((x) => x.practiceAllKeys = v),
        ),
      ],
    );
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: context.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(title: tr('Üben', 'Practise')),
                SizedBox(height: compact ? 2 : 28),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      selection,
                      SizedBox(height: compact ? 2 : 16),
                      for (final e in Exercise.values) ...[
                        Divider(height: 1, color: ProvaColors.line),
                        _ExerciseRow(exercise: e, state: state),
                      ],
                      Divider(height: 1, color: ProvaColors.line),
                      SizedBox(height: compact ? 14 : 28),
                      _Positions(state: state),
                      if (!state.progress.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 20, bottom: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: LinkText(
                              tr('Fortschritt löschen', 'Delete progress'),
                              size: 13,
                              onTap: () => _clear(context, state),
                            ),
                          ),
                        ),
                    ],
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

/// Eine Übung: Name, ein Satz dazu, was sich einstellen lässt, wie weit du
/// bist, und los.
class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.exercise, required this.state});
  final Exercise exercise;
  final ProvaState state;

  String _progress(ProvaSettings s) {
    final p = state.progress;
    if (exercise == Exercise.name) {
      final all = PracticeRound.pool(s);
      final good = all.where((t) => p.isSecure(PracticeProgress.nameKey(t, hear: s.practiceHear))).length;
      return tr('$good von ${all.length} sitzen', '$good of ${all.length} secure');
    }
    final pattern = s.pattern;
    if (pattern != null || exercise == Exercise.play) {
      final (good, all, seen) = p.stepsIn(exercise.name, s.scaleType, pattern);
      if (!seen) return tr('Noch nie geübt', 'Not practised yet');
      return tr('$good von $all Tönen sitzen', '$good of $all notes secure');
    }
    final positions = Patterns.frets(s.guitar);
    var good = 0;
    var any = false;
    for (final q in positions) {
      final (g, all, seen) = p.stepsIn(exercise.name, s.scaleType, q);
      if (g == all) good++;
      any = any || seen;
    }
    if (!any) return tr('Noch nie geübt', 'Not practised yet');
    return tr('$good von ${positions.length} Lagen sitzen', '$good of ${positions.length} positions secure');
  }

  @override
  Widget build(BuildContext context) {
    final s = state.settings;
    final compact = context.compact;
    final silent = exercise == Exercise.name && s.practiceHear && !s.sound;
    final progress = Text(_progress(s), style: body(compact ? 12.5 : 13.5, color: ProvaColors.muted));
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (compact)
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(PracticeText.title(exercise), style: display(15, weight: FontWeight.w600)),
              progress,
            ],
          )
        else
          Text(PracticeText.title(exercise), style: display(18, weight: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(PracticeText.what(exercise), style: body(compact ? 13 : 14, color: ProvaColors.muted)),
        if (silent)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              children: [
                Text(tr('Der Ton ist ausgeschaltet.', 'Sound is off.'), style: body(compact ? 13 : 14)),
                LinkText(
                  tr('Ton einschalten', 'Turn sound on'),
                  size: compact ? 13 : 14,
                  onTap: () => state.update((x) => x.sound = true),
                ),
              ],
            ),
          ),
      ],
    );
    final options = <Widget>[
      if (exercise == Exercise.find)
        Segments<bool>(
          values: const [false, true],
          labelOf: (names) => names ? tr('Noten', 'Notes') : tr('Intervalle', 'Intervals'),
          selected: s.practiceAskNames,
          onChanged: (v) => state.update((x) => x.practiceAskNames = v),
        ),
      if (exercise == Exercise.play)
        Segments<bool>(
          values: const [false, true],
          labelOf: (heart) => heart ? tr('Auswendig', 'By heart') : tr('Mit Tönen', 'With notes'),
          selected: s.practiceByHeart,
          onChanged: (v) => state.update((x) => x.practiceByHeart = v),
        ),
      if (exercise == Exercise.name) ...[
        Segments<bool>(
          values: const [true, false],
          labelOf: (hear) => hear ? tr('Hören', 'Listen') : tr('Sehen', 'Look'),
          selected: s.practiceHear,
          onChanged: (v) => state.update((x) => x.practiceHear = v),
        ),
        Segments<bool>(
          values: const [false, true],
          labelOf: (all) => all ? tr('Alle', 'All') : tr('Bekannte', 'Common'),
          selected: s.practiceAllScales,
          onChanged: (v) => state.update((x) => x.practiceAllScales = v),
        ),
      ],
    ];
    final start = ProvaButton(
      label: tr('Starten', 'Start'),
      tooltip: tr('${PracticeText.title(exercise)} starten', 'Start: ${PracticeText.title(exercise)}'),
      height: compact ? 32 : 36,
      onTap: silent
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => exercise == Exercise.play ? const PlayScreen() : PracticeScreen(exercise: exercise),
              ),
            ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 8 : 20),
      child: LayoutBuilder(
        builder: (context, c) {
          if (compact && c.maxWidth >= 560) {
            return Row(
              children: [
                Expanded(child: text),
                for (final o in options) Padding(padding: const EdgeInsets.only(left: 8), child: o),
                const SizedBox(width: 12),
                start,
              ],
            );
          }
          if (c.maxWidth < 940) {
            return Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      text,
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [...options, if (!compact) progress],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                start,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              for (final o in options) Padding(padding: const EdgeInsets.only(left: 12), child: o),
              SizedBox(
                width: 190,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: progress),
              ),
              start,
            ],
          );
        },
      ),
    );
  }
}

/// Wie sicher die Lagen dieser Tonleiter sind. Antippen wählt die Lage.
class _Positions extends StatelessWidget {
  const _Positions({required this.state});
  final ProvaState state;

  @override
  Widget build(BuildContext context) {
    final s = state.settings;
    final compact = context.compact;
    final all = Patterns.of(s.positionKind, s.scale, s.guitar);
    if (all.isEmpty) return const SizedBox.shrink();
    final current = s.pattern;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('So sicher bist du in ${s.scaleType.shortName}', 'How secure you are in ${s.scaleType.shortName}'),
          style: body(compact ? 13 : 14, color: ProvaColors.muted),
        ),
        SizedBox(height: compact ? 6 : 10),
        Transform.translate(
          offset: const Offset(-10, 0),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final p in all)
                Builder(
                  builder: (context) {
                    final strength = state.progress.strengthOf(s.scaleType, p);
                    final percent = (strength * 100).round();
                    return Pressable(
                      onTap: () => state.setPattern(s.positionKind, p == current ? null : p.id),
                      selected: p == current,
                      label: tr('${p.name}, $percent Prozent sicher', '${p.name}, $percent percent secure'),
                      radius: 10,
                      builder: (context, active) => Container(
                        width: 88,
                        padding: const EdgeInsets.fromLTRB(10, 9, 10, 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: p == current
                              ? ProvaColors.chosen
                              : (active ? ProvaColors.cardHigh : Colors.transparent),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name, maxLines: 1, style: body(13.5, weight: FontWeight.w600)),
                            const SizedBox(height: 7),
                            Meter(value: strength, height: 4),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
