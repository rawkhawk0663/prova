import 'package:flutter/material.dart';

import '../app/theme.dart';

extension ScreenFit on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);

  /// Wenig Höhe (Handy quer, kleines Fenster).
  bool get compact => MediaQuery.sizeOf(this).height < 520;

  /// Schmal (Handy hochkant).
  bool get narrow => MediaQuery.sizeOf(this).width < 600;

  /// Rand der Bildschirme.
  EdgeInsets get screenPadding => compact
      ? const EdgeInsets.fromLTRB(16, 10, 16, 10)
      : (narrow ? const EdgeInsets.fromLTRB(16, 14, 16, 16) : const EdgeInsets.fromLTRB(28, 20, 28, 24));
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

class GradientIcon extends StatelessWidget {
  const GradientIcon(this.icon, {super.key, required this.colors, this.size = 52, this.circle = false, this.child});

  final IconData? icon;
  final List<Color> colors;
  final double size;
  final bool circle;

  /// Statt des Symbols (z. B. ein Buchstabe).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: gradientOf(colors),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(size * 0.31),
      ),
      child: child ?? Icon(icon, color: ProvaColors.onGradient, size: size * 0.52),
    );
  }
}

class GradientTint extends StatelessWidget {
  const GradientTint({super.key, required this.colors, required this.child});
  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ShaderMask(blendMode: BlendMode.srcIn, shaderCallback: (r) => gradientOf(colors).createShader(r), child: child);
}

class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.colors,
    this.secondary = false,
    this.height = 54,
    this.fontSize = 18,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final List<Color>? colors;
  final bool secondary;
  final double height;
  final double fontSize;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final small = context.compact;
    final height = small ? (this.height * 0.8).clamp(40.0, 52.0) : this.height;
    final fontSize = small ? this.fontSize * 0.86 : this.fontSize;
    final enabled = onPressed != null;
    final colors = this.colors ?? ProvaColors.brand;
    final plain = secondary || !enabled;
    final fg = plain ? (enabled ? ProvaColors.ink : ProvaColors.muted) : ProvaColors.onGradient;
    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, color: fg, size: fontSize * 1.25), SizedBox(width: fontSize * 0.45)],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: plain ? body(fontSize * 0.92, color: fg, weight: FontWeight.w600) : display(fontSize, color: fg),
          ),
        ),
      ],
    );
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height),
        gradient: plain ? null : gradientOf(colors, horizontal: true),
        color: plain ? ProvaColors.cardHigh : null,
        border: plain ? Border.all(color: ProvaColors.line) : null,
        boxShadow: plain ? null : glowOf(colors, strength: 0.32),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(height),
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 0.45),
            child: row,
          ),
        ),
      ),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onPressed, this.tooltip, this.size});

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final size = this.size ?? (context.compact ? 42.0 : 52.0);
    final button = Material(
      color: ProvaColors.card,
      shape: CircleBorder(side: BorderSide(color: ProvaColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: size * 0.48, color: onPressed == null ? ProvaColors.muted : ProvaColors.ink),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.child, this.onTap, this.height, this.color});
  final Widget child;
  final VoidCallback? onTap;
  final double? height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final height = this.height ?? (context.compact ? 40.0 : 48.0);
    return Material(
      color: color ?? ProvaColors.card,
      shape: StadiumBorder(side: BorderSide(color: ProvaColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: height,
          padding: EdgeInsets.fromLTRB(height * 0.15, 0, height * 0.36, 0),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
    this.icon = Icons.arrow_back_rounded,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final List<Widget> trailing;
  final IconData icon;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final small = context.compact;
    return Row(
      children: [
        RoundIconButton(
          icon: icon,
          tooltip: icon == Icons.close_rounded ? 'OK' : null,
          onPressed: onBack ?? () => Navigator.of(context).maybePop(),
        ),
        SizedBox(width: small ? 12 : 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(title, maxLines: 1, style: display(small ? 22 : 32)),
              ),
              if (subtitle != null && !small)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(15, color: ProvaColors.muted),
                ),
            ],
          ),
        ),
        for (final t in trailing) ...[SizedBox(width: small ? 8 : 10), t],
      ],
    );
  }
}

class ProvaLogo extends StatelessWidget {
  const ProvaLogo({super.key, this.size = 46, this.glow = false});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.22),
        boxShadow: glow ? glowOf(ProvaColors.brand, strength: 0.4, blur: size * 0.5) : null,
      ),
      child: Image.asset('assets/brand/prova_icon.png', width: size, height: size, filterQuality: FilterQuality.medium),
    );
  }
}
