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

  /// Beim Üben: hier getippt, aber der Ton gehört nicht hin (roter Ring).
  wrong,

  /// Beim Üben: eine Stelle, die nicht gefunden und dann gezeigt wurde
  /// (weisser Ring).
  revealed,
}

/// Ein Punkt auf dem Griffbrett.
class BoardDot {
  const BoardDot(this.position, this.label, this.kind);
  final FretPosition position;
  final String label;
  final DotKind kind;
}

/// Das Griffbrett: Holz, Bünde, Saiten und die Töne als Punkte. Die Bünde
/// werden nach oben schmaler wie auf einer echten Gitarre.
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
  BoardGeometry(this.size, {required this.frets, this.leftHanded = false, this.lowStringOnTop = false}) {
    // Echte Abstände: Bund n liegt bei L · (1 − 2^(−n/12)).
    final wood = size.width - _nut;
    final scaleLength = wood / (1 - pow(2, -frets / 12));
    final real = [for (var f = 0; f <= frets; f++) scaleLength * (1 - pow(2, -f / 12))];
    // Auf schmalen Bildschirmen würden die letzten Bünde zu schmal zum Lesen
    // und Treffen. Dann nähern sich die Abstände gerade so weit an, wie nötig.
    final even = wood / frets;
    final last = real[frets] - real[frets - 1];
    final need = min(minFretWidth, even);
    final t = last >= need || even - last < 0.01 ? 0.0 : ((need - last) / (even - last)).clamp(0.0, 1.0);
    _wires = [for (var f = 0; f <= frets; f++) _nut + real[f] * (1 - t) + even * f * t];
  }

  final Size size;
  final int frets;
  final bool leftHanded;
  final bool lowStringOnTop;

  /// Bundstäbchen in Spielrichtung, 0 = Sattel.
  late final List<double> _wires;

  /// Platz für die Bundnummern unten.
  static const numbersHeight = 24.0;

  /// Schmaler soll kein Bund werden.
  static const minFretWidth = 28.0;

  /// So hoch ist das Holz im Verhältnis zur Breite: flach wie ein echter Hals.
  static const heightRatio = 0.198;

  double get boardTop => 0;
  double get boardBottom => size.height - numbersHeight;
  double get _height => boardBottom - boardTop;

  /// Alles wächst mit der Höhe des Holzes (228 = Grösse der Zeichnung).
  double get _k => (_height / 228).clamp(0.7, 1.6);

  /// Platz für die Saitennamen.
  double get labelWidth => 20 * _k;

  /// Sattel in Spielrichtung: davor die Saitennamen und die leeren Saiten.
  double get _nut => labelWidth + 34 * _k;

  /// Holz über der höchsten und unter der tiefsten Saite.
  double get _edge => _height * 0.079;
  double get stringGap => (_height - 2 * _edge) / 5;

  /// x in Spielrichtung → x auf dem Bildschirm (Linkshänder: gespiegelt).
  double x(double v) => leftHanded ? size.width - v : v;

  /// Sattel (Bildschirm).
  double get nutX => x(_nut);

  /// Bundstäbchen [f] (Bildschirm), 0 = Sattel.
  double wireX(int f) => x(_wires[f]);

  /// Breite eines Bundes, 0 = Zone der leeren Saiten.
  double widthOf(int fret) => fret == 0 ? _nut - labelWidth : _wires[fret] - _wires[fret - 1];

  /// Mitte der Saitennamen.
  double get labelX => x(labelWidth * 0.35);

  int rowOf(int string) => lowStringOnTop ? 6 - string : string - 1;
  double stringY(int string) => boardTop + _edge + rowOf(string) * stringGap;

  /// Mitte eines Bundes (0 = leere Saite).
  double fretCenterX(int fret) =>
      fret == 0 ? x(labelWidth + (_nut - labelWidth) / 2 - 2) : x((_wires[fret - 1] + _wires[fret]) / 2);

  Offset centerOf(FretPosition p) => Offset(fretCenterX(p.fret), stringY(p.string));

  /// Welche Stelle liegt unter [o]? Null ausserhalb.
  FretPosition? positionAt(Offset o) {
    if (o.dy < boardTop - 4 || o.dy > boardBottom + 6) return null;
    final v = leftHanded ? size.width - o.dx : o.dx;
    if (v < labelWidth * 0.5) return null;
    final row = ((o.dy - boardTop - _edge) / stringGap).round().clamp(0, 5);
    final string = lowStringOnTop ? 6 - row : row + 1;
    var fret = 0;
    while (fret < frets && v >= _wires[fret]) {
      fret++;
    }
    return FretPosition(string, fret);
  }

  /// Halber Durchmesser der Punkte. In schmalen Bünden etwas kleiner.
  double dotRadius(int fret) => min(stringGap * 0.405, widthOf(fret) * 0.47);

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

  static const _wood = Color(0xFF43291D);
  static const _woodDark = Color(0xFF33201A);
  static const _wire = Color(0xFFB9BDC5);
  static const _nutColor = Color(0xFFE9DFC8);
  static const _string = Color(0xFFD9D3C4);
  static const _inlay = Color(0xFFD8CCAE);
  static const _paper = Color(0xFFF3F4F6);
  static const _dotInk = Color(0xFF16171C);

  @override
  void paint(Canvas canvas, Size size) {
    final g = geo;
    final frets = guitar.frets;
    final board = g.cells(1, frets);
    final dark = ProvaColors.isDark;
    const r = Radius.circular(6);
    final wood = g.leftHanded
        ? RRect.fromRectAndCorners(board, topLeft: r, bottomLeft: r)
        : RRect.fromRectAndCorners(board, topRight: r, bottomRight: r);

    // Holz
    canvas.drawRRect(
      wood,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_wood, _woodDark],
        ).createShader(board),
    );

    // Einlagen
    final inlay = Paint()..color = _inlay.withValues(alpha: 0.45);
    final midY = (g.boardTop + g.boardBottom) / 2;
    final ir = g.stringGap * 0.105;
    for (var f = 1; f <= frets; f++) {
      final x = g.fretCenterX(f);
      if (f % 12 == 0) {
        canvas.drawCircle(Offset(x, midY - g.stringGap), ir, inlay);
        canvas.drawCircle(Offset(x, midY + g.stringGap), ir, inlay);
      } else if (const {3, 5, 7, 9}.contains(f % 12)) {
        canvas.drawCircle(Offset(x, midY), ir, inlay);
      }
    }

    // Bundstäbchen und Sattel
    final fretPaint = Paint()
      ..color = _wire.withValues(alpha: 0.6)
      ..strokeWidth = 2;
    for (var f = 1; f < frets; f++) {
      final x = g.wireX(f);
      canvas.drawLine(Offset(x, g.boardTop), Offset(x, g.boardBottom), fretPaint);
    }
    final nx = g.nutX;
    canvas.drawRect(
      Rect.fromLTRB(g.leftHanded ? nx : nx - 4, g.boardTop, g.leftHanded ? nx + 4 : nx, g.boardBottom),
      Paint()..color = dark ? _nutColor : const Color(0xFFCDBF9F),
    );

    // Saiten (tiefe dicker) und Namen
    for (var s = 1; s <= 6; s++) {
      final y = g.stringY(s);
      final open = guitar.tuning.strings[s - 1];
      final width = 1 + (s - 1) * 0.3;
      canvas.drawLine(
        Offset(g.nutX, y),
        Offset(g.x(size.width), y),
        Paint()
          ..color = _string.withValues(alpha: 0.85)
          ..strokeWidth = width,
      );
      // Vor dem Sattel liegen die Saiten über dem Hintergrund.
      canvas.drawLine(
        Offset(g.x(g.labelWidth), y),
        Offset(g.nutX + (g.leftHanded ? 4 : -4), y),
        Paint()
          ..color = dark ? _string.withValues(alpha: 0.6) : const Color(0xFF9A927F)
          ..strokeWidth = width,
      );
      final name = noteName(open.note, naming);
      _text(
        canvas,
        // Deutsch wie üblich: tiefe Oktave gross (E A), ab der kleinen Oktave klein (d g h e).
        naming == NoteNaming.german && open.midi >= 48 ? name.toLowerCase() : name,
        Offset(g.labelX, y),
        body((g.stringGap * 0.32).clamp(11, 16), color: ProvaColors.muted, weight: FontWeight.w500),
        maxWidth: g.labelWidth - 3,
      );
    }

    // Hinter dem Kapodaster und ausserhalb der Lage: abgedunkelt
    final capo = guitar.capo;
    final from = windowFrom, to = windowTo;
    canvas.save();
    canvas.clipRRect(wood);
    if (capo > 0) canvas.drawRect(g.cells(1, capo), Paint()..color = Colors.black.withValues(alpha: 0.45));
    if (from != null && to != null) {
      final soft = Paint()..color = Colors.black.withValues(alpha: 0.4);
      if (from > max(capo, 1)) canvas.drawRect(g.cells(max(capo + 1, 1), from - 1), soft);
      if (to < frets) canvas.drawRect(g.cells(to + 1, frets), soft);
    }
    canvas.restore();

    // Kapodaster: Balken über alle Saiten im Bund des Kapodasters
    if (capo > 0) {
      final cx = g.fretCenterX(capo);
      final w = min(g.widthOf(capo) * 0.62, g.stringGap * 1.1);
      final bar = RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - w / 2, g.boardTop - 3, cx + w / 2, g.boardBottom + 3),
        Radius.circular(w * 0.3),
      );
      canvas.drawRRect(bar, Paint()..color = const Color(0xFF15161A));
      canvas.drawRRect(
        bar,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFF4A4D57),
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
        Offset(g.fretCenterX(f), g.boardBottom + BoardGeometry.numbersHeight / 2 + 2),
        body(
          12,
          color: strong ? ProvaColors.ink : ProvaColors.muted,
          weight: strong ? FontWeight.w600 : FontWeight.w500,
        ),
      );
    }

    // Punkte
    for (final d in dots) {
      final c = g.centerOf(d.position);
      final fret = d.position.fret;
      final dot = g.dotRadius(fret);
      final ring = sounding.contains(d.position);
      // Punkte der leeren Saiten liegen im hellen Design auf hellem Grund.
      final onPaper = fret == 0 && !dark;
      if (ring) {
        canvas.drawCircle(
          c,
          dot + 5,
          Paint()
            ..color = ProvaColors.teal.withValues(alpha: 0.4)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      final rect = Rect.fromCircle(center: c, radius: dot);
      void plain() {
        canvas.drawCircle(c, dot, Paint()..color = _paper);
        if (onPaper) {
          canvas.drawCircle(
            c,
            dot - 0.5,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = const Color(0xFF9A9FAA),
          );
        }
      }

      switch (d.kind) {
        case DotKind.root:
          canvas.drawCircle(c, dot, Paint()..shader = gradientOf(ProvaColors.rootDot).createShader(rect));
          _label(canvas, d.label, c, dot, Colors.white);
        case DotKind.note:
          plain();
          _label(canvas, d.label, c, dot, _dotInk);
        case DotKind.faded:
          // Deckend, damit keine Saite durch die Schrift läuft.
          final fill = fret > 0 ? const Color(0xFF33251F) : (dark ? const Color(0xFF1B1D21) : const Color(0xFFDFE2E8));
          canvas.drawCircle(c, dot, Paint()..color = fill);
          _label(canvas, d.label, c, dot, onPaper ? const Color(0xFF7C818C) : _paper.withValues(alpha: 0.45));
        case DotKind.changed:
          canvas.drawCircle(c, dot, Paint()..shader = gradientOf(ProvaColors.sun).createShader(rect));
          _label(canvas, d.label, c, dot, _dotInk);
        case DotKind.missing:
          final line = onPaper ? const Color(0xFF686D78) : const Color(0xFFC9CCD3);
          canvas.drawCircle(c, dot, Paint()..color = onPaper ? ProvaColors.background : const Color(0xFF2C1F18));
          _dashedCircle(canvas, c, dot - 0.75, line);
          _label(canvas, d.label, c, dot, line);
        case DotKind.chordRoot:
          canvas.drawCircle(c, dot, Paint()..shader = gradientOf(ProvaColors.mint).createShader(rect));
          _label(canvas, d.label, c, dot, _dotInk);
        case DotKind.chord:
          plain();
          _ring(canvas, c, dot - 1.5, 3, null, gradientOf(ProvaColors.mint).createShader(rect));
          _label(canvas, d.label, c, dot * 0.94, _dotInk);
        case DotKind.wrong:
          canvas.drawCircle(c, dot, Paint()..color = const Color(0xFF2A1416));
          _ring(canvas, c, dot - 1.25, 2.5, const Color(0xFFFF6E7A), null);
          _label(canvas, d.label, c, dot, const Color(0xFFFFC2C7));
        case DotKind.revealed:
          final line = onPaper ? _dotInk : _paper;
          canvas.drawCircle(c, dot, Paint()..color = onPaper ? ProvaColors.background : const Color(0xFF2C1F18));
          _ring(canvas, c, dot - 1.25, 2.5, line, null);
          _label(canvas, d.label, c, dot, line);
      }
      if (ring) _ring(canvas, c, dot + 2, 2.5, ProvaColors.teal, null);
    }
  }

  void _ring(Canvas canvas, Offset c, double r, double width, Color? color, Shader? shader) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    if (color != null) p.color = color;
    if (shader != null) p.shader = shader;
    canvas.drawCircle(c, r, p);
  }

  /// Gestrichelter Kreis (Ton der anderen Tonleiter beim Vergleich).
  void _dashedCircle(Canvas canvas, Offset c, double r, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    const dashes = 14;
    const sweep = 2 * pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), i * sweep, sweep * 0.55, false, paint);
    }
  }

  /// Beschriftung in einem Punkt, notfalls kleiner, damit sie hineinpasst.
  void _label(Canvas canvas, String text, Offset c, double radius, Color color) {
    _text(
      canvas,
      text,
      c,
      display(radius * 0.84, color: color, weight: FontWeight.w600),
      maxWidth: radius * 1.66,
    );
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
