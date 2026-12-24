import 'package:flutter/material.dart';

import '../app/l10n.dart';
import '../app/theme.dart';
import '../app/window_buttons.dart';
import 'visuals.dart';

/// Bedienelemente von Prova. Alle sind grau oder weiss: Farbe gehört der
/// Musik (Grundton, Unterschied, Akkord, was gerade klingt).

/// Grundlage aller Knöpfe: reagiert auf Maus, Finger und Tastatur und sagt
/// dem Aussehen, ob sie gerade [active] ist (Maus darauf, gedrückt oder mit
/// der Tabulatortaste gewählt). Die Fläche zum Treffen ist mindestens
/// [hitHeight] hoch, auch wenn der Knopf kleiner aussieht.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.builder,
    this.tooltip,
    this.label,
    this.selected,
    this.radius = 999,
    this.hitHeight = 0,
  });

  final VoidCallback? onTap;
  final Widget Function(BuildContext context, bool active) builder;
  final String? tooltip;

  /// Text für den Bildschirmleser (wenn der Knopf nur ein Symbol zeigt oder
  /// der Text allein nicht reicht).
  final String? label;
  final bool? selected;
  final double radius;
  final double hitHeight;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hover = false, _down = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final active = enabled && (_hover || _down);
    Widget child = widget.builder(context, active);
    // Rahmen nur bei Bedienung mit der Tastatur.
    child = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: _focus ? ProvaColors.ink : Colors.transparent, width: 2),
      ),
      child: child,
    );
    if (widget.hitHeight > 0) {
      child = ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.hitHeight),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      );
    }
    child = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        onHighlightChanged: (v) => setState(() => _down = v),
        onFocusChange: (v) =>
            setState(() => _focus = v && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
        child: child,
      ),
    );
    child = Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label ?? widget.tooltip,
      child: child,
    );
    final tip = widget.tooltip;
    return tip == null ? child : Tooltip(message: tip, excludeFromSemantics: true, child: child);
  }
}

/// Kleiner Pfeil nach unten: Hier lässt sich etwas auswählen.
class Chevron extends StatelessWidget {
  const Chevron({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) => Icon(Icons.expand_more_rounded, size: size, color: ProvaColors.muted);
}

/// Text mit Pfeil, der eine Auswahl öffnet („G ▾“, „Ganzes Griffbrett ▾“).
class PickerText extends StatelessWidget {
  const PickerText({super.key, required this.text, required this.onTap, this.label, this.style, this.hitHeight = 0});
  final String text;
  final VoidCallback onTap;
  final String? label;
  final TextStyle? style;
  final double hitHeight;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? body(14, weight: FontWeight.w600);
    final big = style.fontSize! >= 20;
    return Pressable(
      onTap: onTap,
      label: label,
      radius: 12,
      hitHeight: hitHeight,
      builder: (context, active) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: big ? 3 : 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? ProvaColors.cardHigh : Colors.transparent,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
            ),
            SizedBox(width: big ? 4 : 2),
            Chevron(size: big ? 22 : 18),
          ],
        ),
      ),
    );
  }
}

/// Knopf mit Text. [solid]: weiss gefüllt (dunkel) oder dunkel gefüllt (hell),
/// höchstens einer pro Ansicht. Sonst nur ein feiner Rand.
class ProvaButton extends StatelessWidget {
  const ProvaButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.solid = false,
    this.chevron = false,
    this.tooltip,
    this.height,
    this.hitHeight,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool solid;

  /// Pfeil hinter dem Text: öffnet eine Auswahl.
  final bool chevron;
  final String? tooltip;
  final double? height;
  final double? hitHeight;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final h = height ?? (compact ? 32.0 : 34.0);
    final enabled = onTap != null;
    final fg = solid && enabled ? ProvaColors.background : (enabled ? ProvaColors.ink : ProvaColors.muted);
    final size = h >= 44 ? 15.0 : (compact ? 12.5 : 13.5);
    return Pressable(
      onTap: onTap,
      tooltip: tooltip,
      radius: h,
      hitHeight: hitHeight ?? (compact ? 42 : h),
      builder: (context, active) => Container(
        height: h,
        padding: EdgeInsets.symmetric(horizontal: h * (compact ? 0.36 : 0.44)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h),
          color: solid
              ? (enabled ? ProvaColors.ink.withValues(alpha: active ? 0.86 : 1) : ProvaColors.cardHigh)
              : (active ? ProvaColors.cardHigh : Colors.transparent),
          border: solid ? null : Border.all(color: ProvaColors.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[Icon(icon, size: size * 1.35, color: fg), SizedBox(width: size * 0.4)],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: body(size, color: fg, weight: FontWeight.w600),
              ),
            ),
            if (chevron) ...[const SizedBox(width: 2), const Chevron(size: 16)],
          ],
        ),
      ),
    );
  }
}

