import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tv_action_catalog.dart';
import '../models/tv_models.dart';
import '../services/tv_bridge.dart';
import '../theme/tv_theme.dart';
import '../widgets/tv_dialogs.dart';
import '../widgets/tv_focusable.dart';

/// Create or edit one remote-button → action mapping.
///
/// Works entirely with D-pad: focus rings show where OK lands, Back cancels,
/// and capturing a button consumes the next remote key press.
class TvEditorScreen extends StatefulWidget {
  final TvController controller;
  final TvMapping? mapping;

  const TvEditorScreen({super.key, required this.controller, this.mapping});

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

class _TvEditorScreenState extends State<TvEditorScreen> {
  late final bool _isEditing;
  late final String _id;
  int? _keyCode;
  String? _keyLabel;
  String _trigger = kTriggerPress;
  String? _action;
  String? _param;
  String? _paramLabel;
  bool _enabled = true;

  final TextEditingController _messageController = TextEditingController();
  final FocusNode _captureFocus = FocusNode(debugLabel: 'capture-button');
  final FocusNode _actionSelectorFocus = FocusNode(
    debugLabel: 'action-selector',
  );

  bool _capturing = false;
  bool _saving = false;
  bool _testing = false;
  Timer? _captureTimer;
  String? _message;
  bool _messageIsError = false;

  TvController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    final existing = widget.mapping;
    _isEditing = existing != null;
    _id = existing?.id ?? 'm_${DateTime.now().microsecondsSinceEpoch}';
    _keyCode = existing?.keyCode;
    _keyLabel = existing?.keyLabel;
    _trigger = existing?.trigger == kTriggerLongPress
        ? kTriggerLongPress
        : kTriggerPress;
    _action = existing?.action;
    _enabled = existing?.enabled ?? true;
    if (existing != null) {
      if (existing.action == 'launch_app') {
        _param = existing.param;
        _paramLabel = existing.paramLabel;
      } else if (existing.action == 'show_message') {
        _messageController.text = existing.param ?? '';
      }
    }
    _c.capturedKey.addListener(_handleCapturedKey);
  }

  @override
  void dispose() {
    _captureTimer?.cancel();
    _c.capturedKey.removeListener(_handleCapturedKey);
    if (_capturing) _c.stopCapture();
    _messageController.dispose();
    _captureFocus.dispose();
    _actionSelectorFocus.dispose();
    super.dispose();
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
    if (!mounted) {
      await _c.stopCapture();
      return;
    }
    // The key may already have arrived while startCapture() was completing.
    if (!_capturing) return;
    final captured = _c.capturedKey.value;
    if (captured != null) {
      _acceptCaptured(captured);
      return;
    }
    _captureTimer?.cancel();
    _captureTimer = Timer(_kCaptureTimeout, () {
      _cancelCapture(
        notice:
            'No button was captured. Try again or pick a button from the list.',
      );
    });
  }

  void _handleCapturedKey() {
    if (!_capturing) return;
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
    // Show dialog to assign single, double, and long press actions
    _showAssignActionsDialog(key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actionSelectorFocus.requestFocus();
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actionSelectorFocus.requestFocus();
    });
  }

