import 'package:flutter/material.dart';

import '../theme/tv_theme.dart';

/// D-pad focusable wrapper with a visible focus ring.
///
/// Flutter's default TV shortcuts turn OK / Enter / Select into
/// [ActivateIntent]; this widget maps that intent (and a tap) to [onTap].
class TvFocusable extends StatefulWidget {
  final Widget Function(BuildContext context, bool focused) builder;
  final VoidCallback? onTap;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool enabled;
  final bool ensureVisible;
  final String? semanticLabel;
  final bool semanticButton;

  const TvFocusable({
    super.key,
    required this.builder,
    this.onTap,
    this.autofocus = false,
    this.focusNode,
    this.enabled = true,
    this.ensureVisible = true,
    this.semanticLabel,
    this.semanticButton = true,
  });

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  bool _focused = false;

  void _handleFocusChange(bool focused) {
    if (_focused != focused) {
      setState(() => _focused = focused);
    }
    if (focused && widget.ensureVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canTap = widget.enabled && widget.onTap != null;
    return Semantics(
      button: widget.semanticButton ? true : null,
      enabled: canTap,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: canTap,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus && canTap,
        mouseCursor: canTap ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onFocusChange: _handleFocusChange,
        actions: canTap
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onTap?.call();
                    return null;
                  },
                ),
                ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                  onInvoke: (_) {
                    widget.onTap?.call();
                    return null;
                  },
                ),
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canTap ? widget.onTap : null,
          child: widget.builder(context, _focused && canTap),
        ),
      ),
    );
  }
}

enum TvButtonVariant { primary, secondary, danger, quiet }

class TvButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final TvButtonVariant variant;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool expand;
  final bool dense;
  final bool enabled;
  final bool ensureVisible;

  const TvButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.variant = TvButtonVariant.secondary,
    this.autofocus = false,
    this.focusNode,
    this.expand = false,
    this.dense = false,
    this.enabled = true,
    this.ensureVisible = true,
  });

  @override
  Widget build(BuildContext context) {
    final canTap = enabled && onTap != null;
    final button = TvFocusable(
      onTap: canTap ? onTap : null,
      autofocus: autofocus,
      focusNode: focusNode,
      enabled: canTap,
      ensureVisible: ensureVisible,
      semanticLabel: label,
      builder: (context, focused) {
        late Color bg;
        late Color border;
        late Color fg;
        late Color shadow;
        switch (variant) {
          case TvButtonVariant.primary:
            bg = focused ? TvColors.limeBright : TvColors.lime;
            border = focused ? TvColors.white : TvColors.lime;
            fg = TvColors.bg;
            shadow = TvColors.lime.withValues(alpha: 0.34);
          case TvButtonVariant.secondary:
            bg = focused ? TvColors.segmentSelected : TvColors.surfaceElevated;
            border = focused ? TvColors.lime : TvColors.chipBorder;
            fg = focused ? TvColors.white : TvColors.offWhite;
            shadow = TvColors.lime.withValues(alpha: 0.22);
          case TvButtonVariant.danger:
            bg = focused ? const Color(0xFF3A1B10) : TvColors.recordingBg;
            border = focused ? TvColors.orange : const Color(0xFF5A2A18);
            fg = TvColors.orange;
            shadow = TvColors.orange.withValues(alpha: 0.28);
          case TvButtonVariant.quiet:
            bg = focused ? TvColors.surfaceElevated : Colors.transparent;
            border = focused ? TvColors.lime : Colors.transparent;
            fg = focused ? TvColors.white : TvColors.mutedLight;
            shadow = TvColors.lime.withValues(alpha: 0.2);
        }

        return AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 12 : 16,
            vertical: dense ? 9 : 11,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: focused ? 2.2 : 1.2),
            boxShadow: focused
                ? [BoxShadow(color: shadow, blurRadius: 16)]
                : const [],
          ),
          child: Opacity(
            opacity: canTap ? 1 : 0.45,
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: dense ? 18 : 20, color: fg),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: dense ? 13.5 : 14.5,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: -0.1,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Compact lime switch with its own D-pad focus ring.
class TvToggle extends StatelessWidget {
  final bool value;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool autofocus;

  const TvToggle({
    super.key,
    required this.value,
    this.onTap,
    this.semanticLabel,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: TvFocusable(
        onTap: onTap,
        autofocus: autofocus,
        semanticLabel: semanticLabel,
        builder: (context, focused) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: focused ? TvColors.lime : Colors.transparent,
                width: 2,
              ),
              boxShadow: focused
                  ? [
                      BoxShadow(
                        color: TvColors.lime.withValues(alpha: 0.28),
                        blurRadius: 12,
                      ),
                    ]
                  : const [],
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              width: 50,
              height: 28,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: value ? TvColors.lime : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: value ? TvColors.lime : TvColors.switchOffBorder,
                  width: 1.5,
                ),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOutCubic,
                alignment: value
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: value ? TvColors.bg : TvColors.switchOffThumb,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Rounded dark surface used by panels and banners.
class TvPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;

  const TvPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? TvColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? TvColors.divider),
      ),
      child: child,
    );
  }
}

/// Small rounded label (trigger badge, group tag, count, status).
class TvPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final Color? background;
  final Color? border;
  final bool dense;

  const TvPill({
    super.key,
    required this.label,
    this.icon,
    this.color = TvColors.offWhite,
    this.background,
    this.border,
    this.dense = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: background ?? Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: border ?? TvColors.chipBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: dense ? 11 : 12,
              fontWeight: FontWeight.w700,
              height: 1.15,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tiny outlined key cap used for footer hints.
class TvKeyCap extends StatelessWidget {
  final String label;

  const TvKeyCap(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: TvColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: TvColors.chipBorder),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: TvColors.mutedLight,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          height: 1.15,
        ),
      ),
    );
  }
}