/// Runder Knopf mit einem Symbol. Ohne Rand, mit feinem Rand ([bordered])
/// oder gefüllt ([solid]).
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.size,
    this.bordered = false,
    this.solid = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final double? size;
  final bool bordered;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    final d = size ?? (compact ? 32.0 : 34.0);
    final enabled = onTap != null;
    return Pressable(
      onTap: onTap,
      tooltip: tooltip,
      hitHeight: compact ? 42 : d,
      builder: (context, active) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: solid
              ? ProvaColors.ink.withValues(alpha: active ? 0.86 : 1)
              : (active ? ProvaColors.cardHigh : Colors.transparent),
          border: bordered && !solid ? Border.all(color: ProvaColors.outline) : null,
        ),
        child: Icon(
          icon,
          size: d * 0.6,
          color: solid
              ? ProvaColors.background
              : (!enabled ? ProvaColors.muted.withValues(alpha: 0.4) : (active ? ProvaColors.ink : ProvaColors.muted)),
        ),
      ),
    );
  }
}

/// Umschalter: mehrere Möglichkeiten nebeneinander, eine gilt.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.enabledOf,
  });

  final List<T> values;
  final String Function(T v) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool Function(T v)? enabledOf;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return Container(
      height: compact ? 38 : 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        color: ProvaColors.trough,
        border: Border.all(color: ProvaColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in values)
            Flexible(
              child: Pressable(
                onTap: enabledOf == null || enabledOf!(v) ? () => onChanged(v) : null,
                selected: v == selected,
                radius: 8,
                builder: (context, active) {
                  final on = v == selected;
                  final off = enabledOf != null && !enabledOf!(v);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: on ? ProvaColors.chosen : Colors.transparent,
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        labelOf(v),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(
                          13.5,
                          weight: on ? FontWeight.w600 : FontWeight.w500,
                          color: off
                              ? ProvaColors.muted.withValues(alpha: 0.45)
                              : (on || active ? ProvaColors.ink : ProvaColors.muted),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Reiter als Text, der gewählte mit einem feinen Strich darunter.
class TextTabs<T> extends StatelessWidget {
  const TextTabs({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
  });
  final List<T> values;
  final String Function(T v) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final v in values)
          Padding(
            padding: EdgeInsets.only(left: v == values.first ? 0 : 6),
            child: Pressable(
              onTap: () => onChanged(v),
              selected: v == selected,
              radius: 6,
              builder: (context, active) {
                final on = v == selected;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  padding: const EdgeInsets.fromLTRB(0, 6, 0, 5),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(width: 2, color: on ? ProvaColors.ink : Colors.transparent)),
                  ),
                  child: Text(
                    labelOf(v),
                    style: body(
                      14,
                      weight: on ? FontWeight.w600 : FontWeight.w500,
                      color: on || active ? ProvaColors.ink : ProvaColors.muted,
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Unterstrichener Text im Lauf einer Zeile („Leichter zu lesen als …“).
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap, this.size = 14});
  final String text;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    radius: 4,
    builder: (context, active) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: body(
        size,
        color: ProvaColors.ink,
        weight: FontWeight.w500,
      ).copyWith(decoration: TextDecoration.underline, decorationColor: active ? ProvaColors.ink : ProvaColors.muted),
    ),
  );
}

/// Kopfzeile der Unterseiten: Zurück, Titel, rechts Platz für Knöpfe. Lässt
/// Platz für die Fensterknöpfe und dient zum Verschieben des Fensters.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
    this.close = false,
    this.onBack,
  });
  final String title;
  final String? subtitle;
  final List<Widget> trailing;

  /// Kreuz statt Pfeil (eine laufende Übung beenden).
  final bool close;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final compact = context.compact;
    return WindowDragArea(
      doubleTapMaximizes: false,
      child: Row(
        crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          IconAction(
            icon: close ? Icons.close_rounded : Icons.arrow_back_rounded,
            tooltip: close ? tr('Übung beenden', 'Stop practising') : tr('Zurück', 'Back'),
            bordered: true,
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          SizedBox(width: compact ? 12 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(compact ? 18 : 28, weight: FontWeight.w600),
                ),
                if (subtitle != null)
                  Padding(
                    padding: EdgeInsets.only(top: compact ? 0 : 4),
                    child: Text(
                      subtitle!,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: body(compact ? 12.5 : 14, color: ProvaColors.muted),
                    ),
                  ),
              ],
            ),
          ),
          for (final t in trailing) ...[SizedBox(width: compact ? 8 : 12), t],
          if (hasWindowButtons) const SizedBox(width: windowButtonsWidth),
        ],
      ),
    );
  }
}
