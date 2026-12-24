import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/action_catalog.dart';
import '../models/shortcut.dart';
import 'app_picker_sheet.dart';
import 'bouncing_pressable.dart';
import 'key_shift_home.dart';

class ShortcutEditor extends StatefulWidget {
  final Shortcut? existing;
  final ValueChanged<Shortcut> onSave;
  final VoidCallback? onDelete;
  final ValueChanged<Shortcut>? onTest;
  final Future<List<InstalledAppItem>> Function() onLoadApps;

  const ShortcutEditor({
    super.key,
    this.existing,
    required this.onSave,
    this.onDelete,
    this.onTest,
    required this.onLoadApps,
  });

  @override
  State<ShortcutEditor> createState() => _ShortcutEditorState();
}

class _ShortcutEditorState extends State<ShortcutEditor> {
  static const MethodChannel _channel =
      MethodChannel('com.example.powerremapper/accessibility');

  late String _mode;
  late List<String> _keys;
  late String _action;
  late String? _packageName;
  late String? _appName;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _paramCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _mode = widget.existing?.mode ?? kModeSinglePress;
    _keys = List<String>.from(widget.existing?.keys ?? const []);
    _action = widget.existing?.action ?? kActionOpenApp;
    _packageName = widget.existing?.packageName;
    _nameCtrl.text = widget.existing?.name ?? '';
    _paramCtrl.text = widget.existing?.param ?? '';
    PlatformServiceBridge.onHardwareKeyEvent = _onHardwareKeyEvent;
    _channel.invokeMethod('setHardwareRecording', {'enabled': true});
  }

  @override
  void dispose() {
    PlatformServiceBridge.onHardwareKeyEvent = null;
    _channel.invokeMethod('setHardwareRecording', {'enabled': false});
    _nameCtrl.dispose();
    _paramCtrl.dispose();
    super.dispose();
  }

  void _onHardwareKeyEvent(String json) {
    try {
      final map = jsonDecode(json) as Map<String, dynamic>;
      if (map['action'] == 'down') {
        final key = map['key'] as String?;
        if (key != null && kAllKeys.contains(key) && mounted) _recordKey(key);
      }
    } catch (_) {
      // Ignore malformed events.
    }
  }

  void _recordKey(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      switch (_mode) {
        case kModeSinglePress:
        case kModeSingleLong:
          _keys = [key];
        case kModeShortTogether:
        case kModeLongTogether:
          if (!_keys.contains(key) && _keys.length < 3) _keys.add(key);
        case kModeInSequence:
          if (_keys.length < 6) _keys.add(key);
      }
    });
  }

  void _setMode(String mode) {
    HapticFeedback.selectionClick();
    setState(() {
      _mode = mode;
      if ((mode == kModeSinglePress || mode == kModeSingleLong) &&
          _keys.length > 1) {
        _keys = [_keys.first];
      } else if (mode == kModeShortTogether || mode == kModeLongTogether) {
        final distinct = <String>[];
        for (final k in _keys) {
          if (!distinct.contains(k)) distinct.add(k);
          if (distinct.length == 3) break;
        }
        _keys = distinct;
      }
    });
  }

  String get _preview {
    if (_keys.isEmpty) return 'Tap one button...';
    return switch (_mode) {
      kModeSingleLong => 'Long ${keyLabel(_keys.first)}',
      kModeShortTogether => 'Short ${_keys.map(keyLabel).join(' + ')}',
      kModeLongTogether => 'Long ${_keys.map(keyLabel).join(' + ')}',
      kModeInSequence => _keys.map(keyLabel).join(' → '),
      _ => keyLabel(_keys.first),
    };
  }

  String get _actionLabel => _action == kActionLaunchApp
      ? (_appName ?? _packageName ?? 'Launch app')
      : (findActionDef(_action)?.label ?? _action);

  String? get _paramHint => findActionDef(_action)?.paramHint;

  void _save() {
    if (_keys.isEmpty) return;
    HapticFeedback.mediumImpact();
    final name = _nameCtrl.text.trim().isEmpty ? _preview : _nameCtrl.text.trim();
    final shortcut = Shortcut(
      id: widget.existing?.id ?? 'sc_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      mode: _mode,
      keys: _keys,
      action: _action == kActionLaunchApp && (_packageName ?? '').isEmpty
          ? kActionOpenApp
          : _action,
      packageName: _action == kActionLaunchApp ? _packageName : null,
      enabled: widget.existing?.enabled ?? true,
      param: _paramHint == null ? null : _paramCtrl.text.trim(),
    );
    widget.onSave(shortcut);
    Navigator.pop(context);
  }

  Future<void> _pickAction() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: KeyShiftColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => const _ActionPickerSheet(),
    );
    if (chosen == null || !mounted) return;
    if (chosen == 'pick_app') {
      final apps = await widget.onLoadApps();
      if (!mounted || apps.isEmpty) return;
      final app = await AppPickerSheet.show(context, apps: apps);
      if (app != null && mounted) {
        setState(() {
          _action = kActionLaunchApp;
          _packageName = app.packageName;
          _appName = app.appName;
          _paramCtrl.clear();
        });
      }
      return;
    }
    setState(() {
      _action = chosen;
      _paramCtrl.clear();
      if (chosen != kActionLaunchApp) {
        _packageName = null;
        _appName = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const modes = <(String, String)>[
      (kModeSinglePress, 'Single press'),
      (kModeSingleLong, 'Single long press'),
      (kModeShortTogether, 'Short press together'),
      (kModeLongTogether, 'Long press together'),
      (kModeInSequence, 'Press in sequence'),
    ];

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
              // ── Top row ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Row(
                  children: [
                    BouncingPressable(
                      scaleTarget: 0.95,
                      onTap: () => Navigator.pop(context),
                      child: const Text(
                        '← Back',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: KeyShiftColors.lime,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle,
                            size: 7, color: KeyShiftColors.orange),
                        SizedBox(width: 6),
                        Text(
                          'Recording',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: KeyShiftColors.orange,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Title ──────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: Text(
                  widget.existing == null ? 'New shortcut' : 'Edit shortcut',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.9,
                    color: KeyShiftColors.white,
                  ),
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    // ── Press type ─────────────────────────────────────
                    const _SectionLabel('Press type'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: modes
                          .map((m) => _ModeChip(
                                label: m.$2,
                                selected: _mode == m.$1,
                                onTap: () => _setMode(m.$1),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 22),

                    // ── Buttons ────────────────────────────────────────
                    const _SectionLabel('Buttons'),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _KeyButton(
                            label: 'Vol Up',
                            keyName: kKeyVolUp,
                            selected: _keys.contains(kKeyVolUp),
                            onTap: () => _recordKey(kKeyVolUp),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _KeyButton(
                            label: 'Vol Down',
                            keyName: kKeyVolDown,
                            selected: _keys.contains(kKeyVolDown),
                            onTap: () => _recordKey(kKeyVolDown),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _KeyButton(
                            label: 'Power',
                            keyName: kKeyPower,
                            selected: _keys.contains(kKeyPower),
                            onTap: () => _recordKey(kKeyPower),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ── Recorded sequence + Undo/Clear panel ───────────
                    Container(
                      height: 150,
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                      decoration: BoxDecoration(
                        color: KeyShiftColors.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _preview,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: KeyShiftColors.lime,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              BouncingPressable(
                                scaleTarget: 0.95,
                                onTap: () => setState(() {
                                  if (_keys.isNotEmpty) _keys.removeLast();
                                }),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  child: Text('Undo',
                                      style: TextStyle(
                                          fontSize: 15,
                                          color: KeyShiftColors.muted)),
                                ),
                              ),
                              const SizedBox(width: 36),
                              BouncingPressable(
                                scaleTarget: 0.95,
                                onTap: () => setState(() => _keys.clear()),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  child: Text('Clear',
                                      style: TextStyle(
                                          fontSize: 15,
                                          color: KeyShiftColors.muted)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── Action ─────────────────────────────────────────
                    const _SectionLabel('Action'),
                    const SizedBox(height: 12),

                    // ── Name field ─────────────────────────────────────
                    Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: KeyShiftColors.surface,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Center(
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _nameCtrl,
                                style: const TextStyle(
                                    fontSize: 16, color: KeyShiftColors.white),
                                decoration: const InputDecoration(
                                  hintText: 'Name this action',
                                  hintStyle: TextStyle(
                                      fontSize: 16,
                                      color: KeyShiftColors.muted),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Action dropdown ────────────────────────────────
                    BouncingPressable(
                      scaleTarget: 0.985,
                      onTap: _pickAction,
                      child: Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: KeyShiftColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Center(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _actionLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      color: KeyShiftColors.white),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded,
                                  color: KeyShiftColors.white, size: 22),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_paramHint != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: KeyShiftColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: TextField(
                          controller: _paramCtrl,
                          style: const TextStyle(
                              fontSize: 16, color: KeyShiftColors.white),
                          decoration: InputDecoration(
                            hintText: _paramHint,
                            hintStyle: const TextStyle(
                                fontSize: 16, color: KeyShiftColors.muted),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                    if (_action == kActionLaunchApp) ...[
                      const SizedBox(height: 14),
                      BouncingPressable(
                        scaleTarget: 0.985,
                        onTap: () async {
                          final ctx = context;
                          final apps = await widget.onLoadApps();
                          if (!mounted || !ctx.mounted || apps.isEmpty) return;
                          final app = await AppPickerSheet.show(ctx, apps: apps);
                          if (app != null && mounted) {
                            setState(() {
                              _packageName = app.packageName;
                              _appName = app.appName;
                            });
                          }
                        },
                        child: Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: KeyShiftColors.surface,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Center(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _packageName == null
                                        ? 'Pick installed app...'
                                        : '$_appName ($_packageName)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        color: KeyShiftColors.lime),
                                  ),
                                ),
                                const Icon(Icons.apps_rounded,
                                    color: KeyShiftColors.lime, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // ── Save / edit actions ──────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.existing != null) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.onTest != null)
                            TextButton(
                              onPressed: () => widget.onTest?.call(Shortcut(
                                id: widget.existing!.id,
                                name: _preview,
                                mode: _mode,
                                keys: _keys,
                                action: _action,
                                packageName: _packageName,
                              )),
                              child: const Text('Test',
                                  style: TextStyle(color: KeyShiftColors.lime)),
                            ),
                          if (widget.onDelete != null)
                            TextButton(
                              onPressed: () {
                                widget.onDelete?.call();
                                Navigator.pop(context);
                              },
                              child: const Text('Delete',
                                  style:
                                      TextStyle(color: KeyShiftColors.orange)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    BouncingPressable(
                      scaleTarget: 0.97,
                      onTap: _keys.isEmpty ? null : _save,
                      child: Container(
                        height: 60,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: _keys.isEmpty
                              ? const Color(0xFF5C2816)
                              : KeyShiftColors.orange,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Save shortcut',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: _keys.isEmpty
                                ? const Color(0xFF2A120B)
                                : KeyShiftColors.white,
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

/// Bridges native hardware key events to the editor while recording.
class PlatformServiceBridge {
  static void Function(String json)? onHardwareKeyEvent;
}

class _ActionPickerSheet extends StatefulWidget {
  const _ActionPickerSheet();

  @override
  State<_ActionPickerSheet> createState() => _ActionPickerSheetState();
}

class _ActionPickerSheetState extends State<_ActionPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final matching = kActionCatalog
        .where((a) => a.label.toLowerCase().contains(q) || a.group.toLowerCase().contains(q))
        .toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.84,
      child: Column(
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: KeyShiftColors.surfaceElevated,
                borderRadius: BorderRadius.circular(2.5),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Choose action',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: KeyShiftColors.white)),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: KeyShiftColors.muted),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: KeyShiftColors.bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: TextField(
                controller: _search,
                style: const TextStyle(color: KeyShiftColors.white, fontSize: 17),
                decoration: const InputDecoration(
                  hintText: 'Search actions',
                  hintStyle: TextStyle(color: KeyShiftColors.muted, fontSize: 17),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                if (q.isEmpty || 'pick installed app'.contains(q))
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Pick installed app...',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: KeyShiftColors.lime)),
                    onTap: () => Navigator.pop(context, 'pick_app'),
                  ),
                ...kActionGroups.expand((group) {
                  final items = matching.where((a) => a.group == group).toList();
                  if (items.isEmpty) return <Widget>[];
                  return <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                      child: Text(
                        group.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: KeyShiftColors.lime),
                      ),
                    ),
                    ...items.map((a) => ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          dense: true,
                          title: Text(a.label,
                              style: const TextStyle(
                                  fontSize: 17, color: KeyShiftColors.white)),
                          onTap: () => Navigator.pop(context, a.id),
                        )),
                  ];
                }),
                if (matching.isEmpty && q.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('No actions found',
                          style: TextStyle(color: KeyShiftColors.muted)),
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

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: KeyShiftColors.muted,
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  final String label;
  final String keyName;
  final bool selected;
  final VoidCallback onTap;

  const _KeyButton({
    required this.label,
    required this.keyName,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return BouncingPressable(
      scaleTarget: 0.95,
      onTap: () {
        HapticFeedback.mediumImpact();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? KeyShiftColors.orange : KeyShiftColors.surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected
                ? KeyShiftColors.orange
                : KeyShiftColors.surfaceElevated,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: KeyShiftColors.white,
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return BouncingPressable(
      scaleTarget: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? KeyShiftColors.lime : KeyShiftColors.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.black : KeyShiftColors.white,
          ),
        ),
      ),
    );
  }
}
