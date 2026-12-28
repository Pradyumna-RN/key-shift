import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/tv_action_catalog.dart';
import '../models/tv_models.dart';
import '../services/tv_bridge.dart';
import '../theme/tv_theme.dart';
import 'tv_focusable.dart';

const Key kDialogCloseKey = Key('dialog-close');

BoxDecoration _dialogDecoration() => BoxDecoration(
  color: TvColors.surface,
  borderRadius: BorderRadius.circular(18),
  border: Border.all(color: TvColors.chipBorder),
  boxShadow: const [
    BoxShadow(color: Color(0x99000000), blurRadius: 32, offset: Offset(0, 12)),
  ],
);

class _DialogHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback onClose;
  final bool autofocusClose;

  const _DialogHeader({
    required this.title,
    required this.onClose,
    this.subtitle,
    this.autofocusClose = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: TvColors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.2,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: TvColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          TvButton(
            key: kDialogCloseKey,
            label: 'Close',
            variant: TvButtonVariant.quiet,
            dense: true,
            autofocus: autofocusClose,
            ensureVisible: false,
            onTap: onClose,
          ),
        ],
      ),
    );
  }
}

// ── Action picker ────────────────────────────────────────────────────────────
Future<TvActionDef?> showTvActionPicker(
  BuildContext context, {
  String? selectedId,
}) {
  return showDialog<TvActionDef>(
    context: context,
    builder: (context) => _ActionPickerDialog(selectedId: selectedId),
  );
}

class _ActionPickerDialog extends StatelessWidget {
  final String? selectedId;

  const _ActionPickerDialog({this.selectedId});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(580.0, size.width - 40);
    final height = math.min(446.0, size.height - 40);
    final hasSelection = tvActionById(selectedId) != null;
    final autofocusId = hasSelection ? selectedId : kActionNormal;

