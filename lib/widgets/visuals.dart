import 'package:flutter/material.dart';

import '../app/theme.dart';

extension ScreenFit on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);

  /// Wenig Höhe (Handy quer, kleines Fenster).
  bool get compact => MediaQuery.sizeOf(this).height < 520;

  /// Rand der Bildschirme. Viel Luft am Computer, auf dem Handy so viel,
  /// dass die runden Ecken nichts abschneiden.
  EdgeInsets get screenPadding => compact
      ? const EdgeInsets.fromLTRB(28, 12, 28, 10)
      : (screenSize.width < 900
            ? const EdgeInsets.fromLTRB(28, 24, 28, 28)
            : const EdgeInsets.fromLTRB(64, 36, 64, 40));
}

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: ProvaColors.background, child: child);
}

class ProvaCard extends StatelessWidget {
  const ProvaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 22,
    this.color,
    this.borderColor,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;

  /// Weiches Leuchten in der Karte.
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? ProvaColors.line),
    );
    Widget content = Padding(padding: padding, child: child);
    if (gradient != null) {
      content = DecoratedBox(
        decoration: BoxDecoration(gradient: gradient),
        child: content,
      );
    }
    return Material(
      color: color ?? ProvaColors.card,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

class ProvaLogo extends StatelessWidget {
  const ProvaLogo({super.key, this.size = 46});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset('assets/brand/prova_icon.png', width: size, height: size, filterQuality: FilterQuality.medium),
    );
  }
}
