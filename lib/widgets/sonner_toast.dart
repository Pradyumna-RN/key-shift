import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum SonnerType { success, info, warning, error }

/// Apple-style notification banner:
/// - scale(0.95)+translateY(-35%)+opacity 0 → settle at 240ms ease-out (enter)
/// - Exit at 160ms ease-out (exit faster than enter — Emil's asymmetric rule)
class SonnerToast extends StatefulWidget {
  final String title;
  final String? description;
  final SonnerType type;
  final VoidCallback onDismiss;

  const SonnerToast({
    super.key,
    required this.title,
    this.description,
    this.type = SonnerType.info,
    required this.onDismiss,
  });

  @override
  State<SonnerToast> createState() => _SonnerToastState();
}

class _SonnerToastState extends State<SonnerToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: AppTheme.durationNormal,      // 240ms enter
      reverseDuration: AppTheme.durationFast, // 160ms exit (faster)
    );
    _ctrl.forward();
    _timer = Timer(const Duration(milliseconds: 3400), _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    _ctrl.reverse().then((_) => widget.onDismiss());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    IconData icon;
    Color tint;
    switch (widget.type) {
      case SonnerType.success:
        icon = Icons.check_circle;
        tint = AppTheme.success;
        break;
      case SonnerType.warning:
        icon = Icons.warning_amber_rounded;
        tint = AppTheme.warning;
        break;
      case SonnerType.error:
        icon = Icons.cancel;
        tint = AppTheme.danger;
        break;
      case SonnerType.info:
        icon = Icons.info;
        tint = isDark ? AppTheme.primaryDark : AppTheme.primary;
        break;
    }

    final curvedAnim = CurvedAnimation(parent: _ctrl, curve: AppTheme.emilEaseOut);
    final scale = Tween<double>(begin: 0.95, end: 1.0).animate(curvedAnim);
    final opacity = Tween<double>(begin: 0.0, end: 1.0).animate(curvedAnim);
    final slide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(curvedAnim);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(top: 10, left: 12, right: 12),
        child: Align(
          alignment: Alignment.topCenter,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (ctx, child) => FadeTransition(
              opacity: opacity,
              child: SlideTransition(
                position: slide,
                child: ScaleTransition(scale: scale, child: child),
              ),
            ),
            child: GestureDetector(
              onTap: _dismiss,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 460),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  // Frosted glass material (Apple §12)
                  color: isDark
                      ? const Color(0xFF1C1C1E).withValues(alpha: 0.92)
                      : Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 0.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: isDark ? 0.45 : 0.14),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: tint, size: 22),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: AppTheme.headline(isDark)
                                .copyWith(fontSize: 15),
                          ),
                          if (widget.description?.isNotEmpty == true) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.description!,
                              style: AppTheme.footnote(isDark),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      Icons.close,
                      size: 14,
                      color: isDark
                          ? AppTheme.darkTextMuted
                          : AppTheme.lightTextMuted,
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

class Sonner {
  static OverlayEntry? _current;

  static void show(
    BuildContext context, {
    required String title,
    String? description,
    SonnerType type = SonnerType.info,
  }) {
    _current?.remove();
    _current = null;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => SonnerToast(
        title: title,
        description: description,
        type: type,
        onDismiss: () {
          if (_current == entry) {
            entry.remove();
            _current = null;
          }
        },
      ),
    );

    _current = entry;
    overlay.insert(entry);
  }
}
