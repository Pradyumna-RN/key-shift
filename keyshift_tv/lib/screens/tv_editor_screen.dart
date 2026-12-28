import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tv_action_catalog.dart';
import '../models/tv_models.dart';
import '../services/tv_bridge.dart';
import '../theme/tv_theme.dart';
import '../widgets/tv_dialogs.dart';
import '../widgets/tv_focusable.dart';

/// Create or edit all action slots for one remote button.
///
/// A single entry holds up to three independent actions: single press,
/// double press and long press. Any slot left unset keeps the button's normal
/// (passthrough) behaviour for that trigger.
class TvEditorScreen extends StatefulWidget {
  final TvController controller;
  final TvMapping? mapping;
  final int? keyCode;

  const TvEditorScreen({
    super.key,
    required this.controller,
    this.mapping,
    this.keyCode,
  });

  @override
  State<TvEditorScreen> createState() => _TvEditorScreenState();
}

const List<String> _kQuickMessages = [
  'Hello!',
  'Dinner is ready',
  'On my way',
  'Paused — be right back',
];

const Duration _kCaptureTimeout = Duration(seconds: 10);

class _ActionSlot {
  String? action;
  String? param;
  String? paramLabel;
  final TextEditingController messageController = TextEditingController();
  final FocusNode focusNode = FocusNode();

  bool get isAssigned => action != null && action!.isNotEmpty;

  void clear() {
    action = null;
    param = null;
    paramLabel = null;
    messageController.clear();
  }

  void dispose() {
    messageController.dispose();
    focusNode.dispose();
  }
}

class _TvEditorScreenState extends State<TvEditorScreen> {
  late final bool _isEditing;
  String _id = '';
  int? _keyCode;
  String? _keyLabel;
  bool _enabled = true;

  final Map<String, _ActionSlot> _slots = {
    for (final trigger in kActionTriggers) trigger: _ActionSlot(),
  };

  final FocusNode _captureFocus = FocusNode(debugLabel: 'capture-button');

  bool _capturing = false;
  bool _saving = false;
  String? _testingTrigger;
  Timer? _captureTimer;
  String? _message;
  bool _messageIsError = false;

