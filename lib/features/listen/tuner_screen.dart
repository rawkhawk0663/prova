import 'dart:async';
import 'dart:math' show min, max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/audio/ear.dart';
import '../../core/audio/pitch_detector.dart';
import '../../core/audio/sounds.dart';
import '../../core/audio/tuner.dart';
import '../../core/music/guitar.dart';
import '../../core/music/names.dart';
import '../../core/prova_state.dart';
import '../../widgets/context_menu.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';
import 'mic_widgets.dart';

/// Stimmgerät: eine Saite spielen, Prova erkennt sie und zeigt, wie weit sie
/// daneben ist. Antippen einer Saite spielt ihren Ton vor.
class TunerScreen extends StatefulWidget {
  const TunerScreen({super.key});

  @override
  State<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends State<TunerScreen> {
  final _ear = Ear.instance;
  late final StreamSubscription<PitchReading> _sub;
  late final AppLifecycleListener _lifecycle;
  final _focus = FocusNode(debugLabel: 'Stimmgerät');
  Tuner? _tuner;
  String? _tuning;

  ProvaState get _state => ProvaScope.read(context);

  @override
  void initState() {
    super.initState();
    _ear.addListener(_changed);
    _sub = _ear.readings.listen(_onReading);
    _lifecycle = AppLifecycleListener(onHide: () => _ear.stop(this), onShow: () => _ear.start(this));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ear.start(this);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = ProvaScope.of(context).settings.tuning;
    final key = t.strings.map((s) => s.midi).join(' ');
    if (key == _tuning) return;
    _tuning = key;
    _tuner == null ? _tuner = Tuner(t.strings) : _tuner!.setStrings(t.strings);
  }

  @override
  void dispose() {
    _sub.cancel();
    _ear.removeListener(_changed);
    _ear.stop(this);
    _lifecycle.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onReading(PitchReading r) {
    final t = _tuner;
    if (!mounted || t == null || !_ear.listensFor(this)) return;
    final before = (t.string, t.cents.round(), t.sounding, t.tuned.length);
    t.add(r);
    if (before != (t.string, t.cents.round(), t.sounding, t.tuned.length)) setState(() {});
  }

  void _tap(int i) {
    final t = _tuner!;
    setState(() => t.choose(i));
    if (t.chosen != null) Sounds.instance.pluck(t.strings[i].midi);
  }

  Future<void> _menu(Offset at) async {
    final s = _state.settings;
    final id = await showContextMenu<String>(
      context,
      at: at,
      actions: [
        for (final t in [...Tuning.presets, if (s.tuningId == Tuning.customId) s.tuning])
          MenuAction(
            t.id,
            t.id == s.tuningId ? Icons.check_rounded : Icons.music_note_rounded,
            '${t.name}: ${t.label(s.naming)}',
          ),
      ],
    );
    if (id != null) _state.update((x) => x.tuningId = id);
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    // 6 = tiefe Saite, 1 = hohe Saite, wie die Saiten heissen.
    final n = int.tryParse(e.character ?? '');
    if (n == null || n < 1 || n > 6) return KeyEventResult.ignored;
    _tap(n - 1);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = ProvaScope.of(context).settings;
    final compact = context.compact;
    final t = _tuner!;
    final problem = _ear.problem;
    final all = t.tuned.length == t.strings.length;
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
                    title: tr('Gitarre stimmen', 'Tune the guitar'),
                    subtitle: s.capo > 0
                        ? tr('Nimm zuerst den Kapodaster ab.', 'Take the capo off first.')
                        : (all
                              ? tr('Alle Saiten stimmen.', 'All strings are in tune.')
                              : tr('Spiel eine leere Saite nach der anderen.', 'Play one open string after another.')),
                    trailing: [
                      if (_ear.isOn)
                        Tooltip(message: tr('Prova hört zu', 'Prova is listening'), child: const MicSign(on: true)),
                      Builder(
                        builder: (context) => ProvaButton(
                          label: s.tuning.name,
                          tooltip: tr('Stimmung wählen', 'Choose the tuning'),
                          chevron: true,
                          onTap: () {
                            final box = context.findRenderObject()! as RenderBox;
                            _menu(box.localToGlobal(Offset(0, box.size.height + 4)));
                          },
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (problem != null)
                                Padding(
                                  padding: EdgeInsets.symmetric(vertical: compact ? 20 : 80),
                                  child: MicHelpPanel(problem: problem, onRetry: () => _ear.start(this)),
                                )
                              else
                                _Reading(tuner: t, naming: s.naming, starting: _ear.isStarting),
                              SizedBox(height: compact ? 14 : 56),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var i = 5; i >= 0; i--)
                                    Padding(
                                      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10),
                                      child: _StringButton(
                                        name: _stringName(t.strings[i], s.naming),
                                        number: i + 1,
                                        active: t.string == i && (t.sounding || t.chosen == i),
                                        chosen: t.chosen == i,
                                        tuned: t.tuned.contains(i),
                                        onTap: () => _tap(i),
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(height: compact ? 8 : 20),
                              Text(
                                t.chosen != null
                                    ? tr(
                                        'Prova wartet auf diese Saite. Tippe sie nochmals an, um alle zu hören.',
                                        'Prova is waiting for this string. Tap it again to hear all of them.',
                                      )
                                    : tr(
                                        'Tippe auf eine Saite, um ihren Ton zu hören.',
                                        'Tap a string to hear its note.',
                                      ),
                                textAlign: TextAlign.center,
                                style: body(compact ? 12.5 : 14, color: ProvaColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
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
}

/// Deutsch wie auf dem Griffbrett: tiefe Oktave gross, ab der kleinen klein.
String _stringName(OpenString s, NoteNaming naming) {
  final name = noteName(s.note, naming);
  return naming == NoteNaming.german && s.midi >= 48 ? name.toLowerCase() : name;
}

/// Welche Saite, wie weit daneben, was zu tun ist.
class _Reading extends StatelessWidget {
  const _Reading({required this.tuner, required this.naming, required this.starting});
  final Tuner tuner;
  final NoteNaming naming;
  final bool starting;

  String _advice() {
    final t = tuner;
    if (starting) return tr('Das Mikrofon wird eingeschaltet.', 'Switching on the microphone.');
    if (t.string == null) return tr('Noch nichts gehört', 'Nothing heard yet');
    if (!t.sounding && t.chosen == t.string && t.cents == 0) return tr('Spiel diese Saite', 'Play this string');
    if (t.inTune) return tr('Stimmt', 'In tune');
    final far = t.cents.abs() > 150;
    if (t.cents < 0) {
      return far
          ? tr('Viel zu tief, spann die Saite', 'Much too low, tighten the string')
          : tr('Zu tief, spann die Saite etwas', 'Too low, tighten the string a little');
    }
    return far
        ? tr('Viel zu hoch, lockere die Saite', 'Much too high, loosen the string')
        : tr('Zu hoch, lockere die Saite etwas', 'Too high, loosen the string a little');
  }

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final t = tuner;
    final i = t.string;
    final heard = i != null && (t.sounding || t.cents != 0);
    final name = i == null ? '–' : _stringName(t.strings[i], naming);
    final cents = t.cents.round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: display(
            compact ? 44 : 88,
            weight: FontWeight.w600,
            height: 1.1,
            color: t.sounding ? ProvaColors.ink : ProvaColors.muted,
          ),
        ),
        SizedBox(height: compact ? 4 : 20),
        Semantics(
          label: heard ? tr('$cents Cent daneben', '$cents cents off') : null,
          child: CustomPaint(
            size: Size(double.infinity, compact ? 34 : 48),
            painter: _MeterPainter(
              cents: heard ? t.shown : null,
              live: t.sounding,
              inTune: t.inTune,
              ink: ProvaColors.ink,
              muted: ProvaColors.muted,
              line: ProvaColors.outline,
              good: ProvaColors.teal,
            ),
          ),
        ),
        SizedBox(height: compact ? 6 : 16),
        Text(
          _advice(),
          textAlign: TextAlign.center,
          style: body(
            compact ? 14 : 18,
            weight: FontWeight.w600,
            color: heard || t.chosen != null ? ProvaColors.ink : ProvaColors.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          heard ? '${cents > 0 ? '+' : (cents < 0 ? '−' : '')}${cents.abs()} Cent' : ' ',
          style: body(compact ? 12 : 14, color: ProvaColors.muted),
        ),
      ],
    );
  }
}

/// Skala von 50 Cent zu tief bis 50 Cent zu hoch. In der Mitte stimmt es.
class _MeterPainter extends CustomPainter {
  _MeterPainter({
    required this.cents,
    required this.live,
    required this.inTune,
    required this.ink,
    required this.muted,
    required this.line,
    required this.good,
  });

  final double? cents;
  final bool live;
  final bool inTune;
  final Color ink, muted, line, good;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    double x(double c) => size.width / 2 + c / 50 * (size.width / 2 - 8);
    for (var c = -50; c <= 50; c += 5) {
      final big = c % 25 == 0;
      final h = c == 0 ? size.height * 0.5 : (big ? size.height * 0.3 : size.height * 0.16);
      canvas.drawLine(
        Offset(x(c.toDouble()), mid - h),
        Offset(x(c.toDouble()), mid + h),
        Paint()
          ..color = c == 0 ? muted : line
          ..strokeWidth = c == 0 ? 2 : 1.5
          ..strokeCap = StrokeCap.round,
      );
    }
    final at = cents;
    if (at == null) return;
    final color = inTune ? good : ink;
    final w = min(10.0, max(7.0, size.height * 0.2));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x(at), mid), width: w, height: size.height),
        Radius.circular(w),
      ),
      Paint()..color = live ? color : color.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_MeterPainter old) => true;
}

/// Eine leere Saite. Der Haken heisst: stimmt.
class _StringButton extends StatelessWidget {
  const _StringButton({
    required this.name,
    required this.number,
    required this.active,
    required this.chosen,
    required this.tuned,
    required this.onTap,
  });
  final String name;
  final int number;
  final bool active;
  final bool chosen;
  final bool tuned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = context.compact ? 42.0 : 56.0;
    return Pressable(
      onTap: onTap,
      selected: chosen,
      radius: d,
      label: tr('$number. Saite, $name${tuned ? ', stimmt' : ''}', 'String $number, $name${tuned ? ', in tune' : ''}'),
      builder: (context, hover) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: d,
            height: d,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: chosen ? ProvaColors.chosen : (hover ? ProvaColors.cardHigh : Colors.transparent),
              border: Border.all(color: active ? ProvaColors.ink : ProvaColors.outline, width: active ? 2 : 1.5),
            ),
            child: Text(name, style: display(d * 0.34, weight: FontWeight.w600)),
          ),
          SizedBox(height: 20, child: tuned ? Icon(Icons.check_rounded, size: 18, color: ProvaColors.teal) : null),
        ],
      ),
    );
  }
}
