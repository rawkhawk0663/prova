import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../widgets/visuals.dart';
import 'l10n.dart';
import 'theme.dart';

/// Hat Prova ein eigenes Fenster mit eigenen Fensterknöpfen? (Am Computer.)
/// Unter Windows ist die Titelleiste ausgeblendet ([prepareWindow]).
bool get hasWindowButtons => debugWindowButtons ?? (Platform.isWindows || Platform.isLinux);

/// Nur für Bildschirmfotos: Handy-Bilder ohne Fensterknöpfe.
bool? debugWindowButtons;

/// Fenster vorbereiten (einmal beim Start): Unter Windows die Titelleiste
/// ausblenden (der Rand zum Vergrössern bleibt) und maximiert öffnen.
Future<void> prepareWindow() async {
  if (!hasWindowButtons) return;
  try {
    await windowManager.ensureInitialized();
  } catch (_) {
    return; // ohne Fenster-Unterstützung (z. B. in Tests)
  }
  if (!Platform.isWindows) return;
  try {
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        title: 'Prova',
        minimumSize: Size(760, 480),
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: false,
      ),
      () async {
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden, windowButtonVisibility: false);
        await windowManager.maximize();
        await windowManager.show();
        await windowManager.focus();
      },
    );
  } catch (_) {
    // Dann bleibt eben die normale Titelleiste.
  }
}

/// Die Fensterknöpfe schweben oben rechts über allen Seiten. Kopfzeilen
/// lassen rechts so viel Platz frei ([windowButtonsWidth]).
const windowButtonsWidth = 110.0;

/// Minimieren, Maximieren, Schliessen: graue Zeichen wie die übrigen Knöpfe,
/// in der Reihenfolge von Windows.
class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key});

  static Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!hasWindowButtons) return const SizedBox.shrink();
    return ExcludeFocus(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _WindowButton(_Glyph.minimize, tr('Minimieren', 'Minimise'), windowManager.minimize),
          _WindowButton(_Glyph.maximize, tr('Maximieren', 'Maximise'), _toggleMaximize),
          _WindowButton(_Glyph.close, tr('Schliessen', 'Close'), windowManager.close),
        ],
      ),
    );
  }
}

enum _Glyph { close, minimize, maximize }

class _WindowButton extends StatefulWidget {
  const _WindowButton(this.glyph, this.tooltip, this.onTap);
  final _Glyph glyph;
  final String tooltip;
  final Future<void> Function() onTap;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _hover ? ProvaColors.cardHigh : Colors.transparent,
            ),
            child: CustomPaint(painter: _GlyphPainter(widget.glyph, _hover ? ProvaColors.ink : ProvaColors.muted)),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);
  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const d = 4.75;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    switch (glyph) {
      case _Glyph.close:
        canvas.drawLine(c + const Offset(-d, -d), c + const Offset(d, d), p);
        canvas.drawLine(c + const Offset(d, -d), c + const Offset(-d, d), p);
      case _Glyph.minimize:
        canvas.drawLine(c + const Offset(-d, 0), c + const Offset(d, 0), p);
      case _Glyph.maximize:
        canvas.drawRect(Rect.fromCircle(center: c, radius: d), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.color != color || old.glyph != glyph;
}

/// Fensterknöpfe oben rechts über der ganzen App (in `MaterialApp.builder`).
class WindowButtonsOverlay extends StatefulWidget {
  const WindowButtonsOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<WindowButtonsOverlay> createState() => _WindowButtonsOverlayState();
}

class _WindowButtonsOverlayState extends State<WindowButtonsOverlay> {
  // Eigene Ebene, damit die Hinweise der Knöpfe (Tooltip) erscheinen können.
  late final OverlayEntry _entry = OverlayEntry(
    builder: (context) {
      // Auf der Höhe der Kopfzeile, das Kreuz am rechten Rand des Inhalts.
      final pad = context.screenPadding;
      return Stack(
        children: [
          widget.child,
          Positioned(top: pad.top, right: pad.right - 10, child: const WindowButtons()),
        ],
      );
    },
  );

  @override
  void didUpdateWidget(WindowButtonsOverlay old) {
    super.didUpdateWidget(old);
    // Die App hat neu aufgebaut (z. B. hell/dunkel): Ebene im selben Bild mitnehmen.
    _entry.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) {
    if (!hasWindowButtons) return widget.child;
    return Overlay(initialEntries: [_entry]);
  }
}

/// Fläche, an der man das Fenster verschiebt (ohne Titelleiste nötig);
/// doppelt antippen maximiert. Auf Tablets ohne Fenster: nur [child].
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child, this.doubleTapMaximizes = true, this.mouseOnly = false});
  final Widget child;

  /// Nur mit der Maus (z. B. an der Leiste der Notenansicht, wo ein Wischen
  /// mit dem Finger das Fenster sonst aus Versehen verschieben würde).
  final bool mouseOnly;

  /// Doppelt antippen = maximieren. Aus, wo darin auch angetippt wird
  /// (sonst würde jedes einfache Antippen kurz verzögert).
  final bool doubleTapMaximizes;

  @override
  Widget build(BuildContext context) {
    if (!hasWindowButtons) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      supportedDevices: mouseOnly ? const {PointerDeviceKind.mouse} : null,
      onPanStart: (_) async {
        try {
          await windowManager.startDragging();
        } catch (_) {}
      },
      onDoubleTap: doubleTapMaximizes
          ? () async {
              try {
                await (await windowManager.isMaximized() ? windowManager.unmaximize() : windowManager.maximize());
              } catch (_) {}
            }
          : null,
      child: child,
    );
  }
}

/// Prova wieder nach vorne holen (z. B. nach der Anmeldung im Browser).
Future<void> bringWindowToFront() async {
  if (!hasWindowButtons) return;
  try {
    await windowManager.show();
    await windowManager.focus();
  } catch (_) {}
}
