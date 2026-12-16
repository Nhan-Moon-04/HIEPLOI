import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/appearance_provider.dart';

/// Curved brand hero header backdrop shared by Dashboard, Login, Splash & Profile Hero Card
/// (mirrors IMEX N / XNK Android AppHeaderBackdrop).
class AppHeaderBackdrop extends ConsumerWidget {
  final double? height;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final Widget? child;
  final List<Color>? overrideGradient;

  const AppHeaderBackdrop({
    super.key,
    this.height,
    this.padding,
    this.borderRadius = const BorderRadius.vertical(bottom: Radius.circular(28)),
    this.child,
    this.overrideGradient,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appearanceProvider);
    final colors = overrideGradient ?? app.headerGradient;

    final bg = Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
        ),
        // Subtle ambient top-right orb
        Positioned(
          top: -42,
          right: -28,
          child: IgnorePointer(
            child: Container(
              width: 175,
              height: 175,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.17),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Subtle ambient bottom-left orb
        Positioned(
          bottom: -56,
          left: -34,
          child: IgnorePointer(
            child: Container(
              width: 155,
              height: 155,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.11),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (height != null && child == null) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: SizedBox(width: double.infinity, height: height, child: bg),
      );
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        children: [
          Positioned.fill(child: bg),
          SizedBox(
            width: double.infinity,
            height: height,
            child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
          ),
        ],
      ),
    );
  }
}
