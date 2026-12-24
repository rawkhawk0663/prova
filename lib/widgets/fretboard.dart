import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/music/guitar.dart';
import '../core/music/names.dart';

/// Wie ein Punkt aussieht.
enum DotKind {
  /// Grundton: im Pink-Violett-Verlauf.
  root,

  /// Ton der Tonleiter: weiss.
  note,

  /// Ton der Tonleiter ausserhalb der gewählten Lage: blass.
  faded,

  /// Beim Vergleich: Dieser Ton ist anders (Gelb-Pink-Verlauf).
  changed,

  /// Beim Vergleich: Hier läge der Ton der anderen Tonleiter (leerer Ring).
  missing,

  /// Grundton des gewählten Akkords (Mint-Blau-Verlauf).
  chordRoot,

  /// Ton des gewählten Akkords (weiss mit Mint-Ring).
  chord,
}

/// Ein Punkt auf dem Griffbrett.
class BoardDot {
  const BoardDot(this.position, this.label, this.kind);
  final FretPosition position;
  final String label;
  final DotKind kind;
}

/// Das Griffbrett: Holz, Bünde, Saiten und die Töne als Punkte. Bünde sind
/// gleich breit (leichter zu lesen und zu treffen als echte Abstände).
class Fretboard extends StatelessWidget {
  const Fretboard({
    super.key,
    required this.guitar,
    required this.dots,
    this.naming = NoteNaming.german,
    this.leftHanded = false,
    this.lowStringOnTop = false,
    this.windowFrom,
    this.windowTo,
    this.sounding = const {},
    this.onTap,
    this.onMenu,
  });

  final Guitar guitar;
  final List<BoardDot> dots;
  final NoteNaming naming;

  /// Gespiegelt: Sattel rechts.
  final bool leftHanded;

  /// Tiefe Saite oben (Blick von oben auf die Gitarre).
  final bool lowStringOnTop;

  /// Gewählte Lage (Bünde): Der Rest wird abgedunkelt. Null = ganzes Griffbrett.
  final int? windowFrom;
  final int? windowTo;

  /// Stellen, die gerade klingen (leuchtender Ring).
  final Set<FretPosition> sounding;

  final void Function(FretPosition p)? onTap;