  TvController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    final existing = widget.mapping;
    _isEditing = existing != null || widget.keyCode != null;
    _keyCode = existing?.keyCode ?? widget.keyCode;
    _keyLabel =
        existing?.keyLabel ??
        (widget.keyCode != null ? tvKeyLabel(widget.keyCode!) : null);
    _id = existing?.id ?? 'm_${DateTime.now().microsecondsSinceEpoch}';
    if (_keyCode != null) {
      _loadSlotsFor(_keyCode!);
    }
    _c.capturedKey.addListener(_handleCapturedKey);
  }

  @override
  void dispose() {
    _captureTimer?.cancel();
    _c.capturedKey.removeListener(_handleCapturedKey);
    if (_capturing) _c.stopCapture();
    _captureFocus.dispose();
    for (final slot in _slots.values) {
      slot.dispose();
    }
    super.dispose();
  }

  /// Populates the three action slots from any existing mappings for [keyCode].
  void _loadSlotsFor(int keyCode) {
    for (final slot in _slots.values) {
      slot.clear();
    }
    final existing = _c.mappings.where((m) => m.keyCode == keyCode).toList();
    if (existing.isNotEmpty) {
      _enabled = existing.first.enabled;
      _id = existing.first.id;
      for (final m in existing) {
        final slot = _slots[m.trigger];
        if (slot == null) continue;
        slot.action = m.action;
        slot.param = m.param;
        slot.paramLabel = m.paramLabel;
        if (m.action == 'show_message') {
          slot.messageController.text = m.param ?? '';
        }
      }
    }
  }

  void _setMessage(String? message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  // ── Remote button capture ──────────────────────────────────────────────────
  Future<void> _beginCapture() async {
    final status = _c.status;
    if (!status.accessibilityEnabled) {
      _setMessage(
        'Enable the KeyShift TV accessibility service first, then capture a '
        'button. You can also pick one from the button list.',
        error: true,
      );
      return;
    }
    if (!status.serviceConnected) {
      _setMessage(
        'The accessibility service is still connecting. Try again in a '
        'moment, or pick a button from the list.',
        error: true,
      );
      return;
    }
    if (_capturing) return;
    setState(() {
      _capturing = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      await _c.startCapture();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _message = 'Could not start button capture: $e';
        _messageIsError = true;
      });
      return;
    }
    _captureTimer = Timer(_kCaptureTimeout, () {
      if (!mounted) return;
      _cancelCapture(notice: 'No button was captured. Capture timed out.');
    });
  }

  void _handleCapturedKey() {
    final key = _c.capturedKey.value;
    if (key == null) return;
    _acceptCaptured(key);
  }

  void _acceptCaptured(TvCapturedKey key) {
    _captureTimer?.cancel();
    _captureTimer = null;
    _c.stopCapture();
    if (!mounted) return;
    final label = key.keyLabel.isEmpty ? tvKeyLabel(key.keyCode) : key.keyLabel;
    setState(() {
      _capturing = false;
      _keyCode = key.keyCode;
      _keyLabel = label;
      _message = 'Captured $label (code ${key.keyCode}).';
      _messageIsError = false;
    });
    _loadSlotsFor(key.keyCode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _slots[kTriggerPress]?.focusNode.requestFocus();
    });
  }

  void _cancelCapture({String? notice}) {
    _captureTimer?.cancel();
    _captureTimer = null;
    _c.stopCapture();
    if (!mounted) return;
    setState(() {
      _capturing = false;
      if (notice != null) {
        _message = notice;
        _messageIsError = false;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _captureFocus.requestFocus();
    });
  }

  // ── Pickers ────────────────────────────────────────────────────────────────
  Future<void> _pickKey() async {
    final key = await showTvKeyPicker(context, selectedKeyCode: _keyCode);
    if (key == null || !mounted) return;
    setState(() {
      _keyCode = key.keyCode;
      _keyLabel = key.label;
      _message = 'Selected ${key.label} (code ${key.keyCode}).';
      _messageIsError = false;
    });
    _loadSlotsFor(key.keyCode);
  }

  Future<void> _pickSlotAction(String trigger) async {
    final slot = _slots[trigger]!;
    final previous = slot.action;
    final picked = await showTvActionPicker(context, selectedId: slot.action);
    if (picked == null || !mounted) return;
    if (picked.id == kActionNormal) {
      _clearSlot(trigger);
      return;
    }
    setState(() {
      slot.action = picked.id;
      if (previous != picked.id) {
        slot.param = null;
        slot.paramLabel = null;
        slot.messageController.clear();
      }
      _message = null;
      _messageIsError = false;
    });
  }

  Future<void> _pickSlotApp(String trigger) async {
    final slot = _slots[trigger]!;
    final app = await showTvAppPicker(
      context,
      controller: _c,
      selectedPackage: slot.param,
    );
    if (app == null || !mounted) return;
    setState(() {
      slot.param = app.packageName;
      slot.paramLabel = app.appName;
      _message = null;
      _messageIsError = false;
    });
  }

  void _clearSlot(String trigger) {
    final slot = _slots[trigger]!;
    setState(() {
      slot.clear();
      _message =
          '${triggerActionTitle(trigger)} set to Normal (default button behaviour).';
      _messageIsError = false;
    });
  }

  void _applyQuickMessage(String trigger, String text) {
    final slot = _slots[trigger]!;
    slot.messageController.text = text;
    slot.messageController.selection = TextSelection.collapsed(
      offset: text.length,
    );
    setState(() {
      _message = null;
      _messageIsError = false;
    });
  }

  String? _slotParam(String trigger) {
    final slot = _slots[trigger]!;
    return switch (slot.action) {
      'launch_app' => slot.param,
      'show_message' =>
        slot.messageController.text.trim().isEmpty
            ? null
            : slot.messageController.text.trim(),
      _ => null,
    };
  }

  String? _slotParamLabel(String trigger) {
    final slot = _slots[trigger]!;
    return slot.action == 'launch_app' ? slot.paramLabel : null;
  }

  // ── Test / save / delete ───────────────────────────────────────────────────
  Future<void> _testSlot(String trigger) async {
    final slot = _slots[trigger]!;
    final action = slot.action;
    if (action == null) {
      _setMessage('Choose an action to test.', error: true);
      return;
    }
    final def = tvActionById(action);
    if (def == null) {
      _setMessage('Pick a supported action to test.', error: true);
      return;
    }
    if (def.needsApp && (slot.param == null || slot.param!.isEmpty)) {
      _setMessage('Choose an app to test.', error: true);
      return;
    }
    if (def.needsMessage && _slotParam(trigger) == null) {
      _setMessage('Type a message to test.', error: true);
      return;
    }
    setState(() {
      _testingTrigger = trigger;
      _message = null;
      _messageIsError = false;
    });
    try {
      final result = await _c.testAction(
        action,
        param: _slotParam(trigger),
        paramLabel: _slotParamLabel(trigger),
      );
      if (!mounted) return;
      final lower = result.toLowerCase();
      final failed =
          lower.startsWith('failed') ||
          lower.contains('needs android') ||
          lower.contains('no app selected') ||
          lower.contains('unknown action') ||
          lower.contains('unavailable') ||
          lower.contains('not bound') ||
          lower.contains('not supported');
      setState(() {
        _testingTrigger = null;
        _message = 'Test: ${result.isEmpty ? 'Done' : result}';
        _messageIsError = failed;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testingTrigger = null;
        _message = 'Test failed: $e';
        _messageIsError = true;
      });
    }
  }

  String? _validate() {
    if (_keyCode == null) return 'Choose a remote button first.';
    for (final trigger in kActionTriggers) {
      final slot = _slots[trigger]!;
      if (!slot.isAssigned) continue;
      final def = tvActionById(slot.action);
      if (def == null) return 'Pick a supported action.';
      if (def.needsApp && (slot.param == null || slot.param!.isEmpty)) {
        return 'Choose an app for ${triggerActionTitle(trigger)}.';
      }
      if (def.needsMessage && _slotParam(trigger) == null) {
        return 'Type a message for ${triggerActionTitle(trigger)}.';
      }
    }
    // All slots set to Normal is valid — saving removes the button's mappings
    // so it keeps its original TV behaviour.
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      _setMessage(problem, error: true);
      return;
    }
    final label = _keyLabel ?? tvKeyLabel(_keyCode!);
    final desired = <TvMapping>[];
    var first = true;
    for (final trigger in kActionTriggers) {
      final slot = _slots[trigger]!;
      if (!slot.isAssigned) continue;
      desired.add(
        TvMapping(
          id: first ? _id : '${_id}_$trigger',
          keyCode: _keyCode!,
          keyLabel: label,
          trigger: trigger,
          action: slot.action!,
          param: _slotParam(trigger),
          paramLabel: _slotParamLabel(trigger),
          enabled: _enabled,
        ),
      );
      first = false;
    }
    setState(() {
      _saving = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      await _c.replaceButtonMappings(_keyCode!, desired);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = 'Could not save mapping: $e';
        _messageIsError = true;
      });
    }
  }

  Future<void> _delete() async {
    if (!_isEditing || _keyCode == null) return;
    final confirmed = await showTvConfirmDialog(
      context,
      title: 'Delete button mapping?',
      message:
          'All actions for “${_keyLabel ?? tvKeyLabel(_keyCode!)}” will '
          'be removed. The remote button will work normally again.',
      confirmLabel: 'Delete',
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      await _c.deleteButtonMappings(_keyCode!);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = 'Could not delete mapping: $e';
        _messageIsError = true;
      });
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_capturing) return _buildCaptureOverlay();
    return Scaffold(
      backgroundColor: TvColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 4, child: _buildButtonPanel()),
                    const SizedBox(width: 14),
                    Expanded(flex: 7, child: _buildActionPanel()),
                  ],
                ),
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 18, 8),
      child: Row(
        children: [
          TvButton(
            key: const Key('editor-back'),
            label: 'Back',
            icon: Icons.arrow_back_rounded,
            variant: TvButtonVariant.quiet,
            dense: true,
            ensureVisible: false,
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _isEditing ? 'Edit button' : 'New button mapping',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: TvColors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Set actions for single press, double press and long press.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: TvColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Enabled',
            style: TextStyle(
              color: TvColors.mutedLight,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
          TvToggle(
            key: const Key('editor-enabled-toggle'),
            value: _enabled,
            semanticLabel: 'Mapping enabled',
            onTap: _saving ? null : () => setState(() => _enabled = !_enabled),
          ),
        ],
      ),
    );
  }

  Widget _buildButtonPanel() {
    return TvPanel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _PanelLabel('REMOTE BUTTON'),
            const SizedBox(height: 9),
            _buildKeyPreview(),
            const SizedBox(height: 10),
            TvButton(
              key: const Key('capture-button'),
              focusNode: _captureFocus,
              label: _keyCode == null
                  ? 'Capture remote button'
                  : 'Capture a different button',
              icon: Icons.sensors_rounded,
              variant: TvButtonVariant.primary,
              expand: true,
              dense: true,
              autofocus: !_isEditing,
              onTap: _saving ? null : _beginCapture,
            ),
            const SizedBox(height: 7),
            TvButton(
              key: const Key('choose-key-button'),
              label: 'Choose from button list',
              icon: Icons.format_list_bulleted_rounded,
              variant: TvButtonVariant.secondary,
              expand: true,
              dense: true,
              onTap: _saving ? null : _pickKey,
            ),
            const SizedBox(height: 16),
            const _PanelLabel('HOW IT WORKS'),
            const SizedBox(height: 7),
            const Text(
              'One button — three actions. Assign any combination of single '
              'press, double press and long press. Leave a trigger as '
              '“Normal” to keep the button’s original behaviour.',
              style: TextStyle(
                color: TvColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyPreview() {
    final hasKey = _keyCode != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: hasKey ? TvColors.olive : TvColors.surfaceElevated,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: hasKey
              ? TvColors.lime.withValues(alpha: 0.45)
              : TvColors.chipBorder,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: hasKey
                  ? TvColors.bg.withValues(alpha: 0.35)
                  : TvColors.segmentSelected,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: hasKey
                    ? TvColors.lime.withValues(alpha: 0.35)
                    : TvColors.chipBorder,
              ),
            ),
            child: Icon(
              hasKey ? tvKeyIcon(_keyCode!) : Icons.settings_remote_rounded,
              color: hasKey ? TvColors.lime : TvColors.mutedLight,
              size: 21,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasKey ? (_keyLabel ?? tvKeyLabel(_keyCode!)) : 'No button chosen',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: hasKey ? TvColors.white : TvColors.mutedLight,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasKey
                      ? 'Remote key code ${_keyCode!}'
                      : 'Capture it from your remote, or pick from the list.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: hasKey ? TvColors.mutedLight : TvColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionPanel() {
    return TvPanel(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _PanelLabel('ACTIONS BY PRESS TYPE'),
            const SizedBox(height: 4),
            for (final trigger in kActionTriggers) ...[
              _buildSlotSection(trigger),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSlotSection(String trigger) {
    final slot = _slots[trigger]!;
    final keySuffix = trigger.replaceAll('_', '-');
    final def = tvActionById(slot.action);
    final isApp = def?.needsApp ?? false;
    final isMessage = def?.needsMessage ?? false;

    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
      decoration: BoxDecoration(
        color: TvColors.surfaceElevated.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TvColors.chipBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                switch (trigger) {
                  kTriggerDoublePress => Icons.double_arrow_rounded,
                  kTriggerLongPress => Icons.timer_outlined,
                  _ => Icons.touch_app_outlined,
                },
                size: 14,
                color: slot.isAssigned ? TvColors.lime : TvColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  triggerActionTitle(trigger).toUpperCase(),
                  style: const TextStyle(
                    color: TvColors.mutedLight,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              if (slot.isAssigned)
                TvButton(
                  key: Key('clear-action-$keySuffix'),
                  label: 'Use normal',
                  variant: TvButtonVariant.quiet,
                  dense: true,
                  ensureVisible: false,
                  onTap: _saving ? null : () => _clearSlot(trigger),
                ),
            ],
          ),
          const SizedBox(height: 7),
          _EditorSelector(
            key: Key('action-selector-$keySuffix'),
            focusNode: slot.focusNode,
            autofocus: _isEditing && trigger == kTriggerPress,
            icon: slot.isAssigned ? tvActionIcon(slot.action) : Icons.remove_circle_outlined,
            title: slot.isAssigned ? tvActionLabel(slot.action) : 'Normal (default)',
            caption: def?.group ?? 'Keeps the button’s normal behaviour',
            muted: !slot.isAssigned,
            semanticLabel:
                '${triggerActionTitle(trigger)}: '
                '${slot.isAssigned ? tvActionLabel(slot.action) : 'Normal (default)'}. Change action.',
            onTap: _saving ? null : () => _pickSlotAction(trigger),
          ),
          const SizedBox(height: 5),
          Text(
            def?.description ??
                'Leave as Normal to let the TV handle this press type.',
            style: const TextStyle(
              color: TvColors.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              height: 1.3,
            ),
          ),
          if (isApp) ...[
            const SizedBox(height: 8),
            _EditorSelector(
              key: Key('app-selector-$keySuffix'),
              icon: Icons.apps_rounded,
              title: slot.paramLabel ?? slot.param ?? 'Choose an app',
              caption: slot.param == null
                  ? 'Installed TV and launcher apps'
                  : slot.param!,
              muted: slot.param == null,
              semanticLabel:
                  'App: ${slot.paramLabel ?? slot.param ?? 'none chosen'}. Choose app.',
              onTap: _saving ? null : () => _pickSlotApp(trigger),
            ),
          ],
          if (isMessage) ...[
            const SizedBox(height: 8),
            TextField(
              key: Key('message-field-$keySuffix'),
              controller: slot.messageController,
              enabled: !_saving,
              maxLength: 80,
              maxLines: 1,
              style: const TextStyle(
                color: TvColors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                hintText: 'Message to show on screen',
                counterText: '',
              ),
              onChanged: (_) {
                if (_messageIsError) {
                  setState(() {
                    _message = null;
                    _messageIsError = false;
                  });
                }
              },
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final phrase in _kQuickMessages)
                  _QuickMessageChip(
                    label: phrase,
                    onTap: _saving
                        ? null
                        : () => _applyQuickMessage(trigger, phrase),
                  ),
              ],
            ),
          ],
          if (slot.isAssigned) ...[
            const SizedBox(height: 7),
            Align(
              alignment: Alignment.centerLeft,
              child: TvButton(
                key: Key('test-action-$keySuffix'),
                label: _testingTrigger == trigger ? 'Testing…' : 'Test action',
                icon: Icons.play_arrow_rounded,
                variant: TvButtonVariant.secondary,
                dense: true,
                ensureVisible: false,
                onTap: (_testingTrigger != null || _saving)
                    ? null
                    : () => _testSlot(trigger),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    final hasMessage = _message != null;
    final color = !hasMessage
        ? TvColors.muted
        : _messageIsError
        ? TvColors.orange
        : const Color(0xFFD6F58A);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: TvColors.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (hasMessage) ...[
                  Icon(
                    _messageIsError
                        ? Icons.error_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 16,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    _message ?? 'Changes apply as soon as you save.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (_isEditing) ...[
            TvButton(
              key: const Key('delete-mapping'),
              label: 'Delete',
              icon: Icons.delete_outline_rounded,
              variant: TvButtonVariant.danger,
              dense: true,
              ensureVisible: false,
              onTap: _saving ? null : _delete,
            ),
            const SizedBox(width: 8),
          ],
          TvButton(
            key: const Key('save-mapping'),
            label: _saving ? 'Saving…' : 'Save mapping',
            icon: Icons.check_rounded,
            variant: TvButtonVariant.primary,
            dense: true,
            ensureVisible: false,
            onTap: _saving ? null : _save,
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureOverlay() {
    return Scaffold(
      backgroundColor: TvColors.recordingBg,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned(
              top: 16,
              left: 20,
              right: 20,
              child: Row(
                children: [
                  Icon(
                    Icons.settings_remote_rounded,
                    color: TvColors.orange,
                    size: 18,
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'CAPTURE REMOTE BUTTON',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: TvColors.orange,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: const Color(0xFF3A1D12),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: TvColors.orange.withValues(alpha: 0.65),
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: TvColors.orange.withValues(alpha: 0.22),
                              blurRadius: 30,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.settings_remote_rounded,
                          color: TvColors.orange,
                          size: 42,
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Press a button on your remote',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: TvColors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'The first button you press will be captured for this '
                        'mapping. It cancels by itself after 10 seconds.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFFD9B5A5),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TvButton(
                        key: const Key('cancel-capture'),
                        label: 'Cancel capture',
                        icon: Icons.close_rounded,
                        variant: TvButtonVariant.secondary,
                        autofocus: true,
                        onTap: () => _cancelCapture(),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'While capturing, every remote button press is held '
                        'for capture instead of running its normal action.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFFB58B7B),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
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
    );
  }
}

class _PanelLabel extends StatelessWidget {
  final String text;

  const _PanelLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: TvColors.muted,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        height: 1.2,
      ),
    );
  }
}

class _EditorSelector extends StatelessWidget {
  final IconData icon;
  final String title;
  final String caption;
  final bool muted;
  final String semanticLabel;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final bool autofocus;

  const _EditorSelector({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    required this.muted,
    required this.semanticLabel,
    this.onTap,
    this.focusNode,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onTap: onTap,
      focusNode: focusNode,
      autofocus: autofocus,
      semanticLabel: semanticLabel,
      builder: (context, focused) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: focused ? TvColors.segmentSelected : TvColors.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: focused ? TvColors.lime : TvColors.chipBorder,
              width: focused ? 2.2 : 1.2,
            ),
            boxShadow: focused
                ? [
                    BoxShadow(
                      color: TvColors.lime.withValues(alpha: 0.2),
                      blurRadius: 14,
                    ),
                  ]
                : const [],
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: TvColors.olive,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF364420)),
                ),
                child: Icon(icon, size: 17, color: TvColors.lime),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: muted ? TvColors.mutedLight : TvColors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: TvColors.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.expand_more_rounded,
                color: focused ? TvColors.lime : TvColors.muted,
                size: 20,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickMessageChip extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _QuickMessageChip({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onTap: onTap,
      semanticLabel: 'Use quick phrase: $label',
      ensureVisible: false,
      builder: (context, focused) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: focused ? TvColors.segmentSelected : TvColors.surfaceElevated,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: focused ? TvColors.lime : TvColors.chipBorder,
              width: focused ? 2 : 1.1,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: focused ? TvColors.white : TvColors.offWhite,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        );
      },
    );
  }
}
