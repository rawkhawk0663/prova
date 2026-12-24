import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/music/names.dart';
import '../../core/music/patterns.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';

/// Farbpunkt neben einem Namen: Grundton, Unterschied, Akkord. Dieselben
/// Farben wie auf dem Griffbrett.
class ColourDot extends StatelessWidget {
  const ColourDot(this.colors, {super.key, this.size = 7});
  final List<Color> colors;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, gradient: gradientOf(colors)),
  );
}

/// Gestrichelter Ring für die Legende beim Vergleich.
class DashedDot extends StatelessWidget {
  const DashedDot({super.key, this.size = 11});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _DashPainter(ProvaColors.muted));
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    const n = 7, sweep = 6.283185307 / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc((Offset.zero & size).deflate(0.75), i * sweep, sweep * 0.58, false, p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Ein Eintrag in der Reihe unter dem Griffbrett: oben der Ton oder Akkord,
/// darunter klein Intervall oder Stufe. Ohne Karte darum.
class StripItem extends StatelessWidget {
  const StripItem({
    super.key,
    required this.title,
    required this.detail,
    required this.onTap,
    this.extra,
    this.mark,
    this.sounding = false,
    this.selected,
  });
  final String title;
  final String detail;

  /// Beim Vergleich: „statt 4“, gelb.
  final String? extra;

  /// Farbpunkt neben dem Namen.
  final List<Color>? mark;
  final bool sounding;
  final bool? selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final name = Text(title, style: display(compact ? 14 : 17, weight: FontWeight.w600));
    final sub = Text.rich(
      TextSpan(
        text: detail,
        children: [
          if (extra != null)
            TextSpan(
              text: ' $extra',
              style: TextStyle(color: ProvaColors.goldText),
            ),
        ],
      ),
      style: body(compact ? 11.5 : 13, color: ProvaColors.muted, weight: FontWeight.w500),
    );
    final dot = mark == null ? null : ColourDot(mark!);
    return Pressable(
      onTap: onTap,
      selected: selected,
      label: extra == null ? '$title, $detail' : '$title, $detail $extra',
      radius: 10,
      hitHeight: compact ? 42 : 0,
      builder: (context, active) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        constraints: BoxConstraints(minWidth: compact ? 0 : 56),
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 5 : 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: selected == true
              ? ProvaColors.chosen
              : (active || sounding ? ProvaColors.cardHigh : ProvaColors.cardHigh.withValues(alpha: 0)),
          border: Border.all(
            color: sounding
                ? ProvaColors.teal
                : (selected == true && !ProvaColors.isDark ? ProvaColors.outline : Colors.transparent),
            width: 1.5,
          ),
        ),
        child: compact
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  name,
                  if (dot != null) ...[const SizedBox(width: 4), dot],
                  const SizedBox(width: 5),
                  sub,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      name,
                      if (dot != null) ...[const SizedBox(width: 6), dot],
                    ],
                  ),
                  const SizedBox(height: 1),
                  sub,
                ],
              ),
      ),
    );
  }
}

/// Lage wählen oder mit den Pfeilen Schritt für Schritt weitergehen.
class PositionStepper extends StatelessWidget {
  const PositionStepper({super.key, required this.state, required this.onChoose});
  final ProvaState state;
  final VoidCallback onChoose;

  static String nameOf(BoardPattern? p) => p?.name ?? tr('Ganzes Griffbrett', 'Whole fretboard');

  @override
  Widget build(BuildContext context) {
    final s = state.settings;
    final pattern = s.pattern;
    final all = Patterns.of(s.positionKind, s.scale, s.guitar);
    final last = all.isEmpty || (pattern != null && pattern == all.last);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(
          icon: Icons.chevron_left_rounded,
          tooltip: tr('Vorherige Lage', 'Previous position'),
          bordered: true,
          size: 30,
          onTap: pattern == null ? null : () => state.stepPosition(-1),
        ),
        ConstrainedBox(
          // Feste Breite: Der Pfeil rechts bleibt beim Blättern am Ort.
          constraints: const BoxConstraints(minWidth: 172),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: PickerText(
              text: nameOf(pattern),
              label: tr('Lage wählen, jetzt ${nameOf(pattern)}', 'Choose a position, now ${nameOf(pattern)}'),
              onTap: onChoose,
            ),
          ),
        ),
        IconAction(
          icon: Icons.chevron_right_rounded,
          tooltip: tr('Nächste Lage', 'Next position'),
          bordered: true,
          size: 30,
          onTap: last ? null : () => state.stepPosition(1),
        ),
      ],
    );
  }
}

/// Was in den Punkten steht: Noten, Intervalle oder Stufen. Bei wenig Platz
/// ein Knopf, der weiterschaltet.
class LabelSwitch extends StatelessWidget {
  const LabelSwitch({super.key, required this.mode, required this.onChanged});
  final LabelMode mode;
  final ValueChanged<LabelMode> onChanged;

  static String nameOf(LabelMode m) => switch (m) {
    LabelMode.names => tr('Noten', 'Notes'),
    LabelMode.intervals => tr('Intervalle', 'Intervals'),
    LabelMode.degrees => tr('Stufen', 'Degrees'),
  };

  @override
  Widget build(BuildContext context) {
    if (context.compact || context.screenSize.width < 1160) {
      final next = LabelMode.values[(mode.index + 1) % LabelMode.values.length];
      return ProvaButton(
        label: nameOf(mode),
        tooltip: tr('Beschriftung: weiter zu ${nameOf(next)}', 'Labels: switch to ${nameOf(next)}'),
        onTap: () => onChanged(next),
      );
    }
    return Segments<LabelMode>(values: LabelMode.values, labelOf: nameOf, selected: mode, onChanged: onChanged);
  }
}

String panelName(BottomPanel p) => switch (p) {
  BottomPanel.notes => tr('Töne', 'Notes'),
  BottomPanel.compare => tr('Vergleichen', 'Compare'),
  BottomPanel.chords => tr('Akkorde', 'Chords'),
  BottomPanel.band => tr('Band', 'Band'),
};