  /// Rechtsklick oder langes Drücken auf eine Stelle. [at]: Stelle für das
  /// Menü am Computer, null auf dem Handy (dann als Blatt von unten).
  final void Function(FretPosition p, Offset? at)? onMenu;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        final geo = BoardGeometry(size, frets: guitar.frets, leftHanded: leftHanded, lowStringOnTop: lowStringOnTop);
        final touchDesktop =
            Theme.of(context).platform == TargetPlatform.windows ||
            Theme.of(context).platform == TargetPlatform.linux ||
            Theme.of(context).platform == TargetPlatform.macOS;
        return MouseRegion(
          cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: onTap == null
                ? null
                : (d) {
                    final p = geo.positionAt(d.localPosition);
                    if (p != null && guitar.playable(p)) onTap!(p);
                  },
            onSecondaryTapUp: onMenu == null
                ? null
                : (d) {
                    final p = geo.positionAt(d.localPosition);
                    if (p != null && guitar.playable(p)) onMenu!(p, d.globalPosition);
                  },
            onLongPressStart: onMenu == null
                ? null
                : (d) {
                    final p = geo.positionAt(d.localPosition);
                    if (p != null && guitar.playable(p)) onMenu!(p, touchDesktop ? d.globalPosition : null);
                  },
            supportedDevices: const {
              PointerDeviceKind.mouse,
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.trackpad,
            },
            child: CustomPaint(
              size: size,
              painter: _BoardPainter(
                geo: geo,
                guitar: guitar,
                dots: dots,
                naming: naming,
                windowFrom: windowFrom,
                windowTo: windowTo,
                sounding: sounding,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Lage der Saiten und Bünde in einem Rechteck.
class BoardGeometry {
  BoardGeometry(this.size, {required this.frets, this.leftHanded = false, this.lowStringOnTop = false});

  final Size size;
  final int frets;
  final bool leftHanded;
  final bool lowStringOnTop;

  /// Platz für die Saitennamen.
  static const labelWidth = 30.0;

  /// Platz für die Bundnummern unten.
  static const numbersHeight = 24.0;

  /// Breite der Zone für leere Saiten im Verhältnis zu einem Bund.
  static const openZone = 0.85;

  double get fretWidth => (size.width - labelWidth) / (frets + openZone);
  double get boardTop => 2;
  double get boardBottom => size.height - numbersHeight;
  double get stringGap => (boardBottom - boardTop) / 6;

  /// Abstand vom Rand der Saitennamen (in Spielrichtung, vor dem Spiegeln).
  double get _nut => labelWidth + fretWidth * openZone;

  /// x in Spielrichtung → x auf dem Bildschirm (Linkshänder: gespiegelt).
  double x(double v) => leftHanded ? size.width - v : v;

  /// Sattel (Bildschirm).
  double get nutX => x(_nut);

  /// Bundstäbchen [f] (Bildschirm), 0 = Sattel.
  double wireX(int f) => x(_nut + f * fretWidth);

  /// Mitte der Saitennamen.
  double get labelX => x(labelWidth / 2);

  int rowOf(int string) => lowStringOnTop ? 6 - string : string - 1;
  double stringY(int string) => boardTop + (rowOf(string) + 0.5) * stringGap;

  /// Mitte eines Bundes (0 = leere Saite).
  double fretCenterX(int fret) =>
      fret == 0 ? x(labelWidth + fretWidth * openZone / 2) : x(_nut + (fret - 0.5) * fretWidth);

  Offset centerOf(FretPosition p) => Offset(fretCenterX(p.fret), stringY(p.string));

  /// Welche Stelle liegt unter [o]? Null ausserhalb.
  FretPosition? positionAt(Offset o) {
    if (o.dy < boardTop || o.dy > boardBottom + 6) return null;
    final v = leftHanded ? size.width - o.dx : o.dx;
    if (v < labelWidth * 0.5) return null;
    final row = ((o.dy - boardTop) / stringGap).floor().clamp(0, 5);
    final string = lowStringOnTop ? 6 - row : row + 1;
    final fret = v < _nut ? 0 : (((v - _nut) / fretWidth).floor() + 1).clamp(1, frets);
    return FretPosition(string, fret);
  }

  double get dotRadius => min(stringGap * 0.44, fretWidth * 0.42);

  /// Rechteck zwischen zwei Bundstäbchen (für Abdunkeln), [from] bis [to] einschliesslich.
  Rect cells(int from, int to) {
    final a = from == 0 ? x(labelWidth) : wireX(from - 1);
    final b = wireX(to);
    return Rect.fromLTRB(min(a, b), boardTop, max(a, b), boardBottom);
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.geo,
    required this.guitar,
    required this.dots,
    required this.naming,
    required this.windowFrom,
    required this.windowTo,
    required this.sounding,
  });

  final BoardGeometry geo;
  final Guitar guitar;
  final List<BoardDot> dots;
  final NoteNaming naming;
  final int? windowFrom;
  final int? windowTo;
  final Set<FretPosition> sounding;

  static const _wood = Color(0xFF5B3A26);
  static const _woodDark = Color(0xFF452A1A);
  static const _fret = Color(0xFFC9CAD8);
  static const _nut = Color(0xFFF1E9D2);
  static const _string = Color(0xFFE9DDC2);
  static const _inlay = Color(0xFFEFE6D2);
  static const _dotInk = Color(0xFF16171C);

  @override
  void paint(Canvas canvas, Size size) {
    final g = geo;
    final frets = guitar.frets;
    final board = g.cells(1, frets);
    final open = g.cells(0, 0);
    const r = Radius.circular(10);

    // Holz
    canvas.drawRRect(
      g.leftHanded
          ? RRect.fromRectAndCorners(board, topLeft: r, bottomLeft: r)
          : RRect.fromRectAndCorners(board, topRight: r, bottomRight: r),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_woodDark, _wood, _woodDark],
        ).createShader(board),
    );
    // Zone der leeren Saiten, wie die Kopfplatte
    canvas.drawRRect(
      g.leftHanded
          ? RRect.fromRectAndCorners(open, topRight: r, bottomRight: r)
          : RRect.fromRectAndCorners(open, topLeft: r, bottomLeft: r),
      Paint()..color = ProvaColors.line,
    );

    // Einlagen
    final inlay = Paint()..color = _inlay.withValues(alpha: 0.85);
    final midY = (g.boardTop + g.boardBottom) / 2;
    final ir = min(g.stringGap, g.fretWidth) * 0.15;
    for (var f = 1; f <= frets; f++) {
      final x = g.fretCenterX(f);
      if (f % 12 == 0) {
        canvas.drawCircle(Offset(x, g.boardTop + g.stringGap * 1.5), ir, inlay);
        canvas.drawCircle(Offset(x, g.boardBottom - g.stringGap * 1.5), ir, inlay);
      } else if (const {3, 5, 7, 9}.contains(f % 12)) {
        canvas.drawCircle(Offset(x, midY), ir, inlay);
      }
    }

    // Bundstäbchen und Sattel
    final fretPaint = Paint()
      ..color = _fret
      ..strokeWidth = 2.6;
    for (var f = 1; f <= frets; f++) {
      final x = g.wireX(f);
      canvas.drawLine(Offset(x, g.boardTop), Offset(x, g.boardBottom), fretPaint);
    }
    final nx = g.nutX;
    canvas.drawRect(
      Rect.fromLTRB(g.leftHanded ? nx - 2 : nx - 5, g.boardTop, g.leftHanded ? nx + 5 : nx + 2, g.boardBottom),
      Paint()..color = _nut,
    );

    // Hinter dem Kapodaster und ausserhalb der Lage: abgedunkelt
    final shade = Paint()..color = Colors.black.withValues(alpha: 0.5);
    final capo = guitar.capo;
    if (capo > 0) canvas.drawRect(g.cells(0, capo - 1), shade);
    final from = windowFrom, to = windowTo;
    if (from != null && to != null) {
      final soft = Paint()..color = Colors.black.withValues(alpha: 0.42);
      if (from > capo) canvas.drawRect(g.cells(capo, from - 1), soft);
      if (to < frets) canvas.drawRect(g.cells(to + 1, frets), soft);
    }

    // Saiten (tiefe dicker) und Namen
    for (var s = 1; s <= 6; s++) {
      final y = g.stringY(s);
      final open = guitar.tuning.strings[s - 1];
      canvas.drawLine(
        Offset(g.x(BoardGeometry.labelWidth), y),
        Offset(g.x(size.width), y),
        Paint()
          ..color = _string
          ..strokeWidth = 1.1 + (open.midi < 50 ? 1.8 : (open.midi < 58 ? 1.0 : 0.3)) + (6 - s) * 0.12,
      );
      final name = noteName(open.note, naming);
      _text(
        canvas,
        // Deutsch wie üblich: tiefe Oktave gross (E A), ab der kleinen Oktave klein (d g h e).
        naming == NoteNaming.german && open.midi >= 48 ? name.toLowerCase() : name,
        Offset(g.labelX, y),
        display(min(18, g.stringGap * 0.55), color: ProvaColors.muted, weight: FontWeight.w600),
        maxWidth: BoardGeometry.labelWidth - 2,
      );
    }

    // Kapodaster: Balken über alle Saiten im Bund des Kapodasters
    if (capo > 0) {
      final cx = g.fretCenterX(capo);
      final w = g.fretWidth * 0.5;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(cx - w / 2, g.boardTop - 1, cx + w / 2, g.boardBottom + 1),
          Radius.circular(w / 2),
        ),
        Paint()..color = const Color(0xFF2B2D33).withValues(alpha: 0.9),
      );
    }

