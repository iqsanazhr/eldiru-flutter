import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Emil Kowalski Design Engineering motion curves (custom ease-out & iOS drawer curves).
class EmilCurves {
  EmilCurves._();

  /// Strong ease-out: cubic-bezier(0.23, 1, 0.32, 1) — responsive UI feedback & entrances.
  static const Curve easeOut = Cubic(0.23, 1.0, 0.32, 1.0);

  /// Strong ease-in-out: cubic-bezier(0.77, 0, 0.175, 1) — on-screen morphing & sliding.
  static const Curve easeInOut = Cubic(0.77, 0.0, 0.175, 1.0);

  /// iOS-like drawer / tab pill curve: cubic-bezier(0.32, 0.72, 0, 1).
  static const Curve iosDrawer = Cubic(0.32, 0.72, 0.0, 1.0);
}

/// Subtle tactile scale(0.97) on press with 140ms custom ease-out curve.
class EmilPressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;

  const EmilPressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
  });

  @override
  State<EmilPressableScale> createState() => _EmilPressableScaleState();
}

class _EmilPressableScaleState extends State<EmilPressableScale> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed != next && (widget.onTap != null || widget.onLongPress != null)) {
      setState(() => _pressed = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) {
        _setPressed(false);
        widget.onTap?.call();
      },
      onTapCancel: () => _setPressed(false),
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              _setPressed(false);
              widget.onLongPress?.call();
            },
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: EmilCurves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Apple / KasKu continuous squircle card with subtle hairline border & multi-layer cobalt shadow.
class EmilSquircleCard extends StatelessWidget {
  final Widget child;
  final double cornerRadius;
  final Color backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const EmilSquircleCard({
    super.key,
    required this.child,
    this.cornerRadius = 24,
    this.backgroundColor = AppColors.surface,
    this.borderColor,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(cornerRadius * 2.1),
      side: BorderSide(
        color: borderColor ?? AppColors.ink.withOpacity(0.065),
        width: 0.75,
      ),
    );

    final body = Container(
      decoration: ShapeDecoration(
        color: backgroundColor,
        shape: shape,
        shadows: AppColors.copilotCardShadow,
      ),
      padding: padding,
      child: child,
    );

    if (onTap == null) return body;
    return EmilPressableScale(onTap: onTap, child: body);
  }
}

/// Subtle staggered reveal (opacity 0 -> 1 + translateY 8px -> 0, never scale(0)).
class EmilStaggerReveal extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration staggerStep;

  const EmilStaggerReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.staggerStep = const Duration(milliseconds: 40),
  });

  @override
  State<EmilStaggerReveal> createState() => _EmilStaggerRevealState();
}

class _EmilStaggerRevealState extends State<EmilStaggerReveal> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    final delayMs = (widget.index.clamp(0, 8)) * widget.staggerStep.inMilliseconds;
    if (delayMs == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    } else {
      Future<void>.delayed(Duration(milliseconds: delayMs), () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) return widget.child;

    return AnimatedOpacity(
      opacity: _visible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 220),
      curve: EmilCurves.easeOut,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : const Offset(0, 0.03),
        duration: const Duration(milliseconds: 240),
        curve: EmilCurves.easeOut,
        child: widget.child,
      ),
    );
  }
}