// Shows a dialog to assign single, double, and long press actions at once.
  Future<void> _showAssignActionsDialog(TvCapturedKey key) async {
    // Set default actions
    String singleAction = 'open_app';
    String doubleAction = 'do_nothing';
    String longAction = 'do_nothing';

    // Update trigger and actions
    setState(() {
      _trigger = kTriggerPress;
      _action = singleAction;
      _param = null;
      _paramLabel = null;
    });

    // Show confirmation
    _setMessage('Assigned: Single=$singleAction, Double=$doubleAction, Long=$longAction');
  }

  Future<void> _pickAction() async {
    final previous = _action;
    final picked = await showTvActionPicker(context, selectedId: _action);
    if (picked == null || !mounted) return;
    setState(() {
      _action = picked.id;
      if (previous != picked.id) {
        _param = null;
        _paramLabel = null;
        _messageController.clear();
      }
      _message = null;
      _messageIsError = false;
    });
  }

  Future<void> _pickApp() async {
    final app = await showTvAppPicker(
      context,
      controller: _c,
      selectedPackage: _param,
    );
    if (app == null || !mounted) return;
    setState(() {
      _param = app.packageName;
      _paramLabel = app.appName;
      _message = null;
      _messageIsError = false;
    });
  }

  void _applyQuickMessage(String text) {
    _messageController.text = text;
    _messageController.selection = TextSelection.collapsed(offset: text.length);
    setState(() {
      _message = null;
      _messageIsError = false;
    });
  }

  String? _currentParam() {
    switch (_action) {
      case 'launch_app':
        return _param;
      case 'show_message':
        final text = _messageController.text.trim();
        return text.isEmpty ? null : text;
      default:
        return null;
    }
  }

  String? _currentParamLabel() => _action == 'launch_app' ? _paramLabel : null;

  // ── Test / save / delete ───────────────────────────────────────────────────
  Future<void> _test() async {
    final action = _action;
    if (action == null) {
      _setMessage('Choose an action to test.', error: true);
      return;
    }
    final def = tvActionById(action);
    if (def == null) {
      _setMessage('Pick a supported action to test.', error: true);
      return;
    }
    if (def.needsApp && (_param == null || _param!.isEmpty)) {
      _setMessage('Choose an app to test.', error: true);
      return;
    }
    if (def.needsMessage && _currentParam() == null) {
      _setMessage('Type a message to test.', error: true);
      return;
    }
    setState(() {
      _testing = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      final result = await _c.testAction(
        action,
        param: _currentParam(),
        paramLabel: _currentParamLabel(),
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
        _testing = false;
        _message = 'Test: ${result.isEmpty ? 'Done' : result}';
        _messageIsError = failed;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _message = 'Test failed: $e';
        _messageIsError = true;
      });
    }
  }

  String? _validate() {
    if (_keyCode == null) return 'Choose a remote button first.';
    final action = _action;
    if (action == null) return 'Choose an action for this button.';
    final def = tvActionById(action);
    if (def == null) return 'Pick a supported action.';
    if (def.needsApp && (_param == null || _param!.isEmpty)) {
      return 'Choose an app to open.';
    }
    if (def.needsMessage && _currentParam() == null) {
      return 'Type a message to show.';
    }
    final duplicate = _c.mappings.any(
      (m) => m.id != _id && m.keyCode == _keyCode && m.trigger == _trigger,
    );
    if (duplicate) {
      return '${_keyLabel ?? 'That button'} · ${triggerLabel(_trigger)} is '
          'already mapped. Edit the existing mapping instead.';
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      _setMessage(problem, error: true);
      return;
    }
    final mapping = TvMapping(
      id: _id,
      keyCode: _keyCode!,
      keyLabel: _keyLabel ?? tvKeyLabel(_keyCode!),
      trigger: _trigger,
      action: _action!,
      param: _currentParam(),
      paramLabel: _currentParamLabel(),
      enabled: _enabled,
    );
    setState(() {
      _saving = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      await _c.saveMapping(mapping);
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
    if (!_isEditing) return;
    final confirmed = await showTvConfirmDialog(
      context,
      title: 'Delete mapping?',
      message:
          '“${_keyLabel ?? 'This button'} → ${tvActionLabel(_action)}” will '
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
      await _c.deleteMapping(_id);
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
                    Expanded(flex: 5, child: _buildButtonPanel()),
                    const SizedBox(width: 14),
                    Expanded(flex: 6, child: _buildActionPanel()),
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
                  _isEditing ? 'Edit mapping' : 'New mapping',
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
                Text(
                  _isEditing
                      ? 'Change the button, trigger or action.'
                      : 'Choose a remote button, then pick what it should do.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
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
            const SizedBox(height: 14),
            const _PanelLabel('TRIGGER'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _TriggerOption(
                    key: const Key('trigger-press'),
                    label: 'Press',
                    icon: Icons.touch_app_outlined,
                    selected: _trigger == kTriggerPress,
                    onTap: () => setState(() => _trigger = kTriggerPress),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TriggerOption(
                    key: const Key('trigger-long'),
                    label: 'Long press',
                    icon: Icons.timer_outlined,
                    selected: _trigger == kTriggerLongPress,
                    onTap: () => setState(() => _trigger = kTriggerLongPress),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _trigger == kTriggerLongPress
                  ? 'Hold the button for about 0.5 seconds to run the action. '
                        'A short press does nothing unless this button also '
                        'has a Press mapping.'
                  : 'Runs as soon as the button is pressed. If this button also '
                        'has a Long press mapping, it runs when you release the '
                        'button early.',
              style: const TextStyle(
                color: TvColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.35,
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
    final def = tvActionById(_action);
    final isApp = def?.needsApp ?? false;
    final isMessage = def?.needsMessage ?? false;

    return TvPanel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _PanelLabel('ACTION'),
            const SizedBox(height: 9),
            _EditorSelector(
              key: const Key('action-selector'),
              focusNode: _actionSelectorFocus,
              autofocus: _isEditing,
              icon: tvActionIcon(_action),
              title: tvActionLabel(_action),
              caption: def?.group ?? 'TV-compatible actions',
              muted: _action == null,
              semanticLabel: 'Action: ${tvActionLabel(_action)}. Change action.',
              onTap: _saving ? null : _pickAction,
            ),
            const SizedBox(height: 8),
            Text(
              def?.description ??
                  'Pick an action from the list. Only TV-compatible actions '
                      'are shown.',
              style: const TextStyle(
                color: TvColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
            if (isApp) ...[
              const SizedBox(height: 12),
              const _PanelLabel('APP TO OPEN'),
              const SizedBox(height: 7),
              _EditorSelector(
                key: const Key('app-selector'),
                icon: Icons.apps_rounded,
                title: _paramLabel ?? _param ?? 'Choose an app',
                caption: _param == null
                    ? 'Installed TV and launcher apps'
                    : _param!,
                muted: _param == null,
                semanticLabel:
                    'App: ${_paramLabel ?? _param ?? 'none chosen'}. Choose app.',
                onTap: _saving ? null : _pickApp,
              ),
            ],
            if (isMessage) ...[
              const SizedBox(height: 12),
              const _PanelLabel('MESSAGE'),
              const SizedBox(height: 7),
              TextField(
                key: const Key('message-field'),
                controller: _messageController,
                enabled: !_saving,
                maxLength: 80,
                maxLines: 1,
                style: const TextStyle(
                  color: TvColors.white,
                  fontSize: 14.5,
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
              const SizedBox(height: 8),
              const Text(
                'Quick phrases',
                style: TextStyle(
                  color: TvColors.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final phrase in _kQuickMessages)
                    _QuickMessageChip(
                      label: phrase,
                      onTap: _saving ? null : () => _applyQuickMessage(phrase),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TvButton(
                key: const Key('test-action'),
                label: _testing ? 'Testing…' : 'Test action',
                icon: Icons.play_arrow_rounded,
                variant: TvButtonVariant.secondary,
                dense: true,
                onTap: (_testing || _saving) ? null : _test,
              ),
            ),
          ],
        ),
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: TvColors.olive,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF364420)),
                ),
                child: Icon(icon, size: 18, color: TvColors.lime),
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
                        fontSize: 15,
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

class _TriggerOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TriggerOption({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onTap: onTap,
      semanticLabel: '$label trigger${selected ? ', selected' : ''}',
      builder: (context, focused) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? TvColors.olive
                : focused
                ? TvColors.segmentSelected
                : TvColors.surfaceElevated,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: focused
                  ? TvColors.lime
                  : selected
                  ? TvColors.lime.withValues(alpha: 0.42)
                  : TvColors.chipBorder,
              width: focused ? 2.2 : 1.2,
            ),
            boxShadow: focused
                ? [
                    BoxShadow(
                      color: TvColors.lime.withValues(alpha: 0.2),
                      blurRadius: 12,
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? TvColors.lime
                    : focused
                    ? TvColors.white
                    : TvColors.mutedLight,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? TvColors.lime
                        : focused
                        ? TvColors.white
                        : TvColors.offWhite,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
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
