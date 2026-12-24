import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// Apple-calibrated pressable:
/// - Responds on pointer-DOWN (not release) — Apple HIG §Response
/// - Scale 0.97 at 100ms ease-out — Emil's button feel
/// - Light haptic on down, no haptic on cancel
class BouncingPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleTarget;
  final bool enableHaptics;
  final BorderRadius? borderRadius;

  const BouncingPressable({
    super.key,
    required this.child,
    this.onTap,
    this.scaleTarget = 0.97,
    this.enableHaptics = true,
    this.borderRadius,
  });

  @override
  State<BouncingPressable> createState() => _BouncingPressableState();
}

class _BouncingPressableState extends State<BouncingPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    // Use an AnimationController so the animation is interruptible mid-flight
    // (Apple principle §3: interruptibility)
    _ctrl = AnimationController(
      vsync: this,
      duration: AppTheme.durationPress,       // 100ms — press feedback
      reverseDuration: AppTheme.durationFast, // 160ms — release (faster exit)
    );
    _scale = Tween<double>(begin: 1.0, end: widget.scaleTarget).animate(
      CurvedAnimation(parent: _ctrl, curve: AppTheme.emilEaseOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.onTap == null) return;
    _ctrl.forward();
    if (widget.enableHaptics) HapticFeedback.lightImpact();
  }

  void _onTapUp(TapUpDetails _) => _ctrl.reverse();
  void _onTapCancel() => _ctrl.reverse();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _scale,
        builder: (context, child) => Transform.scale(
          scale: _scale.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