    // Bundnummern: Einlagen, Kapodaster und Grenzen der Lage
    final numbered = <int>{
      0,
      for (var f = 1; f <= frets; f++)
        if (const {3, 5, 7, 9, 0}.contains(f % 12)) f,
    };
    if (capo > 0) numbered.add(capo);
    if (from != null && to != null) numbered.addAll([from, to]);
    for (final f in numbered) {
      if (f > frets) continue;
      final strong = (from != null && (f == from || f == to)) || f == capo && capo > 0;
      _text(
        canvas,
        '$f',
        Offset(g.fretCenterX(f), g.boardBottom + BoardGeometry.numbersHeight / 2 + 1),
        display(14, color: strong ? ProvaColors.ink : ProvaColors.muted, weight: FontWeight.w700),
      );
    }

    // Punkte
    final dot = g.dotRadius;
    for (final d in dots) {
      final c = g.centerOf(d.position);
      final ring = sounding.contains(d.position);
      if (ring) {
        canvas.drawCircle(
          c,
          dot + 7,
          Paint()
            ..color = ProvaColors.teal.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
      }
      final rect = Rect.fromCircle(center: c, radius: dot);
      switch (d.kind) {
        case DotKind.root:
          canvas.drawCircle(c.translate(0, 1.5), dot, Paint()..color = Colors.black38);
          canvas.drawCircle(c, dot, Paint()..shader = gradientOf(ProvaColors.brand).createShader(rect));
          _label(canvas, d.label, c, dot, Colors.white);
        case DotKind.note:
          canvas.drawCircle(c.translate(0, 1.5), dot, Paint()..color = Colors.black38);
          canvas.drawCircle(c, dot, Paint()..color = Colors.white);
          _label(canvas, d.label, c, dot, _dotInk);
        case DotKind.faded:
          canvas.drawCircle(c, dot * 0.86, Paint()..color = Colors.white.withValues(alpha: 0.16));
          _label(canvas, d.label, c, dot * 0.86, Colors.white.withValues(alpha: 0.5));
        case DotKind.changed:
          canvas.drawCircle(c.translate(0, 1.5), dot, Paint()..color = Colors.black38);
          canvas.drawCircle(c, dot, Paint()..shader = gradientOf(ProvaColors.sun).createShader(rect));
          _label(canvas, d.label, c, dot, _dotInk);
        case DotKind.missing:
          canvas.drawCircle(c, dot * 0.84, Paint()..color = Colors.black.withValues(alpha: 0.25));
          _dashedCircle(canvas, c, dot * 0.84, Colors.white.withValues(alpha: 0.7));
          _label(canvas, d.label, c, dot * 0.84, Colors.white.withValues(alpha: 0.75));
        case DotKind.chordRoot:
          canvas.drawCircle(c.translate(0, 1.5), dot, Paint()..color = Colors.black38);
          canvas.drawCircle(c, dot, Paint()..shader = gradientOf(ProvaColors.mint).createShader(rect));
          _label(canvas, d.label, c, dot, Colors.white);
        case DotKind.chord:
          canvas.drawCircle(c.translate(0, 1.5), dot, Paint()..color = Colors.black38);
          canvas.drawCircle(c, dot, Paint()..color = Colors.white);
          canvas.drawCircle(
            c,
            dot - 2,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..shader = gradientOf(ProvaColors.mint).createShader(rect),
          );
          _label(canvas, d.label, c, dot * 0.92, _dotInk);
      }
      if (ring) {
        canvas.drawCircle(
          c,
          dot + 2.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = ProvaColors.teal,
        );
      }
    }
  }

  /// Gestrichelter Kreis (Ton der anderen Tonleiter beim Vergleich).
  void _dashedCircle(Canvas canvas, Offset c, double r, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color;
    const dashes = 12;
    const sweep = 2 * pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), i * sweep, sweep * 0.55, false, paint);
    }
  }

  /// Beschriftung in einem Punkt, notfalls kleiner, damit sie hineinpasst.
  void _label(Canvas canvas, String text, Offset c, double radius, Color color) {
    _text(canvas, text, c, display(radius * 0.92, color: color), maxWidth: radius * 1.7);
  }

  void _text(Canvas canvas, String text, Offset center, TextStyle style, {double? maxWidth}) {
    var tp = TextPainter(
      text: TextSpan(text: text, style: style.copyWith(height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    if (maxWidth != null && tp.width > maxWidth) {
      final k = maxWidth / tp.width;
      tp = TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(height: 1, fontSize: style.fontSize! * k),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}
