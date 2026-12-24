import 'package:flutter/material.dart';

import 'tv_models.dart';

/// A TV-compatible action. The [id] must match a branch in
/// TvActionExecutor.runAction() in TvActionExecutor.kt.
///
/// Adding an action later is a two-step change: add the definition here and
/// add the matching branch in TvActionExecutor.kt.
@immutable
class TvActionDef {
  final String id;
  final String label;
  final String group;
  final String description;
  final IconData icon;

  /// True when the action launches an installed app and needs its package.
  final bool needsApp;

  /// True when the action takes a free-text message.
  final bool needsMessage;

  const TvActionDef(
    this.id,
    this.label,
    this.group,
    this.description,
    this.icon, {
    this.needsApp = false,
    this.needsMessage = false,
  });

  bool get needsParam => needsApp || needsMessage;
}

const String kGroupNavigation = 'Navigation';
const String kGroupVolume = 'Volume';
const String kGroupMedia = 'Media';
const String kGroupApps = 'Apps';
const String kGroupSystem = 'System';
const String kGroupOther = 'Other';

const List<String> kTvActionGroups = [
  kGroupNavigation,
  kGroupVolume,
  kGroupMedia,
  kGroupApps,
  kGroupSystem,
  kGroupOther,
];

/// Only reliable, permission-free Android TV actions are listed here.
/// Phone-only actions (flashlight, vibrate, ringer, calls, keyboard, etc.) are
/// intentionally absent.
const List<TvActionDef> kTvActions = [
  // ── Navigation ────────────────────────────────────────────────────────────
  TvActionDef(
    'go_back',
    'Back',
    kGroupNavigation,
    'Go back one screen.',
    Icons.arrow_back_rounded,
  ),
  TvActionDef(
    'go_home',
    'Home',
    kGroupNavigation,
    'Go to the TV home screen.',
    Icons.home_rounded,
  ),
  TvActionDef(
    'open_recents',
    'Recent apps',
    kGroupNavigation,
    'Show the recent apps switcher.',
    Icons.history_rounded,
  ),
  // ── Volume ────────────────────────────────────────────────────────────────
  TvActionDef(
    'volume_up',
    'Volume up',
    kGroupVolume,
    'Raise the media volume.',
    Icons.volume_up_rounded,
  ),
  TvActionDef(
    'volume_down',
    'Volume down',
    kGroupVolume,
    'Lower the media volume.',
    Icons.volume_down_rounded,
  ),
  TvActionDef(
    'toggle_mute',
    'Mute / unmute',
    kGroupVolume,
    'Toggle mute for the current audio output.',
    Icons.volume_off_rounded,
  ),
  // ── Media ─────────────────────────────────────────────────────────────────
  TvActionDef(
    'media_play_pause',
    'Play / pause',
    kGroupMedia,
    'Toggle playback in the active media app.',
    Icons.play_circle_outline_rounded,
  ),
  TvActionDef(
    'media_play',
    'Play',
    kGroupMedia,
    'Start or resume playback.',
    Icons.play_arrow_rounded,
  ),
  TvActionDef(
    'media_pause',
    'Pause',
    kGroupMedia,
    'Pause playback.',
    Icons.pause_rounded,
  ),
  TvActionDef(
    'media_stop',
    'Stop',
    kGroupMedia,
    'Stop playback.',
    Icons.stop_rounded,
  ),
  TvActionDef(
    'media_next',
    'Next track',
    kGroupMedia,
    'Skip to the next track or video.',
    Icons.skip_next_rounded,
  ),
  TvActionDef(
    'media_previous',
    'Previous track',
    kGroupMedia,
    'Go back to the previous track or video.',
    Icons.skip_previous_rounded,
  ),
  TvActionDef(
    'media_rewind',
    'Rewind',
    kGroupMedia,
    'Rewind the current media.',
    Icons.fast_rewind_rounded,
  ),
  TvActionDef(
    'media_fast_forward',
    'Fast forward',
    kGroupMedia,
    'Fast forward the current media.',
    Icons.fast_forward_rounded,
  ),
  // ── Apps ──────────────────────────────────────────────────────────────────
  TvActionDef(
    'launch_app',
    'Open an app',
    kGroupApps,
    'Launch an installed TV or launcher app.',
    Icons.apps_rounded,
    needsApp: true,
  ),
  TvActionDef(
    'open_settings',
    'TV settings',
    kGroupApps,
    'Open the system settings screen.',
    Icons.settings_rounded,
  ),
  // ── System ────────────────────────────────────────────────────────────────
  TvActionDef(
    'screenshot',
    'Take screenshot',
    kGroupSystem,
    'Save a screenshot (Android 9 and newer).',
    Icons.photo_camera_rounded,
  ),
  TvActionDef(
    'sleep_device',
    'Sleep / Wake',
    kGroupSystem,
    'Put the screen to sleep, or wake it when the screen is off. '
        'Exact behaviour varies by TV.',
    Icons.power_settings_new_rounded,
  ),
  TvActionDef(
    'show_message',
    'Show a message',
    kGroupSystem,
    'Show a short on-screen message.',
    Icons.chat_bubble_outline_rounded,
    needsMessage: true,
  ),
  // ── Other ─────────────────────────────────────────────────────────────────
  TvActionDef(
    'do_nothing',
    'Do nothing',
    kGroupOther,
    'Block the button without running anything.',
    Icons.block_rounded,
  ),
];

final Map<String, TvActionDef> _actionsById = {
  for (final action in kTvActions) action.id: action,
};

TvActionDef? tvActionById(String? id) {
  if (id == null || id.isEmpty) return null;
  return _actionsById[id];
}

