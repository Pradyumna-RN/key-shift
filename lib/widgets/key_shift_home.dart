import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/action_catalog.dart';
import '../models/shortcut.dart';
import 'bouncing_pressable.dart';

IconData shortcutIcon(String action) => actionIconFor(action);

/// Palette sampled from the v2 mockups.
class KeyShiftColors {
  static const bg = Color(0xFF0B0B0C);
  static const surface = Color(0xFF17171A);
  static const surfaceElevated = Color(0xFF24242A);
  static const segmentSelected = Color(0xFF2C2C32);
  static const olive = Color(0xFF26301A);
  static const border = Color(0xFF2B2B30);
  static const chipBorder = Color(0xFF34343A);
  static const divider = Color(0xFF26262B);
  static const lime = Color(0xFFC6F94A);
  static const orange = Color(0xFFFF5B22);
  static const recordingBg = Color(0xFF2B160E);
  static const white = Colors.white;
  static const offWhite = Color(0xFFE7E7EC);
  static const muted = Color(0xFF8E8E93);
  static const mutedLight = Color(0xFFB7B7BE);
  static const switchOffThumb = Color(0xFF7C7C84);
  static const switchOffBorder = Color(0xFF55555C);
  static const handle = Color(0xFF55545C);
}

/// Compact lime switch used on the home cards and in Settings.
class KeyShiftToggle extends StatelessWidget {
  final bool value;
  final VoidCallback? onTap;
  final double width;
  final double height;

  const KeyShiftToggle({
    super.key,
    required this.value,
    this.onTap,
    this.width = 56,
    this.height = 32,
  });

  @override
  Widget build(BuildContext context) {
    final thumb = height - 10;
    return Semantics(
      button: true,
      toggled: value,
      child: BouncingPressable(
        scaleTarget: 0.92,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: width,
          height: height,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value ? KeyShiftColors.lime : Colors.transparent,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(
              color: value ? KeyShiftColors.lime : KeyShiftColors.switchOffBorder,
              width: 1.5,
            ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: thumb,
              height: thumb,
              decoration: BoxDecoration(
                color: value ? KeyShiftColors.bg : KeyShiftColors.switchOffThumb,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small outlined key pill, e.g. [Vol +] [Vol −] [Power].
class KeyChip extends StatelessWidget {
  final String label;

  const KeyChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: KeyShiftColors.chipBorder),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.1,
          color: KeyShiftColors.offWhite,
        ),
      ),
    );
  }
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
    final enabledCount = widget.shortcuts.where((s) => s.enabled).length;
    final totalCount = widget.shortcuts.length;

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
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                child: Row(
                  children: [
                    const Text(
                      'KeyShift',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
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
                          color: KeyShiftColors.white, size: 26),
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

              // ── Status card ────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Container(
                  height: 68,
                  padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
                  decoration: BoxDecoration(
                    color: KeyShiftColors.surface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: widget.paused
                              ? KeyShiftColors.muted
                              : KeyShiftColors.lime,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.paused ? 'Paused' : 'Listening',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: KeyShiftColors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$enabledCount of $totalCount shortcuts on',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: KeyShiftColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      KeyShiftToggle(
                        value: !widget.paused,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          widget.onTogglePaused();
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // ── Filter chips ───────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'All',
                      selected: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                    const SizedBox(width: 10),
                    _FilterChip(
                      label: 'Power',
                      selected: _filter == 'power',
                      onTap: () => setState(() => _filter = 'power'),
                    ),
                    const SizedBox(width: 10),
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
                      decoration: BoxDecoration(
                        color: KeyShiftColors.surface,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          if (filtered.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                  vertical: 40, horizontal: 24),
                              child: Center(
                                child: Text(
                                  'No shortcuts here yet.\nTap "+ New shortcut" to add one.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 15,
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
                                    Container(
                                      height: 1,
                                      color: KeyShiftColors.divider,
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

              // ── New shortcut button ────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Semantics(
                      button: true,
                      label: '+ New shortcut',
                      child: BouncingPressable(
                        scaleTarget: 0.95,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          widget.onRecord();
                        },
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          decoration: BoxDecoration(
                            color: KeyShiftColors.lime,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add_rounded,
                                  color: KeyShiftColors.bg, size: 22),
                              SizedBox(width: 4),
                              Text(
                                'New shortcut',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: KeyShiftColors.bg,
                                ),
                              ),
                            ],
                          ),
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
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? KeyShiftColors.olive : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: selected
              ? null
              : Border.all(color: KeyShiftColors.border),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: selected ? KeyShiftColors.lime : KeyShiftColors.mutedLight,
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
    final iconColor =
        shortcut.enabled ? KeyShiftColors.lime : KeyShiftColors.muted;
    return BouncingPressable(
      scaleTarget: 0.99,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              shortcutIcon(shortcut.action),
              color: iconColor,
              size: 27,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortcut.name.isNotEmpty
                        ? shortcut.name
                        : shortcut.actionSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: KeyShiftColors.white,
                    ),
                  ),
                  const SizedBox(height: 7),
                  _SequenceLine(shortcut: shortcut),
                ],
              ),
            ),
            const SizedBox(width: 10),
            KeyShiftToggle(
              value: shortcut.enabled,
              onTap: () {
                HapticFeedback.mediumImpact();
                onToggle();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// "Short [Vol +] + [Vol −]" style gesture line for a home row.
class _SequenceLine extends StatelessWidget {
  final Shortcut shortcut;

  const _SequenceLine({required this.shortcut});

  @override
  Widget build(BuildContext context) {
    final isSequence = shortcut.mode == kModeInSequence;
    final isLong = shortcut.mode == kModeSingleLong ||
        shortcut.mode == kModeLongTogether;
    final prefix = isLong ? 'Long' : 'Short';
    final sepLabel = isSequence ? 'then' : '+';

    final children = <Widget>[
      Text(
        prefix,
        style: const TextStyle(fontSize: 14, color: KeyShiftColors.muted),
      ),
    ];
    if (shortcut.keys.isEmpty) {
      children.add(const Text(
        'No buttons',
        style: TextStyle(fontSize: 14, color: KeyShiftColors.muted),
      ));
    } else {
      for (var i = 0; i < shortcut.keys.length; i++) {
        if (i > 0) {
          children.add(Text(
            sepLabel,
            style: const TextStyle(fontSize: 13.5, color: KeyShiftColors.muted),
          ));
        }
        children.add(KeyChip(label: keyChipLabel(shortcut.keys[i])));
      }
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 7,
      runSpacing: 5,
      children: children,
    );
  }
}
