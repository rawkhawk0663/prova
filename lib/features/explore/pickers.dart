import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/music/guitar.dart';
import '../../core/music/names.dart';
import '../../core/music/note.dart';
import '../../core/music/patterns.dart';
import '../../core/music/scales.dart';
import '../../widgets/visuals.dart';

/// Rahmen für die Auswahl-Fenster: Titel, Inhalt zum Scrollen, Schliessen.
class _PickerDialog extends StatelessWidget {
  const _PickerDialog({required this.title, required this.child, this.footer, this.maxWidth = 760});
  final String title;
  final Widget child;
  final Widget? footer;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return Dialog(
      insetPadding: compact ? const EdgeInsets.all(10) : const EdgeInsets.all(28),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 10 : 18, compact ? 10 : 16, compact ? 12 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: display(compact ? 19 : 23))),
                  IconButton(
                    tooltip: tr('Schliessen', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              SizedBox(height: compact ? 6 : 12),
              Flexible(
                child: SingleChildScrollView(padding: const EdgeInsets.only(right: 6), child: child),
              ),
              if (footer != null) ...[SizedBox(height: compact ? 8 : 14), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Grundton wählen. Die Tasten liegen wie auf einem Klavier: unten die
/// Stammtöne, oben die schwarzen Tasten mit beiden Schreibweisen (Cis und Des).
Future<Note?> pickRoot(
  BuildContext context, {
  required Note current,
  required ScaleType type,
  required NoteNaming naming,
}) {
  return showDialog<Note>(
    context: context,
    builder: (context) => _PickerDialog(
      title: tr('Grundton wählen', 'Choose the root'),
      maxWidth: 640,
      footer: Text(
        tr(
          'Schwarze Tasten haben zwei Namen. Kräftig steht der, mit dem sich ${type.shortName} leichter lesen lässt.',
          'Black keys have two names. The one in bold makes ${type.shortName} easier to read.',
        ),
        style: body(14, color: ProvaColors.muted),
      ),
      child: _RootKeys(current: current, type: type, naming: naming),
    ),
  );
}

class _RootKeys extends StatelessWidget {
  const _RootKeys({required this.current, required this.type, required this.naming});
  final Note current;
  final ScaleType type;
  final NoteNaming naming;

  static const _whites = Letter.values;

  /// Schwarze Tasten: (Stammton darunter mit ♯, Stammton darüber mit ♭),
  /// nach welcher weissen Taste sie liegen.
  static const _blacks = [
    (Note(Letter.c, 1), Note(Letter.d, -1), 0),
    (Note(Letter.d, 1), Note(Letter.e, -1), 1),
    (Note(Letter.f, 1), Note(Letter.g, -1), 3),
    (Note(Letter.g, 1), Note(Letter.a, -1), 4),
    (Note(Letter.a, 1), Note(Letter.b, -1), 5),
  ];

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final whiteH = compact ? 64.0 : 84.0;
    final blackH = compact ? 78.0 : 100.0;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth / 7;
        return SizedBox(
          height: blackH + whiteH + 8,
          child: Stack(
            children: [
              // Weisse Tasten
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: whiteH,
                child: Row(
                  children: [
                    for (final l in _whites)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: _KeyButton(
                            label: noteName(Note(l), naming),
                            selected: current == Note(l),
                            strong: true,
                            onTap: () => Navigator.pop(context, Note(l)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Schwarze Tasten, geteilt in ♯ (oben) und ♭ (unten)
              for (final (sharp, flat, after) in _blacks)
                Positioned(
                  left: w * (after + 1) - w * 0.46,
                  width: w * 0.92,
                  top: 0,
                  height: blackH,
                  child: _SplitKey(
                    sharp: sharp,
                    flat: flat,
                    current: current,
                    naming: naming,
                    sharpEasier: Scale(sharp, type).accidentals <= Scale(flat, type).accidentals,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SplitKey extends StatelessWidget {
  const _SplitKey({
    required this.sharp,
    required this.flat,
    required this.current,
    required this.naming,
    required this.sharpEasier,
  });
  final Note sharp;
  final Note flat;
  final Note current;
  final NoteNaming naming;
  final bool sharpEasier;

  @override
  Widget build(BuildContext context) {
    Widget half(Note n, bool strong, BorderRadius radius) => Expanded(
      child: _KeyButton(
        label: noteName(n, naming),
        selected: current == n,
        strong: strong,
        dark: true,
        radius: radius,
        onTap: () => Navigator.pop(context, n),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ProvaColors.background, width: 3),
      ),
      child: Column(
        children: [
          half(sharp, sharpEasier, const BorderRadius.vertical(top: Radius.circular(11))),
          Container(height: 1, color: ProvaColors.line),
          half(flat, !sharpEasier, const BorderRadius.vertical(bottom: Radius.circular(11))),
        ],
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.strong = true,
    this.dark = false,
    this.radius,
  });
  final String label;
  final bool selected;
  final bool strong;
  final bool dark;
  final BorderRadius? radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = radius ?? BorderRadius.circular(14);
    final bg = dark ? (ProvaColors.isDark ? const Color(0xFF2A2C32) : const Color(0xFF2A2C32)) : ProvaColors.cardHigh;
    final fg = selected
        ? Colors.white
        : dark
        ? (strong ? Colors.white : Colors.white.withValues(alpha: 0.55))
        : ProvaColors.ink;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: r,
          color: selected ? null : bg,
          gradient: selected ? gradientOf(ProvaColors.brand) : null,
          border: dark || selected ? null : Border.all(color: ProvaColors.line),
        ),
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: display(dark ? 17 : 20, color: fg, weight: strong || selected ? FontWeight.w700 : FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tonleiter wählen, nach Gruppen geordnet, mit den Intervallen dazu.
Future<String?> pickScale(BuildContext context, {required String currentId}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _PickerDialog(
      title: tr('Tonleiter wählen', 'Choose a scale'),
      maxWidth: 920,
      child: _ScaleList(currentId: currentId),
    ),
  );
}

class _ScaleList extends StatelessWidget {
  const _ScaleList({required this.currentId});
  final String currentId;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 760 ? 3 : (c.maxWidth > 420 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * 8) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final f in ScaleFamily.values) ...[
              Padding(
                padding: EdgeInsets.only(top: f == ScaleFamily.values.first ? 0 : (compact ? 10 : 16), bottom: 8),
                child: Text(
                  f.label,
                  style: body(15, color: ProvaColors.muted, weight: FontWeight.w600),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in Scales.inFamily(f))
                    SizedBox(
                      width: w,
                      child: _ScaleOption(type: s, selected: s.id == currentId),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ScaleOption extends StatelessWidget {
  const _ScaleOption({required this.type, required this.selected});
  final ScaleType type;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : ProvaColors.ink;
    final r = BorderRadius.circular(16);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: r,
          color: selected ? null : ProvaColors.cardHigh,
          gradient: selected ? gradientOf(ProvaColors.brand) : null,
          border: selected ? null : Border.all(color: ProvaColors.line),
        ),
        child: InkWell(
          borderRadius: r,
          onTap: () => Navigator.pop(context, type.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(15.5, color: fg),
                ),
                const SizedBox(height: 3),
                Text(
                  type.formulaLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(13.5, color: selected ? Colors.white.withValues(alpha: 0.85) : ProvaColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ergebnis der Lage-Auswahl: Art und Muster ([id] null = ganzes Griffbrett).
class PatternChoice {
  const PatternChoice(this.kind, this.id);
  final PatternKind kind;
  final int? id;
}

/// Lage wählen: zuerst die Art (vier Bünde, Töne pro Saite, CAGED), dann
/// das ganze Griffbrett oder ein Muster.
Future<PatternChoice?> pickPattern(
  BuildContext context, {
  required PatternKind kind,
  required int? currentId,
  required Scale scale,
  required Guitar guitar,
}) {
  return showDialog<PatternChoice>(
    context: context,
    builder: (context) => _PatternPicker(kind: kind, currentId: currentId, scale: scale, guitar: guitar),
  );
}

class _PatternPicker extends StatefulWidget {
  const _PatternPicker({required this.kind, required this.currentId, required this.scale, required this.guitar});
  final PatternKind kind;
  final int? currentId;
  final Scale scale;
  final Guitar guitar;

  @override
  State<_PatternPicker> createState() => _PatternPickerState();
}

class _PatternPickerState extends State<_PatternPicker> {
  late PatternKind _kind = widget.kind;

  String _footer(bool desktop) {
    final keys = desktop
        ? tr(' Mit den Pfeiltasten ← und → gehst du zum nächsten.', ' Use the arrow keys ← and → to move on.')
        : '';
    return switch (_kind) {
      PatternKind.frets => tr(
        'Eine Lage umfasst vier Bünde, einen pro Finger.$keys',
        'A position spans four frets, one per finger.$keys',
      ),
      PatternKind.perString =>
        Patterns.notesPerString(widget.scale) == 2
            ? tr(
                'Auf jeder Saite liegen zwei Töne, wie in den bekannten Pentatonik-Boxen. Muster 1 beginnt auf der tiefen Saite mit dem Grundton.$keys',
                'Each string has two notes, like the well-known pentatonic boxes. Pattern 1 starts on the low string with the root.$keys',
              )
            : tr(
                'Auf jeder Saite liegen gleich viele Töne. So spielst du schnell und gleichmässig über alle Saiten. Muster 1 beginnt auf der tiefen Saite mit dem Grundton.$keys',
                'Every string has the same number of notes, so you can play fast and evenly across all strings. Pattern 1 starts on the low string with the root.$keys',
              ),
      PatternKind.caged => tr(
        'Fünf Formen, benannt nach den Griffen C, A, G, E und D. Jede liegt um einen Grundton herum, zusammen decken sie das ganze Griffbrett ab.$keys',
        'Five shapes, named after the C, A, G, E and D chord shapes. Each one sits around a root, together they cover the whole neck.$keys',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final desktop = const {
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.macOS,
    }.contains(Theme.of(context).platform);
    final scale = widget.scale;
    final guitar = widget.guitar;
    final n = Patterns.notesPerString(scale);
    final cagedOk = Patterns.tuningShift(guitar.tuning) != null;
    final all = Patterns.of(_kind, scale, guitar);
    final tooLong = _kind == PatternKind.perString ? Patterns.perStringTooLong(scale, guitar) : const <(int, int)>[];
    final same = _kind == widget.kind;
    final compact = context.compact;
    return _PickerDialog(
      title: tr('Lage wählen', 'Choose a position'),
      maxWidth: 760,
      footer: Text(_footer(desktop), style: body(14, color: ProvaColors.muted)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<PatternKind>(
            showSelectedIcon: false,
            segments: [
              for (final k in PatternKind.values)
                ButtonSegment(value: k, label: Text(k.label(n)), enabled: k != PatternKind.caged || cagedOk),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          if (!cagedOk) ...[
            const SizedBox(height: 6),
            Text(
              tr('CAGED gibt es nur in der Standardstimmung.', 'CAGED only works in standard tuning.'),
              style: body(13.5, color: ProvaColors.muted),
            ),
          ],
          SizedBox(height: compact ? 10 : 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PositionOption(
                title: tr('Ganzes Griffbrett', 'Whole fretboard'),
                detail: tr('Alle Bünde', 'All frets'),
                selected: same && widget.currentId == null,
                wide: true,
                onTap: () => Navigator.pop(context, PatternChoice(_kind, null)),
              ),
              for (final p in all.where((p) => p.kind != PatternKind.perString))
                _PositionOption(
                  title: p.name,
                  detail: Patterns.describe(p, scale),
                  selected: same && widget.currentId == p.id,
                  wide: _kind != PatternKind.frets,
                  onTap: () => Navigator.pop(context, PatternChoice(_kind, p.id)),
                ),
              // Töne pro Saite: nach Stufe geordnet. Muster, die mehr Bünde
              // brauchen, als das Griffbrett hat, stehen blass dazwischen.
              if (_kind == PatternKind.perString)
                for (var id = 0; id < scale.notes.length; id++)
                  if (all.where((p) => p.id == id).firstOrNull case final p?)
                    _PositionOption(
                      title: p.name,
                      detail: Patterns.describe(p, scale),
                      selected: same && widget.currentId == p.id,
                      wide: true,
                      onTap: () => Navigator.pop(context, PatternChoice(_kind, p.id)),
                    )
                  else
                    for (final (_, frets) in tooLong.where((x) => x.$1 == id))
                      _PositionOption(
                        title: tr('Muster ${id + 1}', 'Pattern ${id + 1}'),
                        detail: tr('braucht $frets Bünde', 'needs $frets frets'),
                        selected: false,
                        wide: true,
                        onTap: null,
                      ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PositionOption extends StatelessWidget {
  const _PositionOption({
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.wide = false,
  });
  final String title;
  final String detail;
  final bool selected;
  final bool wide;

  /// Null: nicht wählbar (blass).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : ProvaColors.ink;
    final r = BorderRadius.circular(16);
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: SizedBox(
        width: wide ? 190 : 120,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: r,
              color: selected ? null : ProvaColors.cardHigh,
              gradient: selected ? gradientOf(ProvaColors.brand) : null,
              border: selected ? null : Border.all(color: ProvaColors.line),
            ),
            child: InkWell(
              borderRadius: r,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, style: display(15.5, color: fg)),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 1,
                      style: body(13, color: selected ? Colors.white.withValues(alpha: 0.85) : ProvaColors.muted),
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