String tvActionLabel(String? id) {
  if (id == null || id.isEmpty) return 'Choose an action';
  return _actionsById[id]?.label ?? id;
}

IconData tvActionIcon(String? id) {
  return _actionsById[id]?.icon ?? Icons.bolt_rounded;
}

/// Short second line used on mapping cards.
String tvActionSummary(TvMapping mapping) {
  final def = tvActionById(mapping.action);
  if (def == null) return mapping.action;
  if (def.needsApp) {
    return mapping.paramLabel ?? mapping.param ?? 'Choose an app';
  }
  if (def.needsMessage) {
    return mapping.param == null ? 'No message set' : '“${mapping.param}”';
  }
  return def.group;
}

// ── Remote buttons (manual fallback list; capture supports any key code) ────
@immutable
class TvRemoteKey {
  final int keyCode;
  final String label;

  const TvRemoteKey(this.keyCode, this.label);
}

const int kKeyCodeDpadUp = 19;
const int kKeyCodeDpadDown = 20;
const int kKeyCodeDpadLeft = 21;
const int kKeyCodeDpadRight = 22;
const int kKeyCodeDpadCenter = 23;
const int kKeyCodeBack = 4;
const int kKeyCodeHome = 3;
const int kKeyCodeMenu = 82;
const int kKeyCodeGuide = 172;

const List<TvRemoteKey> kTvRemoteKeys = [
  // D-pad and core navigation
  TvRemoteKey(kKeyCodeDpadUp, 'D-pad Up'),
  TvRemoteKey(kKeyCodeDpadDown, 'D-pad Down'),
  TvRemoteKey(kKeyCodeDpadLeft, 'D-pad Left'),
  TvRemoteKey(kKeyCodeDpadRight, 'D-pad Right'),
  TvRemoteKey(kKeyCodeDpadCenter, 'OK / Select'),
  TvRemoteKey(kKeyCodeBack, 'Back'),
  TvRemoteKey(kKeyCodeHome, 'Home'),
  TvRemoteKey(kKeyCodeMenu, 'Menu'),
  TvRemoteKey(84, 'Search'),
  TvRemoteKey(219, 'Assist'),
  // TV-specific buttons
  TvRemoteKey(165, 'Info'),
  TvRemoteKey(kKeyCodeGuide, 'Guide'),
  TvRemoteKey(178, 'TV Input'),
  TvRemoteKey(176, 'Settings'),
  TvRemoteKey(177, 'TV Power'),
  TvRemoteKey(26, 'Power'),
  TvRemoteKey(223, 'Sleep'),
  TvRemoteKey(224, 'Wake Up'),
  TvRemoteKey(173, 'DVR'),
  TvRemoteKey(174, 'Bookmark'),
  TvRemoteKey(175, 'Captions'),
  TvRemoteKey(284, 'All Apps'),
  // Volume and channel
  TvRemoteKey(24, 'Volume Up'),
  TvRemoteKey(25, 'Volume Down'),
  TvRemoteKey(164, 'Mute'),
  TvRemoteKey(166, 'Channel Up'),
  TvRemoteKey(167, 'Channel Down'),
  // Media transport
  TvRemoteKey(85, 'Play / Pause'),
  TvRemoteKey(126, 'Play'),
  TvRemoteKey(127, 'Pause'),
  TvRemoteKey(86, 'Stop'),
  TvRemoteKey(87, 'Next'),
  TvRemoteKey(88, 'Previous'),
  TvRemoteKey(89, 'Rewind'),
  TvRemoteKey(90, 'Fast Forward'),
  // Colour buttons
  TvRemoteKey(183, 'Red'),
  TvRemoteKey(184, 'Green'),
  TvRemoteKey(185, 'Yellow'),
  TvRemoteKey(186, 'Blue'),
];

String tvKeyLabel(int keyCode) {
  for (final key in kTvRemoteKeys) {
    if (key.keyCode == keyCode) return key.label;
  }
  return 'Key $keyCode';
}

IconData tvKeyIcon(int keyCode) {
  switch (keyCode) {
    case kKeyCodeDpadUp:
      return Icons.keyboard_arrow_up_rounded;
    case kKeyCodeDpadDown:
      return Icons.keyboard_arrow_down_rounded;
    case kKeyCodeDpadLeft:
      return Icons.keyboard_arrow_left_rounded;
    case kKeyCodeDpadRight:
      return Icons.keyboard_arrow_right_rounded;
    case kKeyCodeDpadCenter:
      return Icons.radio_button_checked_rounded;
    case kKeyCodeBack:
      return Icons.arrow_back_rounded;
    case kKeyCodeHome:
      return Icons.home_rounded;
    case kKeyCodeMenu:
      return Icons.menu_rounded;
    case kKeyCodeGuide:
      return Icons.live_tv_rounded;
    case 24:
      return Icons.volume_up_rounded;
    case 25:
      return Icons.volume_down_rounded;
    case 164:
      return Icons.volume_off_rounded;
    case 85:
    case 126:
    case 127:
      return Icons.play_arrow_rounded;
    case 86:
      return Icons.stop_rounded;
    case 87:
    case 90:
      return Icons.fast_forward_rounded;
    case 88:
    case 89:
      return Icons.fast_rewind_rounded;
    case 166:
      return Icons.keyboard_arrow_up_rounded;
    case 167:
      return Icons.keyboard_arrow_down_rounded;
    case 26:
    case 177:
    case 223:
    case 224:
      return Icons.power_settings_new_rounded;
    case 176:
      return Icons.settings_rounded;
    case 178:
      return Icons.input_rounded;
    case 84:
      return Icons.search_rounded;
    case 165:
      return Icons.info_outline_rounded;
    default:
      return Icons.settings_remote_rounded;
  }
}
