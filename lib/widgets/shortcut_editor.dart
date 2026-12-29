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
  final Future<List<String>> Function()? onLoadInputDevices;

  const ShortcutEditor({
    super.key,
    this.existing,
    required this.onSave,
    this.onDelete,
    this.onTest,
    required this.onLoadApps,
    this.onLoadInputDevices,
  });

  @override
  State<ShortcutEditor> createState() => _ShortcutEditorState();
}

class _ShortcutEditorState extends State<ShortcutEditor> {
  static const MethodChannel _channel =
      MethodChannel('com.example.powerremapper/accessibility');

  static const String _gestureOne = 'one_key';
  static const String _gestureTogether = 'together';
  static const String _gestureSequence = 'sequence';

  late String _gesture;
  late bool _isLong;
  late List<String> _keys;
  late String _action;
  late String? _packageName;
  late String? _appName;
  List<String> _inputDevices = const [];
  /// Device buttons that have actually been pressed during recording.
  /// No full key list is shown; a chip appears only once its button is used.
  final Set<String> _recordedDeviceKeys = <String>{};
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _paramCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final existingMode = widget.existing?.mode ?? kModeSinglePress;
    _gesture = switch (existingMode) {
      kModeShortTogether || kModeLongTogether => _gestureTogether,
      kModeInSequence => _gestureSequence,
      _ => _gestureOne,
    };
    _isLong = existingMode == kModeSingleLong ||
        existingMode == kModeLongTogether;
    _keys = List<String>.from(widget.existing?.keys ?? const []);
    _recordedDeviceKeys.addAll(_keys.where(
      (k) => k != kKeyVolUp && k != kKeyVolDown && k != kKeyPower,
    ));
    _action = widget.existing?.action ?? kActionOpenApp;
    _packageName = widget.existing?.packageName;
    _nameCtrl.text = widget.existing?.name ?? '';
    _paramCtrl.text = widget.existing?.param ?? '';
    if (widget.onLoadInputDevices != null) {
      widget.onLoadInputDevices!().then((devices) {
        if (mounted) setState(() => _inputDevices = devices);
      });
    }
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

  /// The native mode that corresponds to the current v2 gesture selection.
  String get _mode => switch (_gesture) {
        _gestureTogether =>
          _isLong ? kModeLongTogether : kModeShortTogether,
        _gestureSequence => kModeInSequence,
        _ => _isLong ? kModeSingleLong : kModeSinglePress,
      };

  void _onHardwareKeyEvent(String json) {
    try {
      final map = jsonDecode(json) as Map<String, dynamic>;
      if (map['action'] == 'down') {
        final key = map['key'] as String?;
        if (key != null && isValidKey(key) && mounted) {
          if (key != kKeyVolUp && key != kKeyVolDown && key != kKeyPower) {
            _recordedDeviceKeys.add(key);
          }
          _recordKey(key, fromHardware: true);
        }
      }
    } catch (_) {
      // Ignore malformed events.
    }
  }

  void _recordKey(String key, {bool fromHardware = false}) {
    HapticFeedback.selectionClick();
    setState(() {
      switch (_gesture) {
        case _gestureOne:
          _keys = [key];
        case _gestureTogether:
          if (_keys.contains(key)) {
            // Tapping an already-selected button deselects it; a physical
            // press while recording just keeps it selected.
            if (!fromHardware) _keys.remove(key);
          } else if (_keys.length < 3) {
            _keys.add(key);
          }
        default: // sequence
          if (_keys.length < 6) _keys.add(key);
      }
    });
  }

  void _setGesture(String gesture) {
    if (gesture == _gesture) return;
    HapticFeedback.selectionClick();
    setState(() {
      _gesture = gesture;
      if (gesture == _gestureOne && _keys.length > 1) {
        _keys = [_keys.first];
      } else if (gesture == _gestureTogether) {
        final distinct = <String>[];
        for (final k in _keys) {
          if (!distinct.contains(k)) distinct.add(k);
          if (distinct.length == 3) break;
        }
        _keys = distinct;
      }
    });
  }

  void _setLong(bool isLong) {
    if (isLong == _isLong) return;
    HapticFeedback.selectionClick();
    setState(() => _isLong = isLong);
  }

