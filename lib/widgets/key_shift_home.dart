import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/shortcut.dart';
import 'bouncing_pressable.dart';

IconData shortcutIcon(String action) => switch (action) {
      kActionOpenApp || kActionLaunchApp => Icons.north_east_rounded,
      kActionScreenshot => Icons.crop_square_rounded,
      kActionVibrate || kActionSilent || kActionRing || kActionCycleRinger =>
        Icons.music_note_rounded,
      kActionCircleToSearch => Icons.search_rounded,
      _ => Icons.bolt_rounded,
    };

class KeyShiftColors {
  static const bg = Color(0xFF0B0B0B);
  static const surface = Color(0xFF1A1A1C);
  static const surfaceElevated = Color(0xFF252528);
  static const divider = Color(0xFF2C2C2E);
  static const lime = Color(0xFFC8FF3E);
  static const orange = Color(0xFFFF5A1F);
  static const white = Colors.white;
  static const muted = Color(0xFF9E9EA3);
}

class KeyShiftHome extends StatefulWidget {
  final List<Shortcut> shortcuts;
  final bool paused;
  final bool accessibilityEnabled;
  final VoidCallback onTogglePaused;
  final VoidCallback onRecord;
  final ValueChanged<Shortcut> onEditShortcut;
  final ValueChanged<Shortcut> onToggleShortcut;
  final VoidCallback onOpenAccessibility;
  final VoidCallback onOpenAssistant;
  final VoidCallback onShowDiagnostics;
  final VoidCallback onOpenSettings;

  const KeyShiftHome({
    super.key,
    required this.shortcuts,
    required this.paused,
    required this.accessibilityEnabled,
    required this.onTogglePaused,
    required this.onRecord,
    required this.onEditShortcut,
    required this.onToggleShortcut,
    required this.onOpenAccessibility,
    required this.onOpenAssistant,
    required this.onShowDiagnostics,
    required this.onOpenSettings,
  });

  @override
  State<KeyShiftHome> createState() => _KeyShiftHomeState();
}

class _KeyShiftHomeState extends State<KeyShiftHome> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.shortcuts.where((s) {
      return switch (_filter) {
        'power' => s.usesPower,
        'volume' => s.usesVolume,
        _ => true,
      };
    }).toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: KeyShiftColors.bg,
      ),
      child: Scaffold(
        backgroundColor: KeyShiftColors.bg,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Header ─────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 10, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text(
                      'KeyShift',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.0,
                        color: KeyShiftColors.white,
                      ),
                    ),
                    const Spacer(),
                    PopupMenuButton<String>(
                      color: KeyShiftColors.surfaceElevated,
                      surfaceTintColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.more_vert_rounded,
                          color: KeyShiftColors.white, size: 22),
                      onSelected: (value) {
                        if (value == 'accessibility') {
                          widget.onOpenAccessibility();
                        } else if (value == 'assistant') {
                          widget.onOpenAssistant();
                        } else if (value == 'diagnostics') {
                          widget.onShowDiagnostics();
                        } else if (value == 'settings') {
                          widget.onOpenSettings();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'settings',
                            child: Text('Settings')),
                        PopupMenuItem(
                            value: 'accessibility',
                            child: Text('Accessibility settings')),
                        PopupMenuItem(
                            value: 'assistant',
                            child: Text('Assistant settings')),
                        PopupMenuItem(
                            value: 'diagnostics',
                            child: Text('Diagnostics')),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Status bar ─────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Container(
                  height: 62,
                  padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
                  decoration: BoxDecoration(
                    color: KeyShiftColors.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: KeyShiftColors.lime,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                widget.paused
                                    ? 'Paused — tap Resume'
                                    : 'Listening for your sequences',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: KeyShiftColors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      BouncingPressable(
                        scaleTarget: 0.95,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          widget.onTogglePaused();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: KeyShiftColors.lime,
                            borderRadius: BorderRadius.circular(21),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.paused
                                    ? Icons.play_arrow_rounded
                                    : Icons.pause_rounded,
                                size: 15,
                                color: Colors.black,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                widget.paused ? 'Resume' : 'Pause',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Filter chips ───────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FilterChip(
                      label: 'All',
                      selected: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                    _FilterChip(
                      label: 'Power',
                      selected: _filter == 'power',
                      onTap: () => setState(() => _filter = 'power'),
                    ),
                    _FilterChip(
                      label: 'Volume',
                      selected: _filter == 'volume',
                      onTap: () => setState(() => _filter = 'volume'),
                    ),
                  ],
                ),
              ),

              // ── Grouped shortcut card ──────────────────────────────────
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: KeyShiftColors.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          if (filtered.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: Text(
                                  'No shortcuts here yet.\nTap "+ Add" to record one.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 16,
                                      height: 1.5,
                                      color: KeyShiftColors.muted),
                                ),
                              ),
                            )
                          else
                            ...filtered.asMap().entries.map((entry) {
                              final i = entry.key;
                              final s = entry.value;
                              return Column(
                                children: [
                                  _ShortcutRow(
                                    shortcut: s,
                                    onTap: () => widget.onEditShortcut(s),
                                    onToggle: () => widget.onToggleShortcut(s),
                                  ),
                                  if (i < filtered.length - 1)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 54),
                                      child: Divider(
                                        color: KeyShiftColors.divider,
                                        height: 1,
                                        thickness: 1,
                                      ),
                                    ),
                                ],
                              );
                            }),
                        ],
                      ),
                    ),
                    if (!widget.accessibilityEnabled)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                color: KeyShiftColors.orange, size: 18),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Enable Accessibility to detect button sequences',
                                style: TextStyle(
                                    fontSize: 14, color: KeyShiftColors.white),
                              ),
                            ),
                            TextButton(
                              onPressed: widget.onOpenAccessibility,
                              child: const Text('Enable',
                                  style: TextStyle(
                                      color: KeyShiftColors.lime,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // ── Add button ─────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    BouncingPressable(
                      scaleTarget: 0.95,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        widget.onRecord();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 14),
                        decoration: BoxDecoration(
                          color: KeyShiftColors.orange,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_rounded,
                                color: KeyShiftColors.white, size: 20),
                            SizedBox(width: 4),
                            Text(
                              'Add',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: KeyShiftColors.white,
                              ),
                            ),
                          ],
                        ),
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
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return BouncingPressable(
      scaleTarget: 0.96,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? KeyShiftColors.lime : KeyShiftColors.surface,
          borderRadius: BorderRadius.circular(21),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.black : KeyShiftColors.white,
          ),
        ),
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  final Shortcut shortcut;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  const _ShortcutRow({
    required this.shortcut,
    required this.onTap,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return BouncingPressable(
      scaleTarget: 0.99,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: KeyShiftColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                shortcutIcon(shortcut.action),
                color: KeyShiftColors.lime,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortcut.actionSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: KeyShiftColors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    shortcut.sequenceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: KeyShiftColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            BouncingPressable(
              scaleTarget: 0.9,
              onTap: () {
                HapticFeedback.mediumImpact();
                onToggle();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 54,
                height: 32,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: shortcut.enabled
                      ? KeyShiftColors.lime
                      : KeyShiftColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 180),
                  alignment: shortcut.enabled
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
