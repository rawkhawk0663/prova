import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/audio/ear.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';

/// Das Mikrofon als Zeichen: Ist es an, füllt sich der Kreis mit der
/// Lautstärke. So ist immer zu sehen, ob Prova zuhört und ob etwas ankommt.
class MicSign extends StatelessWidget {
  const MicSign({super.key, required this.on, this.size, this.active = false});
  final bool on;
  final double? size;

  /// Maus darüber.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final d = size ?? (context.compact ? 32.0 : 34.0);
    final icon = Icon(
      on ? Icons.mic_rounded : Icons.mic_none_rounded,
      size: d * 0.58,
      color: on || active ? ProvaColors.ink : ProvaColors.muted,
    );
    if (!on) {
      return Container(
        width: d,
        height: d,
        decoration: BoxDecoration(shape: BoxShape.circle, color: active ? ProvaColors.cardHigh : null),
        child: icon,
      );
    }
    return ValueListenableBuilder<double>(
      valueListenable: Ear.instance.level,
      child: icon,
      builder: (context, level, child) => Container(
        width: d,
        height: d,
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ProvaColors.ink, width: 1.5),
        ),
        decoration: BoxDecoration(shape: BoxShape.circle, color: ProvaColors.trough),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(height: d * height(level), color: ProvaColors.ink.withValues(alpha: 0.3)),
            ),
            child!,
          ],
        ),
      ),
    );
  }

  /// Pegel für die Anzeige: das Ohr hört in Verhältnissen, also logarithmisch
  /// (−55 dB = leer, −10 dB = voll).
  static double height(double level) =>
      level <= 0 ? 0 : ((20 * log(level) / ln10 + 55) / 45).clamp(0.0, 1.0).toDouble();
}

/// Warum Prova nichts hört und was hilft.
class MicHelp {
  MicHelp._();

  static String text(MicProblem p) => switch (p) {
    MicProblem.denied => tr(
      'Prova darf das Mikrofon noch nicht benutzen.',
      'Prova isn’t allowed to use the microphone yet.',
    ),
    MicProblem.blocked => tr(
      'Prova darf das Mikrofon nicht benutzen. Erlaube es in den Einstellungen des Handys unter Berechtigungen.',
      'Prova isn’t allowed to use the microphone. Allow it in your phone’s settings under permissions.',
    ),
    MicProblem.failed when defaultTargetPlatform == TargetPlatform.windows => tr(
      'Das Mikrofon lässt sich nicht einschalten. Schliess eines an oder erlaube den Zugriff: Windows-Einstellungen, Datenschutz, Mikrofon, Desktop-Apps.',
      'The microphone can’t be switched on. Connect one or allow access: Windows settings, Privacy, Microphone, desktop apps.',
    ),
    MicProblem.failed => tr(
      'Das Mikrofon lässt sich nicht einschalten. Vielleicht braucht es gerade eine andere App.',
      'The microphone can’t be switched on. Another app may be using it.',
    ),
  };

  static String action(MicProblem p) =>
      p == MicProblem.blocked ? tr('Einstellungen öffnen', 'Open settings') : tr('Nochmals versuchen', 'Try again');

  static void act(MicProblem p, VoidCallback retry) => p == MicProblem.blocked ? Ear.openSettings() : retry();
}

/// Dasselbe als Text mit Knopf.
class MicHelpPanel extends StatelessWidget {
  const MicHelpPanel({super.key, required this.problem, required this.onRetry});
  final MicProblem problem;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return Row(
      children: [
        Expanded(
          child: Text(
            MicHelp.text(problem),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: body(compact ? 12.5 : 15, height: compact ? 1.25 : null),
          ),
        ),
        const SizedBox(width: 16),
        ProvaButton(
          label: MicHelp.action(problem),
          height: compact ? 34 : 40,
          onTap: () => MicHelp.act(problem, onRetry),
        ),
        // Nach dem Erlauben in den Einstellungen des Handys.
        if (problem == MicProblem.blocked) ...[
          const SizedBox(width: 8),
          ProvaButton(label: tr('Nochmals', 'Again'), height: compact ? 34 : 40, onTap: onRetry),
        ],
      ],
    );
  }
}
