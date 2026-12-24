import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/band/groove.dart';
import '../../core/band/progressions.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';
import '../explore/pickers.dart';
import 'band_text.dart';
import 'band_widgets.dart';

/// Die Band einstellen. Alles gilt sofort, auch während sie spielt.
Future<void> showBandSheet(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) =>
      PickerDialog(title: tr('Band einstellen', 'Set up the band'), maxWidth: 660, child: const _BandSheet()),
);

class _BandSheet extends StatelessWidget {
  const _BandSheet();

  @override
  Widget build(BuildContext context) {
    final state = ProvaScope.of(context);
    final s = state.settings;
    final compact = context.compact;
    final scale = s.scale;
    final progression = s.bandProgression;
    final length = progression.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Row(
          label: tr('Stil', 'Style'),
          child: Segments<BandStyle>(
            values: BandStyle.values,
            labelOf: (v) => v.label,
            selected: s.bandStyle,
            onChanged: (v) => state.update((x) => x.bandStyle = v),
          ),
        ),
        _Row(
          label: tr('Tempo', 'Tempo'),
          child: Row(
            children: [
              TempoStepper(state: state),
              const SizedBox(width: 8),
              Expanded(
                child: _Slider(
                  label: tr('Tempo', 'Tempo'),
                  value: s.bandTempo.toDouble(),
                  min: ProvaSettings.minTempo.toDouble(),
                  max: ProvaSettings.maxTempo.toDouble(),
                  onChanged: (v) => state.update((x) => x.bandTempo = v.round()),
                ),
              ),
            ],
          ),
        ),
        _Row(
          label: tr('Takt', 'Metre'),
          child: Segments<bool>(
            values: const [false, true],
            labelOf: (three) => three ? '3/4' : '4/4',
            selected: s.bandThree,
            onChanged: (v) => state.update((x) => x.bandThree = v),
          ),
        ),
        _Row(
          label: tr('Akkorde', 'Chords'),
          top: true,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in Progressions.of(s.scaleType))
                _Choice(
                  text: BandText.name(p, scale, s.naming),
                  selected: p.id == progression.id,
                  onTap: () => state.update((x) => x.bandProgressions[x.scaleId] = p.id),
                ),
            ],
          ),
        ),
        _Row(
          label: tr('Tonart', 'Key'),
          note: s.bandRoundsPerKey == 0
              ? null
              : tr(
                  'Jedes Mal eine Quarte höher, durch alle zwölf Tonarten.',
                  'Up a fourth each time, through all 12 keys.',
                ),
          child: Segments<int>(
            values: const [0, 1, 2],
            labelOf: (n) => n == 0
                ? tr('Bleibt', 'Stays')
                : tr('Wechselt alle ${n * length} Takte', 'Changes every ${n * length} bars'),
            selected: s.bandRoundsPerKey,
            onChanged: (v) => state.update((x) => x.bandRoundsPerKey = v),
          ),
        ),
        SizedBox(height: compact ? 4 : 8),
        Divider(height: 1, color: ProvaColors.line),
        SizedBox(height: compact ? 4 : 8),
        for (final i in Instrument.values)
          _Row(
            label: i.label,
            child: Row(
              children: [
                IconAction(
                  icon: s.bandMuted.contains(i) ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  tooltip: s.bandMuted.contains(i)
                      ? tr('${i.label} einschalten', 'Unmute ${i.label.toLowerCase()}')
                      : tr('${i.label} stummschalten', 'Mute ${i.label.toLowerCase()}'),
                  onTap: () => state.update((x) {
                    if (!x.bandMuted.remove(i)) x.bandMuted.add(i);
                  }),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _Slider(
                    label: tr('Lautstärke ${i.label}', '${i.label} volume'),
                    value: s.bandMuted.contains(i) ? 0 : s.bandVolume(i),
                    onChanged: (v) => state.update((x) {
                      x.bandMuted.remove(i);
                      x.bandVolumes[i] = v;
                    }),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Eine Zeile: links, worum es geht, rechts die Bedienung.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child, this.note, this.top = false});
  final String label;
  final Widget child;
  final String? note;

  /// Beschriftung oben ausgerichtet (bei mehreren Zeilen rechts).
  final bool top;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 4 : 7),
      child: Row(
        crossAxisAlignment: top || note != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: compact ? 92 : 116,
            child: Padding(
              padding: EdgeInsets.only(top: top || note != null ? (compact ? 9 : 7) : 0),
              child: Text(label, style: body(compact ? 13 : 14, color: ProvaColors.muted)),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                child,
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(note!, style: body(13, color: ProvaColors.muted)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.text, required this.selected, required this.onTap});
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    selected: selected,
    radius: 10,
    builder: (context, active) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: selected ? ProvaColors.chosen : (active ? ProvaColors.cardHigh : ProvaColors.trough),
        border: Border.all(color: selected ? ProvaColors.muted : ProvaColors.line),
      ),
      child: Text(
        text,
        style: body(13.5, weight: FontWeight.w600, color: selected ? ProvaColors.ink : ProvaColors.muted),
      ),
    ),
  );
}

class _Slider extends StatelessWidget {
  const _Slider({required this.label, required this.value, required this.onChanged, this.min = 0, this.max = 1});
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => SliderTheme(
    data: SliderTheme.of(context).copyWith(
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 0, pressedElevation: 0),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      overlayColor: ProvaColors.ink.withValues(alpha: 0.08),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
    child: SizedBox(
      height: 34,
      child: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        semanticFormatterCallback: (v) => '$label ${max > 1 ? v.round() : '${(v * 100).round()} %'}',
        onChanged: onChanged,
      ),
    ),
  );
}