  String get _actionLabel {
    if (_action == kActionLaunchApp) {
      return _appName ?? _packageName ?? 'Launch app';
    }
    return findActionDef(_action)?.label ?? _action;
  }

  String? get _paramHint => findActionDef(_action)?.paramHint;

  String get _nameFallback {
    if (_keys.isEmpty) return '';
    final names = _keys.map(keyLabel).join(' + ');
    final prefix =
        (_isLong && _gesture != _gestureSequence) ? 'Long ' : 'Short ';
    return _gesture == _gestureSequence ? names : '$prefix$names';
  }

  void _save() {
    if (_keys.isEmpty) return;
    HapticFeedback.mediumImpact();
    final name =
        _nameCtrl.text.trim().isEmpty ? _nameFallback : _nameCtrl.text.trim();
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
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (ctx) => _ActionPickerSheet(selectedAction: _action),
    );
    if (chosen == null || !mounted) return;
    if (chosen == 'pick_app' || chosen == kActionLaunchApp) {
      await _pickInstalledApp();
      return;
    }
    setState(() {
      _action = chosen;
      _paramCtrl.clear();
      _packageName = null;
      _appName = null;
    });
  }

  Future<void> _pickInstalledApp() async {
    final apps = await widget.onLoadApps();
    if (!mounted || apps.isEmpty) return;
    final app = await AppPickerSheet.show(
      context,
      apps: apps,
      currentlySelectedPackage: _packageName,
    );
    if (app != null && mounted) {
      setState(() {
        _action = kActionLaunchApp;
        _packageName = app.packageName;
        _appName = app.appName;
        _paramCtrl.clear();
      });
    }
  }

  Widget _buildSummary() {
    final children = <Widget>[];
    if (_keys.isEmpty) {
      children.add(const Text(
        'No buttons selected',
        style: TextStyle(fontSize: 14.5, color: KeyShiftColors.muted),
      ));
    } else {
      final sep = _gesture == _gestureTogether
          ? '+'
          : _gesture == _gestureSequence
              ? 'then'
              : null;
      for (var i = 0; i < _keys.length; i++) {
        if (i > 0 && sep != null) {
          children.add(Text(
            sep,
            style: const TextStyle(fontSize: 13.5, color: KeyShiftColors.muted),
          ));
        }
        children.add(KeyChip(label: keyChipLabel(_keys[i])));
      }
      if (_gesture != _gestureSequence) {
        children.add(Text(
          _isLong ? 'Long press' : 'Short press',
          style: const TextStyle(fontSize: 14.5, color: KeyShiftColors.muted),
        ));
      }
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
      decoration: BoxDecoration(
        color: KeyShiftColors.bg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: KeyShiftColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 7,
              runSpacing: 5,
              children: children,
            ),
          ),
          if (_keys.isNotEmpty)
            BouncingPressable(
              scaleTarget: 0.94,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _keys.clear());
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  'Clear',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: KeyShiftColors.lime,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
              // ── Header: back + title + recording pill ────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 20, 0),
                child: Row(
                  children: [
                    BouncingPressable(
                      scaleTarget: 0.9,
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.arrow_back_rounded,
                            color: KeyShiftColors.white, size: 26),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.existing == null
                            ? 'New shortcut'
                            : 'Edit shortcut',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: KeyShiftColors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: KeyShiftColors.recordingBg,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle,
                              size: 7, color: KeyShiftColors.orange),
                          SizedBox(width: 6),
                          Text(
                            'Recording',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: KeyShiftColors.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    // ── Gesture ────────────────────────────────────────
                    const _SectionLabel('Gesture'),
                    const SizedBox(height: 8),
                    _SegmentedControl(
                      segments: const [
                        (_gestureOne, 'One key'),
                        (_gestureTogether, 'Together'),
                        (_gestureSequence, 'Sequence'),
                      ],
                      selected: _gesture,
                      onChanged: _setGesture,
                    ),
                    if (_gesture != _gestureSequence) ...[
                      const SizedBox(height: 14),
                      _SegmentedControl(
                        segments: [
                          ('short', 'Short press'),
                          ('long', 'Long press'),
                        ],
                        selected: _isLong ? 'long' : 'short',
                        onChanged: (v) => _setLong(v == 'long'),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // ── Press a button ─────────────────────────────────
                    const _SectionLabel('Press a button'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _KeyButton(
                            label: 'Volume +',
                            selected: _keys.contains(kKeyVolUp),
                            onTap: () => _recordKey(kKeyVolUp),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _KeyButton(
                            label: 'Volume −',
                            selected: _keys.contains(kKeyVolDown),
                            onTap: () => _recordKey(kKeyVolDown),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _KeyButton(
                            label: 'Power',
                            selected: _keys.contains(kKeyPower),
                            onTap: () => _recordKey(kKeyPower),
                          ),
                        ),
                      ],
                    ),
                    // Buttons from connected input devices (gamepads,
                    // keyboards, mice, remotes). Tap to toggle them
                    // like the built-in keys.
                    if (_inputDevices.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Connected devices: ${_inputDevices.join(', ')}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: KeyShiftColors.muted,
                        ),
                      ),
                    ],
                    if (_recordedDeviceKeys.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Recorded buttons',
                        style: const TextStyle(
                          fontSize: 13,
                          color: KeyShiftColors.muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _recordedDeviceKeys.map((k) => _KeyButton(
                          label: keyLabel(k),
                          selected: _keys.contains(k),
                          onTap: () => _recordKey(k),
                        )).toList(),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // ── Gesture summary bar ────────────────────────────
                    _buildSummary(),
                    const SizedBox(height: 18),

                    // ── Action card ────────────────────────────────────
                    const _SectionLabel('Action'),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: KeyShiftColors.surface,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          BouncingPressable(
                            scaleTarget: 0.99,
                            onTap: _pickAction,
                            child: Container(
                              height: 54,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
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
                                        color: KeyShiftColors.white,
                                      ),
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded,
                                      color: KeyShiftColors.muted, size: 24),
                                ],
                              ),
                            ),
                          ),
                          Container(
                              height: 1, color: KeyShiftColors.divider),
                          SizedBox(
                            height: 52,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              child: Center(
                                child: TextField(
                                  controller: _nameCtrl,
                                  style: const TextStyle(
                                      fontSize: 16,
                                      color: KeyShiftColors.white),
                                  textInputAction: TextInputAction.done,
                                  decoration: const InputDecoration(
                                    hintText: 'Name (optional)',
                                    hintStyle: TextStyle(
                                        fontSize: 16,
                                        color: KeyShiftColors.muted),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (_paramHint != null) ...[
                            Container(
                                height: 1, color: KeyShiftColors.divider),
                            if (_action == kActionChangeRinger)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    18, 12, 18, 14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 8,
                                      children:
                                          const ['ring', 'vibrate', 'silent']
                                              .map(
                                        (mode) {
                                          final selectedModes = _paramCtrl
                                              .text
                                              .trim()
                                              .toLowerCase()
                                              .split(',')
                                              .map((e) => e.trim())
                                              .where((e) => e.isNotEmpty)
                                              .toSet();
                                          final selected =
                                              selectedModes.contains(mode);
                                          return BouncingPressable(
                                            scaleTarget: 0.97,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                final next = {
                                                  ...selectedModes,
                                                };
                                                if (selected) {
                                                  next.remove(mode);
                                                } else {
                                                  next.add(mode);
                                                }
                                                // Keep at least one mode
                                                // selected.
                                                if (next.isEmpty) return;
                                                _paramCtrl.text = const [
                                                  'ring',
                                                  'vibrate',
                                                  'silent',
                                                ]
                                                    .where(next.contains)
                                                    .join(',');
                                              });
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 18,
                                                      vertical: 10),
                                              decoration: BoxDecoration(
                                                color: selected
                                                    ? KeyShiftColors.lime
                                                    : KeyShiftColors.bg,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Text(
                                                mode[0].toUpperCase() +
                                                    mode.substring(1),
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  color: selected
                                                      ? KeyShiftColors.bg
                                                      : KeyShiftColors.white,
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ).toList(),
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Select multiple modes to cycle through them.',
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: KeyShiftColors.muted),
                                    ),
                                  ],
                                ),
                              )
                            else
                              SizedBox(
                                height: 52,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 18),
                                  child: Center(
                                    child: TextField(
                                      controller: _paramCtrl,
                                      style: const TextStyle(
                                          fontSize: 16,
                                          color: KeyShiftColors.white),
                                      decoration: InputDecoration(
                                        hintText: _paramHint,
                                        hintStyle: const TextStyle(
                                            fontSize: 16,
                                            color: KeyShiftColors.muted),
                                        border: InputBorder.none,
                                        isDense: true,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                          if (_action == kActionLaunchApp) ...[
                            Container(
                                height: 1, color: KeyShiftColors.divider),
                            BouncingPressable(
                              scaleTarget: 0.99,
                              onTap: _pickInstalledApp,
                              child: Container(
                                height: 54,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 18),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _packageName == null
                                            ? 'Pick installed app'
                                            : '$_actionLabel · $_packageName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: _packageName == null
                                              ? KeyShiftColors.lime
                                              : KeyShiftColors.lime,
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.grid_view_rounded,
                                        color: KeyShiftColors.lime, size: 20),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Edit actions + Save ──────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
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
                                name: _nameFallback,
                                mode: _mode,
                                keys: _keys,
                                action: _action,
                                packageName: _packageName,
                                param: _paramHint == null
                                    ? null
                                    : _paramCtrl.text.trim(),
                              )),
                              child: const Text('Test',
                                  style: TextStyle(
                                      color: KeyShiftColors.lime,
                                      fontWeight: FontWeight.w700)),
                            ),
                          if (widget.onDelete != null)
                            TextButton(
                              onPressed: () {
                                widget.onDelete?.call();
                                Navigator.pop(context);
                              },
                              child: const Text('Delete',
                                  style: TextStyle(
                                      color: KeyShiftColors.orange,
                                      fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                    ],
                    BouncingPressable(
                      scaleTarget: 0.97,
                      onTap: _keys.isEmpty ? null : _save,
                      child: Container(
                        height: 54,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: _keys.isEmpty
                              ? KeyShiftColors.lime.withValues(alpha: 0.32)
                              : KeyShiftColors.lime,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Save shortcut',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: KeyShiftColors.bg
                                .withValues(alpha: _keys.isEmpty ? 0.6 : 1),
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
  final String selectedAction;

  const _ActionPickerSheet({required this.selectedAction});

  @override
  State<_ActionPickerSheet> createState() => _ActionPickerSheetState();
}

class _ActionPickerSheetState extends State<_ActionPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  /// Key attached to the currently selected action's row so the list can
  /// reopen focused on it instead of always starting at the top.
  final GlobalKey _selectedRowKey = GlobalKey(debugLabel: 'selected-action');
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  /// Approximate pixel offset of the selected row in the unfiltered list.
  /// Rows are fixed height (52 + 1px margins); headers are ~43px. This is
  /// only used to bring the selected row into the built/cache range — the
  /// following `ensureVisible` then aligns it exactly.
  double? _selectedApproxOffset() {
    const rowHeight = 54.0;
    const headerHeight = 43.0;
    if (widget.selectedAction == kActionLaunchApp) return 4 + 4;
    var offset = 4.0 + 4 + rowHeight; // list padding + pick-app row block
    for (final group in kActionGroups) {
      final items = kActionCatalog
          .where((a) => a.id != kActionLaunchApp && a.group == group)
          .toList();
      if (items.isEmpty) continue;
      final index =
          items.indexWhere((a) => a.id == widget.selectedAction);
      if (index >= 0) return offset + headerHeight + index * rowHeight;
      offset += headerHeight + items.length * rowHeight;
    }
    return null;
  }

  void _scrollToSelected() {
    if (!mounted || !_scrollController.hasClients) return;
    final approx = _selectedApproxOffset();
    if (approx == null) return;
    final position = _scrollController.position;
    const rowHeight = 54.0;
    final alreadyVisible = approx >= position.pixels &&
        approx + rowHeight <= position.pixels + position.viewportDimension;
    if (alreadyVisible) return;
    _scrollController.jumpTo(approx.clamp(0.0, position.maxScrollExtent));
    // The row may not have been built before the jump (ListView cache
    // extent); align exactly once it exists.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rowContext = _selectedRowKey.currentContext;
      if (rowContext == null) return;
      Scrollable.ensureVisible(
        rowContext,
        alignment: 0.15,
        duration: Duration.zero,
      );
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final matching = kActionCatalog
        .where((a) => a.id != kActionLaunchApp)
        .where((a) =>
            q.isEmpty ||
            a.label.toLowerCase().contains(q) ||
            a.group.toLowerCase().contains(q))
        .toList();
    final showPickApp = q.isEmpty ||
        'pick an installed app'.contains(q) ||
        'launch app'.contains(q) ||
        'pick app'.contains(q);
    final appLaunchSelected = widget.selectedAction == kActionLaunchApp;
    final media = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        height: media.size.height * 0.88,
        decoration: const BoxDecoration(
          color: KeyShiftColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            // ── Handle ───────────────────────────────────────────────
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: KeyShiftColors.handle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // ── Header ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose action',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: KeyShiftColors.white,
                      ),
                    ),
                  ),
                  BouncingPressable(
                    scaleTarget: 0.9,
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(20),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.close_rounded,
                          color: KeyShiftColors.mutedLight, size: 26),
                    ),
                  ),
                ],
              ),
            ),
            // ── Search pill ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: KeyShiftColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(23),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded,
                        color: KeyShiftColors.muted, size: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        style: const TextStyle(
                            color: KeyShiftColors.white, fontSize: 16),
                        cursorColor: KeyShiftColors.lime,
                        decoration: const InputDecoration(
                          hintText: 'Search actions',
                          hintStyle: TextStyle(
                              color: KeyShiftColors.muted, fontSize: 16),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        child: const Icon(Icons.cancel_rounded,
                            color: KeyShiftColors.muted, size: 18),
                      ),
                  ],
                ),
              ),
            ),
            // ── List ─────────────────────────────────────────────────
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                physics: const BouncingScrollPhysics(),
                children: [
                  if (showPickApp) ...[
                    const SizedBox(height: 4),
                    _ActionRow(
                      key: appLaunchSelected ? _selectedRowKey : null,
                      icon: Icons.grid_view_rounded,
                      label: 'Pick an installed app',
                      selected: appLaunchSelected,
                      bold: true,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context, 'pick_app');
                      },
                    ),
                  ],
                  ...kActionGroups.expand((group) {
                    final items =
                        matching.where((a) => a.group == group).toList();
                    if (items.isEmpty) return <Widget>[];
                    return <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                        child: Text(
                          group,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: KeyShiftColors.muted,
                          ),
                        ),
                      ),
                      ...items.map((a) => _ActionRow(
                            key: a.id == widget.selectedAction
                                ? _selectedRowKey
                                : null,
                            icon: actionIconFor(a.id),
                            label: a.label,
                            selected: a.id == widget.selectedAction,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              Navigator.pop(context, a.id);
                            },
                          )),
                    ];
                  }),
                  if (matching.isEmpty && !showPickApp)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'No actions found',
                          style: TextStyle(color: KeyShiftColors.muted),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool bold;
  final VoidCallback onTap;

  const _ActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    this.bold = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return BouncingPressable(
      scaleTarget: 0.98,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 52,
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? KeyShiftColors.olive : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 24,
              color: selected
                  ? KeyShiftColors.lime
                  : (bold ? KeyShiftColors.white : KeyShiftColors.mutedLight),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? KeyShiftColors.white
                      : (bold ? KeyShiftColors.white : KeyShiftColors.offWhite),
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check_rounded,
                  color: KeyShiftColors.lime, size: 22),
          ],
        ),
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
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: KeyShiftColors.muted,
      ),
    );
  }
}

/// Pill segmented control used for Gesture and Short/Long press.
class _SegmentedControl extends StatelessWidget {
  final List<(String, String)> segments;
  final String selected;
  final ValueChanged<String> onChanged;

  const _SegmentedControl({
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: KeyShiftColors.surface,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: segments.map((s) {
          final active = s.$1 == selected;
          return Expanded(
            child: BouncingPressable(
              scaleTarget: 0.97,
              onTap: () => onChanged(s.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                height: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active
                      ? KeyShiftColors.segmentSelected
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  s.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? KeyShiftColors.white : KeyShiftColors.muted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _KeyButton({
    required this.label,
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
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? KeyShiftColors.olive : KeyShiftColors.surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected ? KeyShiftColors.lime : KeyShiftColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: KeyShiftColors.white,
          ),
        ),
      ),
    );
  }
}