    final children = <Widget>[];
    // Normal (default) is always available at the top of the list so any
    // assigned action can be reverted to the button's original behaviour.
    children.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
        child: Text(
          'DEFAULT',
          style: const TextStyle(
            color: TvColors.muted,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            height: 1.2,
          ),
        ),
      ),
    );
    children.add(
      _ActionOption(
        action: kTvActionNormal,
        selected: selectedId == null || selectedId == kActionNormal,
        autofocus: autofocusId == kActionNormal,
        onTap: () => Navigator.of(context).pop(kTvActionNormal),
      ),
    );
    for (final group in kTvActionGroups) {
      final actions = kTvActions.where((a) => a.group == group).toList();
      if (actions.isEmpty) continue;
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
          child: Text(
            group.toUpperCase(),
            style: const TextStyle(
              color: TvColors.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              height: 1.2,
            ),
          ),
        ),
      );
      for (final action in actions) {
        children.add(
          _ActionOption(
            action: action,
            selected: action.id == selectedId,
            autofocus: action.id == autofocusId,
            onTap: () => Navigator.of(context).pop(action),
          ),
        );
      }
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: _dialogDecoration(),
          child: Column(
            children: [
              _DialogHeader(
                title: 'Choose an action',
                subtitle: 'TV-compatible actions only',
                onClose: () => Navigator.of(context).pop(),
              ),
              const Divider(height: 1),
              // Build every row (20 actions) so autofocus can scroll the
              // currently selected action into view on TV.
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionOption extends StatelessWidget {
  final TvActionDef action;
  final bool selected;
  final bool autofocus;
  final VoidCallback onTap;

  const _ActionOption({
    required this.action,
    required this.selected,
    required this.autofocus,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: TvFocusable(
        key: ValueKey('action-option-${action.id}'),
        autofocus: autofocus,
        onTap: onTap,
        semanticLabel: '${action.label}. ${action.description}',
        builder: (context, focused) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: focused
                  ? TvColors.segmentSelected
                  : selected
                  ? TvColors.olive
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: focused
                    ? TvColors.lime
                    : selected
                    ? TvColors.lime.withValues(alpha: 0.45)
                    : Colors.transparent,
                width: focused ? 2.2 : 1,
              ),
              boxShadow: focused
                  ? [
                      BoxShadow(
                        color: TvColors.lime.withValues(alpha: 0.18),
                        blurRadius: 14,
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: TvColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: TvColors.chipBorder),
                  ),
                  child: Icon(
                    action.icon,
                    size: 18,
                    color: focused ? TvColors.lime : TvColors.mutedLight,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        action.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: focused ? TvColors.white : TvColors.offWhite,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        action.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: TvColors.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: TvColors.lime,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ── Remote key picker (manual fallback) ─────────────────────────────────────
Future<TvRemoteKey?> showTvKeyPicker(
  BuildContext context, {
  int? selectedKeyCode,
}) {
  return showDialog<TvRemoteKey>(
    context: context,
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final width = math.min(470.0, size.width - 40);
      final height = math.min(446.0, size.height - 40);
      final hasSelection = kTvRemoteKeys.any(
        (k) => k.keyCode == selectedKeyCode,
      );
      final autofocusCode = hasSelection
          ? selectedKeyCode
          : kTvRemoteKeys.first.keyCode;

      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: SizedBox(
          width: width,
          height: height,
          child: DecoratedBox(
            decoration: _dialogDecoration(),
            child: Column(
              children: [
                _DialogHeader(
                  title: 'Choose a button',
                  subtitle: 'Pick the remote button to remap',
                  onClose: () => Navigator.of(context).pop(),
                ),
                const Divider(height: 1),
                Expanded(
                  // All keys are built up front so the autofocus on the
                  // current key scrolls it into view.
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      for (final key in kTvRemoteKeys)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          child: Builder(
                            builder: (context) {
                              final selected = key.keyCode == selectedKeyCode;
                              return TvFocusable(
                                key: ValueKey('key-option-${key.keyCode}'),
                                autofocus: key.keyCode == autofocusCode,
                                onTap: () => Navigator.of(context).pop(key),
                                semanticLabel: key.label,
                                builder: (context, focused) {
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 120),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: focused
                                          ? TvColors.segmentSelected
                                          : selected
                                          ? TvColors.olive
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: focused
                                            ? TvColors.lime
                                            : selected
                                            ? TvColors.lime.withValues(
                                                alpha: 0.45,
                                              )
                                            : Colors.transparent,
                                        width: focused ? 2.2 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          tvKeyIcon(key.keyCode),
                                          size: 18,
                                          color: focused
                                              ? TvColors.lime
                                              : TvColors.mutedLight,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            key.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: focused
                                                  ? TvColors.white
                                                  : TvColors.offWhite,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              height: 1.2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'code ${key.keyCode}',
                                          style: const TextStyle(
                                            color: TvColors.mutedDark,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (selected) ...[
                                          const SizedBox(width: 8),
                                          const Icon(
                                            Icons.check_circle_rounded,
                                            size: 17,
                                            color: TvColors.lime,
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// ── App picker ───────────────────────────────────────────────────────────────
Future<TvAppInfo?> showTvAppPicker(
  BuildContext context, {
  required TvController controller,
  String? selectedPackage,
}) {
  return showDialog<TvAppInfo>(
    context: context,
    builder: (context) => _AppPickerDialog(
      controller: controller,
      selectedPackage: selectedPackage,
    ),
  );
}

class _AppPickerDialog extends StatefulWidget {
  final TvController controller;
  final String? selectedPackage;

  const _AppPickerDialog({required this.controller, this.selectedPackage});

  @override
  State<_AppPickerDialog> createState() => _AppPickerDialogState();
}

class _AppPickerDialogState extends State<_AppPickerDialog> {
  late Future<List<TvAppInfo>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.controller.loadApps();
  }

  void _reload() {
    setState(() {
      _future = widget.controller.loadApps(force: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(480.0, size.width - 40);
    final height = math.min(446.0, size.height - 40);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: _dialogDecoration(),
          child: Column(
            children: [
              _DialogHeader(
                title: 'Open an app',
                subtitle: 'TV and launcher apps on this device',
                onClose: () => Navigator.of(context).pop(),
              ),
              const Divider(height: 1),
              Expanded(
                child: FutureBuilder<List<TvAppInfo>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: TvColors.lime,
                              ),
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Loading apps…',
                              style: TextStyle(
                                color: TvColors.muted,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: TvColors.orange,
                                size: 30,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Could not load installed apps.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: TvColors.offWhite,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TvButton(
                                label: 'Try again',
                                icon: Icons.refresh_rounded,
                                variant: TvButtonVariant.primary,
                                dense: true,
                                autofocus: true,
                                onTap: _reload,
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final apps = snapshot.data ?? const <TvAppInfo>[];
                    if (apps.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'No launchable apps were found on this device.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: TvColors.muted,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TvButton(
                                label: 'Close',
                                variant: TvButtonVariant.secondary,
                                dense: true,
                                autofocus: true,
                                onTap: () => Navigator.of(context).pop(),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final selectedIndex = apps.indexWhere(
                      (a) => a.packageName == widget.selectedPackage,
                    );
                    final autofocusIndex = selectedIndex >= 0
                        ? selectedIndex
                        : 0;
                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: apps.length,
                      itemBuilder: (context, index) {
                        final app = apps[index];
                        final selected = index == selectedIndex;
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          child: TvFocusable(
                            key: ValueKey('app-option-${app.packageName}'),
                            autofocus: index == autofocusIndex,
                            onTap: () => Navigator.of(context).pop(app),
                            semanticLabel: app.appName,
                            builder: (context, focused) {
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: focused
                                      ? TvColors.segmentSelected
                                      : selected
                                      ? TvColors.olive
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: focused
                                        ? TvColors.lime
                                        : selected
                                        ? TvColors.lime.withValues(alpha: 0.45)
                                        : Colors.transparent,
                                    width: focused ? 2.2 : 1,
                                  ),
                                  boxShadow: focused
                                      ? [
                                          BoxShadow(
                                            color: TvColors.lime.withValues(
                                              alpha: 0.16,
                                            ),
                                            blurRadius: 12,
                                          ),
                                        ]
                                      : const [],
                                ),
                                child: Row(
                                  children: [
                                    _AppIcon(app: app, size: 30),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            app.appName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: focused
                                                  ? TvColors.white
                                                  : TvColors.offWhite,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              height: 1.2,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            app.packageName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: TvColors.mutedDark,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                              height: 1.2,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (selected) ...[
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                        color: TvColors.lime,
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  final TvAppInfo app;
  final double size;

  const _AppIcon({required this.app, required this.size});

  @override
  Widget build(BuildContext context) {
    final bytes = app.iconBytes;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: TvColors.surfaceElevated,
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(color: TvColors.chipBorder),
      ),
      child: Icon(
        Icons.tv_rounded,
        size: size * 0.58,
        color: TvColors.mutedLight,
      ),
    );
    if (bytes == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    );
  }
}

// ── Diagnostics ──────────────────────────────────────────────────────────────
Future<void> showTvDiagnosticsDialog(
  BuildContext context, {
  required TvController controller,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _DiagnosticsDialog(controller: controller),
  );
}

class _DiagnosticsDialog extends StatefulWidget {
  final TvController controller;

  const _DiagnosticsDialog({required this.controller});

  @override
  State<_DiagnosticsDialog> createState() => _DiagnosticsDialogState();
}

class _DiagnosticsDialogState extends State<_DiagnosticsDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.controller.refreshStatus();
    _timer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      widget.controller.refreshStatus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  ({String label, Color color, String detail}) _statusInfo(TvStatus s) {
    if (!s.accessibilityEnabled) {
      return (
        label: 'Service off',
        color: TvColors.orange,
        detail: 'Enable KeyShift TV in Accessibility settings.',
      );
    }
    if (s.paused) {
      return (
        label: 'Paused',
        color: TvColors.orange,
        detail: 'Remote buttons are not being remapped.',
      );
    }
    if (!s.serviceConnected) {
      return (
        label: 'Connecting…',
        color: TvColors.orange,
        detail: 'Enabled, waiting for Android to start the service.',
      );
    }
    return (
      label: 'Active',
      color: TvColors.lime,
      detail: 'Mapped remote buttons run their actions.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(540.0, size.width - 40);
    final height = math.min(452.0, size.height - 40);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: _dialogDecoration(),
          child: Column(
            children: [
              _DialogHeader(
                title: 'Diagnostics',
                subtitle: 'Live status while this screen is open',
                autofocusClose: true,
                onClose: () => Navigator.of(context).pop(),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) {
                    final s = widget.controller.status;
                    final info = _statusInfo(s);
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: TvColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: TvColors.chipBorder),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: info.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Text(
                                  info.label,
                                  style: TextStyle(
                                    color: info.color,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    info.detail,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: const TextStyle(
                                      color: TvColors.muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _DiagRow(
                            label: 'Accessibility service',
                            value: s.accessibilityEnabled
                                ? 'Enabled'
                                : 'Disabled',
                            valueColor: s.accessibilityEnabled
                                ? TvColors.lime
                                : TvColors.orange,
                          ),
                          _DiagRow(
                            label: 'Service bound',
                            value: s.serviceConnected ? 'Yes' : 'No',
                            valueColor: s.serviceConnected
                                ? TvColors.lime
                                : TvColors.muted,
                          ),
                          _DiagRow(
                            label: 'Listening',
                            value: s.paused ? 'Paused' : 'On',
                            valueColor: s.paused
                                ? TvColors.orange
                                : TvColors.lime,
                          ),
                          _DiagRow(
                            label: 'Last remote button',
                            value: s.lastKeyName.isEmpty
                                ? 'None yet'
                                : '${s.lastKeyName} (${s.lastKeyCode})'
                                      '${s.lastKeyTime.isEmpty ? '' : ' · ${s.lastKeyTime}'}',
                          ),
                          _DiagRow(
                            label: 'Last action',
                            value: s.lastActionStatus.isEmpty
                                ? 'None yet'
                                : '${s.lastActionStatus}'
                                      '${s.lastActionTime.isEmpty ? '' : ' · ${s.lastActionTime}'}',
                          ),
                          _DiagRow(
                            label: 'Actions triggered',
                            value: '${s.triggerCount}',
                          ),
                          _DiagRow(
                            label: 'Battery optimization',
                            value: s.batteryIgnored ? 'Ignored (good)' : 'Active (may kill service)',
                            valueColor: s.batteryIgnored
                                ? TvColors.lime
                                : TvColors.orange,
                          ),
                          if (!s.batteryIgnored) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TvButton(
                                key: const Key('diag-battery-button'),
                                label: 'Disable battery optimization',
                                variant: TvButtonVariant.secondary,
                                dense: true,
                                ensureVisible: false,
                                onTap: () =>
                                    widget.controller
                                        .openBatteryOptimizationSettings(),
                              ),
                            ),
                          ],
                          if (s.recentKeys.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'RECENT REMOTE BUTTONS',
                              style: TextStyle(
                                color: TvColors.muted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.recentKeys,
                              style: const TextStyle(
                                color: TvColors.mutedLight,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ],
                          if (s.sdkInt > 0)
                            _DiagRow(label: 'Android SDK', value: '${s.sdkInt}'),
                          const SizedBox(height: 10),
                          const Text(
                            'While the KeyShift TV screen is open, or listening '
                            'is paused, every remote button keeps its normal '
                            'behaviour. Unmapped buttons always pass through.',
                            style: TextStyle(
                              color: TvColors.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiagRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _DiagRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 152,
            child: Text(
              label,
              style: const TextStyle(
                color: TvColors.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? TvColors.offWhite,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Confirm dialog ───────────────────────────────────────────────────────────
Future<bool?> showTvConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final width = math.min(430.0, size.width - 40);
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: SizedBox(
          width: width,
          child: DecoratedBox(
            decoration: _dialogDecoration(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: TvColors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: const TextStyle(
                      color: TvColors.mutedLight,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TvButton(
                        label: 'Cancel',
                        variant: TvButtonVariant.secondary,
                        dense: true,
                        autofocus: true,
                        onTap: () => Navigator.of(context).pop(false),
                      ),
                      const SizedBox(width: 10),
                      TvButton(
                        key: const Key('confirm-dialog-action'),
                        label: confirmLabel,
                        icon: Icons.delete_outline_rounded,
                        variant: TvButtonVariant.danger,
                        dense: true,
                        onTap: () => Navigator.of(context).pop(true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
