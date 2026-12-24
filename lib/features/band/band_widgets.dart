import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/band/band_player.dart';
import '../../core/prova_state.dart';
import '../../core/settings.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';

/// Tempo in Schlägen pro Minute, in Fünferschritten.
class TempoStepper extends StatelessWidget {
  const TempoStepper({super.key, required this.state});
  final ProvaState state;

  /// Auf den nächsten Fünfer, nicht einfach fünf dazu: aus 132 wird 135.
  static void step(ProvaState state, int direction) {
    final t = state.settings.bandTempo;
    final next = direction > 0 ? (t ~/ 5 + 1) * 5 : ((t + 4) ~/ 5 - 1) * 5;
    state.update((s) => s.bandTempo = next);
  }

  @override
  Widget build(BuildContext context) {
    final tempo = state.settings.bandTempo;
    final d = context.compact ? 32.0 : 30.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(
          icon: Icons.remove_rounded,
          tooltip: tr('Langsamer', 'Slower'),
          bordered: true,
          size: d,
          onTap: tempo <= ProvaSettings.minTempo ? null : () => step(state, -1),
        ),
        Semantics(
          label: tr('Tempo $tempo Schläge pro Minute', 'Tempo $tempo beats per minute'),
          excludeSemantics: true,
          child: SizedBox(
            width: 48,
            child: Text(
              '$tempo',
              textAlign: TextAlign.center,
              style: body(14, weight: FontWeight.w600),
            ),
          ),
        ),
        IconAction(
          icon: Icons.add_rounded,
          tooltip: tr('Schneller', 'Faster'),
          bordered: true,
          size: d,
          onTap: tempo >= ProvaSettings.maxTempo ? null : () => step(state, 1),
        ),
      ],
    );
  }
}

/// Die Schläge des Takts als kleine Punkte. Der jetzige ist gefüllt.
class BeatDots extends StatelessWidget {
  const BeatDots({super.key, required this.player, required this.beats});
  final BandPlayer player;
  final int beats;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final beat = player.moment?.beat;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < beats; i++)
                Container(
                  width: 8,
                  height: 8,
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == beat ? ProvaColors.ink : Colors.transparent,
                    border: Border.all(color: i == beat ? ProvaColors.ink : ProvaColors.outline, width: 1.5),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
