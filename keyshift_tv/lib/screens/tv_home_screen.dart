import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tv_action_catalog.dart';
import '../models/tv_models.dart';
import '../services/tv_bridge.dart';
import '../theme/tv_theme.dart';
import '../widgets/tv_dialogs.dart';
import '../widgets/tv_focusable.dart';
import 'tv_editor_screen.dart';

class TvHomeScreen extends StatefulWidget {
  final TvController controller;

  const TvHomeScreen({super.key, required this.controller});

  @override
  State<TvHomeScreen> createState() => _TvHomeScreenState();
}

class _TvHomeScreenState extends State<TvHomeScreen>
    with WidgetsBindingObserver {
  Timer? _pollTimer;
  bool _togglingPause = false;

  TvController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.init();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _c.refreshStatus();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _c.refreshStatus();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _showNotice(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  Future<void> _openEditor([TvMapping? mapping, int? keyCode]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TvEditorScreen(
          controller: _c,
          mapping: mapping,
          keyCode: keyCode,
        ),
      ),
    );
    if (mounted) _c.refreshStatus();
  }

  Future<void> _openAccessibility() async {
    try {
      await _c.openAccessibilitySettings();
    } catch (_) {
      _showNotice('Could not open Accessibility settings.');
    }
  }

  Future<void> _togglePause() async {
    if (_togglingPause) return;
    setState(() => _togglingPause = true);
    try {
      await _c.togglePaused();
    } catch (_) {
      _showNotice('Could not update the listening state.');
    }
    if (mounted) setState(() => _togglingPause = false);
  }

  Future<void> _setEnabled(_ButtonGroup group, bool enabled) async {
    try {
      await _c.setButtonEnabled(group.keyCode, enabled);
    } catch (_) {
      _showNotice('Could not save that change.');
    }
  }

  Future<void> _retryLoad() async {
    await _c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TvColors.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) {
            final status = _c.status;
            return LayoutBuilder(
              builder: (context, constraints) {
                final sidebarWidth = (constraints.maxWidth * 0.25).clamp(
                  216.0,
                  252.0,
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: sidebarWidth,
                      child: _buildSidebar(status),
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: TvColors.divider,
                    ),
                    Expanded(child: _buildMain(status)),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ── Sidebar ────────────────────────────────────────────────────────────────
  Widget _buildSidebar(TvStatus status) {
    final paused = status.paused;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _BrandHeader(),
          const SizedBox(height: 14),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStatusCard(status),
                  const SizedBox(height: 14),
                  TvButton(
                    key: const Key('new-mapping'),
                    label: 'New mapping',
                    icon: Icons.add_rounded,
                    variant: TvButtonVariant.primary,
                    dense: true,
                    expand: true,
                    onTap: () => _openEditor(),
                  ),
                  const SizedBox(height: 8),
                  TvButton(
                    key: const Key('pause-toggle'),
                    label: _togglingPause
                        ? 'Updating…'
                        : paused
                        ? 'Resume listening'
                        : 'Pause listening',
                    icon: paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    variant: TvButtonVariant.secondary,
                    dense: true,
                    expand: true,
                    onTap: _togglingPause ? null : _togglePause,
                  ),
                  const SizedBox(height: 8),
                  TvButton(
                    key: const Key('diagnostics-button'),
                    label: 'Diagnostics',
                    icon: Icons.troubleshoot_rounded,
                    variant: TvButtonVariant.secondary,
                    dense: true,
                    expand: true,
                    onTap: () =>
                        showTvDiagnosticsDialog(context, controller: _c),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 13,
                color: TvColors.mutedDark,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Unmapped buttons pass through',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: TvColors.mutedDark,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard(TvStatus status) {
    final bool enabled = status.accessibilityEnabled;
    final bool connected = status.serviceConnected;
    final bool paused = status.paused;

    late final Color dotColor;
    late final String label;
    late final String detail;
    if (!enabled) {
      dotColor = TvColors.orange;
      label = 'Setup needed';
      detail = 'Turn on the accessibility service to remap remote buttons.';
    } else if (!connected) {
      dotColor = TvColors.orange;
      label = 'Connecting…';
      detail = 'Service enabled, waiting for Android to connect.';
    } else if (paused) {
      dotColor = TvColors.lime;
      label = 'Paused';
      detail = 'Listening is paused — buttons work normally.';
    } else {
      dotColor = TvColors.lime;
      label = 'Active';
      detail = 'Mapped remote buttons run their actions.';
    }

    return TvPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: enabled && connected && !paused
                        ? TvColors.lime
                        : TvColors.offWhite,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: const TextStyle(
              color: TvColors.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              height: 1.3,
            ),
          ),
          if (!enabled) ...[
            const SizedBox(height: 9),
            TvButton(
              key: const Key('sidebar-enable-service'),
              label: 'Enable service',
              icon: Icons.accessibility_new_rounded,
              variant: TvButtonVariant.primary,
              dense: true,
              expand: true,
              autofocus: true,
              onTap: _openAccessibility,
            ),
          ],
        ],
      ),
    );
  }

  // ── Main pane ──────────────────────────────────────────────────────────────
  Widget _buildMain(TvStatus status) {
    final groups = _groupByButton(_c.mappings);
    final enabledCount = groups.where((g) => g.enabled).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 22, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Remote buttons',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: TvColors.white,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      groups.isEmpty
                          ? 'Remap a TV remote button to a TV action.'
                          : '${groups.length} button${groups.length == 1 ? '' : 's'} · $enabledCount active',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: TvColors.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              if (groups.isNotEmpty) ...[
                const SizedBox(width: 10),
                TvPill(
                  label: '$enabledCount ON',
                  icon: Icons.bolt_rounded,
                  color: TvColors.lime,
                  background: TvColors.olive,
                  border: TvColors.lime.withValues(alpha: 0.35),
                  dense: false,
                ),
              ],
            ],
          ),
          const SizedBox(height: 11),
          if (!status.accessibilityEnabled) ...[
            _buildEnableBanner(),
            const SizedBox(height: 9),
          ],
          if (status.accessibilityEnabled && status.paused) ...[
            _buildPausedBanner(),
            const SizedBox(height: 9),
          ],
          if (_c.error != null) ...[
            _buildErrorBanner(_c.error!),
            const SizedBox(height: 9),
          ],
          Expanded(child: _buildListArea(status, groups)),
          const SizedBox(height: 5),
          _buildFooterHints(),
        ],
      ),
    );
  }

  Widget _buildEnableBanner() {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 9, 10, 9),
      decoration: BoxDecoration(
        color: TvColors.recordingBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TvColors.orange.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: TvColors.orange,
            size: 20,
          ),
          const SizedBox(width: 9),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Remapping is off',
                  style: TextStyle(
                    color: TvColors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Enable KeyShift TV in Accessibility settings so mapped buttons work everywhere.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: TvColors.mutedLight,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TvButton(
            key: const Key('banner-enable-service'),
            label: 'Enable',
            icon: Icons.accessibility_new_rounded,
            variant: TvButtonVariant.primary,
            dense: true,
            ensureVisible: false,
            onTap: _openAccessibility,
          ),
        ],
      ),
    );
  }

  Widget _buildPausedBanner() {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 7, 9, 7),
      decoration: BoxDecoration(
        color: TvColors.olive,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TvColors.lime.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.pause_circle_outline_rounded,
            color: TvColors.lime,
            size: 18,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Listening paused — remote buttons keep their normal behaviour.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: TvColors.offWhite,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TvButton(
            key: const Key('banner-resume'),
            label: 'Resume',
            variant: TvButtonVariant.secondary,
            dense: true,
            ensureVisible: false,
            onTap: _togglingPause ? null : _togglePause,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 9, 9, 9),
      decoration: BoxDecoration(
        color: TvColors.recordingBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TvColors.orange.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: TvColors.orange,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: TvColors.offWhite,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TvButton(
            key: const Key('retry-load'),
            label: 'Retry',
            variant: TvButtonVariant.secondary,
            dense: true,
            ensureVisible: false,
            onTap: _retryLoad,
          ),
        ],
      ),
    );
  }

  Widget _buildListArea(TvStatus status, List<_ButtonGroup> groups) {
    if (_c.loading && groups.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.6,
            color: TvColors.lime,
          ),
        ),
      );
    }
    if (groups.isEmpty) {
      return _buildEmptyState(status);
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 1, bottom: 8),
      itemCount: groups.length,
      separatorBuilder: (context, index) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final group = groups[index];
        return _ButtonGroupCard(
          group: group,
          autofocus: index == 0,
          onEdit: () => _openEditor(group.primary, group.keyCode),
          onToggle: (value) => _setEnabled(group, value),
        );
      },
    );
  }

  Widget _buildEmptyState(TvStatus status) {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: TvPanel(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: TvColors.olive,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.settings_remote_rounded,
                    color: TvColors.lime,
                    size: 27,
                  ),
                ),
                const SizedBox(height: 11),
                const Text(
                  'No mappings yet',
                  style: TextStyle(
                    color: TvColors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Pick a remote button and choose a TV action. Buttons you don’t map keep working normally.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: TvColors.mutedLight,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 15),
                TvButton(
                  key: const Key('empty-new-mapping'),
                  label: 'New mapping',
                  icon: Icons.add_rounded,
                  variant: TvButtonVariant.primary,
                  autofocus: status.accessibilityEnabled,
                  onTap: () => _openEditor(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterHints() {
    return const Wrap(
      spacing: 14,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FooterHint(keys: ['OK'], label: 'Select'),
        _FooterHint(keys: ['D-pad'], label: 'Move'),
        _FooterHint(keys: ['Back'], label: 'Exit'),
      ],
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: TvColors.lime,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.bolt_rounded,
            color: TvColors.bg,
            size: 25,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                const TextSpan(
                  children: [
                    TextSpan(
                      text: 'KeyShift ',
                      style: TextStyle(color: TvColors.white),
                    ),
                    TextSpan(
                      text: 'TV',
                      style: TextStyle(color: TvColors.lime),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'REMOTE REMAPPER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: TvColors.muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.3,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One remote button and all its action slots (single, double, long press).
class _ButtonGroup {
  final int keyCode;
  final String keyLabel;
  final bool enabled;
  final Map<String, TvMapping> byTrigger;

  const _ButtonGroup({
    required this.keyCode,
    required this.keyLabel,
    required this.enabled,
    required this.byTrigger,
  });

  TvMapping? operator [](String trigger) => byTrigger[trigger];

  TvMapping get primary => byTrigger.values.first;
}

List<_ButtonGroup> _groupByButton(List<TvMapping> mappings) {
  final groups = <int, _ButtonGroup>{};
  for (final m in mappings) {
    final existing = groups[m.keyCode];
    if (existing == null) {
      groups[m.keyCode] = _ButtonGroup(
        keyCode: m.keyCode,
        keyLabel: m.keyLabel,
        enabled: m.enabled,
        byTrigger: {m.trigger: m},
      );
    } else {
      existing.byTrigger[m.trigger] = m;
      if (m.enabled) {
        groups[m.keyCode] = _ButtonGroup(
          keyCode: existing.keyCode,
          keyLabel: existing.keyLabel,
          enabled: true,
          byTrigger: existing.byTrigger,
        );
      }
    }
  }
  return groups.values.toList(growable: false);
}

class _ButtonGroupCard extends StatelessWidget {
  final _ButtonGroup group;
  final bool autofocus;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;

  const _ButtonGroupCard({
    required this.group,
    required this.autofocus,
    required this.onEdit,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final dim = !group.enabled;
    return Container(
      decoration: BoxDecoration(
        color: TvColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TvColors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: TvFocusable(
              key: ValueKey('mapping-card-${group.keyCode}'),
              autofocus: autofocus,
              onTap: onEdit,
              semanticLabel:
                  '${group.keyLabel} button, ${group.enabled ? 'enabled' : 'disabled'}. Edit actions.',
              builder: (context, focused) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 130),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: focused ? const Color(0xFF1E1E23) : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: focused ? TvColors.lime : Colors.transparent,
                      width: 2.2,
                    ),
                    boxShadow: focused
                        ? [
                            BoxShadow(
                              color: TvColors.lime.withValues(alpha: 0.16),
                              blurRadius: 18,
                            ),
                          ]
                        : const [],
                  ),
                  child: Opacity(
                    opacity: dim ? 0.46 : 1,
                    child: Row(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 176),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: TvColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: TvColors.chipBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      tvKeyIcon(group.keyCode),
                                      size: 16,
                                      color: TvColors.lime,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        group.keyLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: TvColors.white,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 5),
                              Padding(
                                padding: const EdgeInsets.only(left: 2),
                                child: Text(
                                  'Key code ${group.keyCode}',
                                  style: const TextStyle(
                                    color: TvColors.muted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: TvColors.mutedDark,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final trigger in kActionTriggers)
                                _ActionSlotRow(
                                  trigger: trigger,
                                  mapping: group[trigger],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TvToggle(
                  key: ValueKey('mapping-toggle-${group.primary.id}'),
                  value: group.enabled,
                  semanticLabel: '${group.keyLabel} mapping enabled',
                  onTap: () => onToggle(!group.enabled),
                ),
                const SizedBox(height: 2),
                Text(
                  group.enabled ? 'On' : 'Off',
                  style: TextStyle(
                    color: group.enabled ? TvColors.lime : TvColors.mutedDark,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionSlotRow extends StatelessWidget {
  final String trigger;
  final TvMapping? mapping;

  const _ActionSlotRow({required this.trigger, required this.mapping});

  @override
  Widget build(BuildContext context) {
    final def = tvActionById(mapping?.action);
    final assigned = mapping != null && def != null;
    final icon = switch (trigger) {
      kTriggerDoublePress => Icons.double_arrow_rounded,
      kTriggerLongPress => Icons.timer_outlined,
      _ => Icons.touch_app_outlined,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 13, color: assigned ? TvColors.lime : TvColors.muted),
          const SizedBox(width: 6),
          SizedBox(
            width: 90,
            child: Text(
              triggerActionTitle(trigger),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: TvColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
          const Icon(
            Icons.arrow_forward_rounded,
            size: 11,
            color: TvColors.mutedDark,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  assigned ? tvActionLabel(mapping!.action) : 'Normal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: assigned ? TvColors.offWhite : TvColors.mutedDark,
                    fontSize: 12,
                    fontWeight: assigned ? FontWeight.w700 : FontWeight.w500,
                    height: 1.15,
                  ),
                ),
                if (assigned) ...[
                  const SizedBox(height: 1),
                  Text(
                    tvActionSummary(mapping!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: TvColors.muted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterHint extends StatelessWidget {
  final List<String> keys;
  final String label;

  const _FooterHint({required this.keys, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final key in keys) ...[
          TvKeyCap(key),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: const TextStyle(
            color: TvColors.mutedDark,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
      ],
    );
  }
}
