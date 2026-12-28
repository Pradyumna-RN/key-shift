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
const String kGroupAssistant = 'Assistant';
const String kGroupSwipes = 'Swipes';
const String kGroupSystem = 'System';
const String kGroupFeatures = 'Features';
const String kGroupAfr = 'AFR';
const String kGroupNightMode = 'Night mode';
const String kGroupOther = 'Other';

const List<String> kTvActionGroups = [
  kGroupNavigation,
  kGroupVolume,
  kGroupMedia,
  kGroupApps,
  kGroupAssistant,
  kGroupSwipes,
  kGroupSystem,
  kGroupFeatures,
  kGroupAfr,
  kGroupNightMode,
  kGroupOther,
];

const List<TvActionDef> kTvActions = [
  // ── Navigation ────────────────────────────────────────────────────────────
  TvActionDef('go_back', 'Back', kGroupNavigation, 'Go back one screen.', Icons.arrow_back_rounded),
  TvActionDef('go_home', 'Home', kGroupNavigation, 'Go to the TV home screen.', Icons.home_rounded),
  TvActionDef('open_recents', 'Recent apps', kGroupNavigation, 'Show the recent apps switcher.', Icons.history_rounded),
  TvActionDef('previous_app', 'Previous app', kGroupNavigation, 'Switch to the previously used app.', Icons.swap_horiz_rounded),

  // ── Volume ────────────────────────────────────────────────────────────────
  TvActionDef('volume_up', 'Volume up', kGroupVolume, 'Raise the media volume.', Icons.volume_up_rounded),
  TvActionDef('volume_down', 'Volume down', kGroupVolume, 'Lower the media volume.', Icons.volume_down_rounded),
  TvActionDef('toggle_mute', 'Mute / unmute', kGroupVolume, 'Toggle mute for the current audio output.', Icons.volume_off_rounded),

  // ── Media ─────────────────────────────────────────────────────────────────
  TvActionDef('media_play_pause', 'Play / Pause', kGroupMedia, 'Toggle playback in the active media app.', Icons.play_circle_outline_rounded),
  TvActionDef('media_play', 'Play', kGroupMedia, 'Start or resume playback.', Icons.play_arrow_rounded),
  TvActionDef('media_pause', 'Pause', kGroupMedia, 'Pause playback.', Icons.pause_rounded),
  TvActionDef('media_stop', 'Stop', kGroupMedia, 'Stop playback.', Icons.stop_rounded),
  TvActionDef('media_next', 'Next', kGroupMedia, 'Skip to the next track or video.', Icons.skip_next_rounded),
  TvActionDef('media_previous', 'Previous', kGroupMedia, 'Go back to the previous track or video.', Icons.skip_previous_rounded),
  TvActionDef('media_rewind', 'Fast rewind', kGroupMedia, 'Rewind the current media.', Icons.fast_rewind_rounded),
  TvActionDef('media_fast_forward', 'Fast forward', kGroupMedia, 'Fast forward the current media.', Icons.fast_forward_rounded),

  // ── Apps ──────────────────────────────────────────────────────────────────
  TvActionDef('launch_app', 'Open an app', kGroupApps, 'Launch an installed TV or launcher app.', Icons.apps_rounded, needsApp: true),
  TvActionDef('open_settings', 'TV settings', kGroupApps, 'Open the system settings screen.', Icons.settings_rounded),

  // ── Assistant ─────────────────────────────────────────────────────────────
  TvActionDef('open_assistant_voice', 'Open assistant (voice interaction)', kGroupAssistant, 'Open voice assistant.', Icons.mic_rounded),
  TvActionDef('open_assistant_keyboard', 'Open assistant (keyboard interaction)', kGroupAssistant, 'Open assistant with keyboard input.', Icons.keyboard_rounded),

  // ── Swipes / gestures ─────────────────────────────────────────────────────
  TvActionDef('swipe_up', 'Swipe Up', kGroupSwipes, 'Dispatch a swipe up gesture.', Icons.swipe_up_rounded),
  TvActionDef('swipe_right', 'Swipe Right', kGroupSwipes, 'Dispatch a swipe right gesture.', Icons.swipe_right_rounded),
  TvActionDef('swipe_down', 'Swipe Down', kGroupSwipes, 'Dispatch a swipe down gesture.', Icons.swipe_down_rounded),
  TvActionDef('swipe_left', 'Swipe Left', kGroupSwipes, 'Dispatch a swipe left gesture.', Icons.swipe_left_rounded),

  // ── System ────────────────────────────────────────────────────────────────
  TvActionDef('screenshot', 'Take screenshot', kGroupSystem, 'Save a screenshot (Android 9 and newer).', Icons.photo_camera_rounded),
  TvActionDef('sleep_device', 'Go to sleep', kGroupSystem, 'Put the screen to sleep, or wake it when the screen is off.', Icons.power_settings_new_rounded),
  TvActionDef('change_screen_orientation', 'Change screen orientation', kGroupSystem, 'Toggle/cycle screen orientation (best effort).', Icons.screen_rotation_rounded),
  TvActionDef('start_screensaver', 'Start screensaver', kGroupSystem, 'Start the system screensaver / daydream.', Icons.wallpaper_rounded),
  TvActionDef('reboot', 'Reboot', kGroupSystem, 'Reboot the device (requires root or privileged access).', Icons.restart_alt_rounded),
  TvActionDef('power_off', 'Power off', kGroupSystem, 'Power off the device (best effort; may require root).', Icons.power_off_rounded),
  TvActionDef('open_adb_settings', 'ADB settings', kGroupSystem, 'Open developer/ADB related settings.', Icons.developer_mode_rounded),
  TvActionDef('screen_on_off_toggle', 'Screen on/off toggle', kGroupSystem, 'Toggle screen on/off (sleep/wake).', Icons.tv_rounded),

  // ── Features ──────────────────────────────────────────────────────────────
  TvActionDef('media_control_panel', 'Media control panel', kGroupFeatures, 'Open the media control panel / notifications shade.', Icons.queue_music_rounded),
  TvActionDef('media_control_panel_2', 'Media control panel 2', kGroupFeatures, 'Open media control panel (alternate).', Icons.library_music_rounded),
  TvActionDef('cursor_mode', 'Cursor', kGroupFeatures, 'Toggle cursor/mouse pointer mode (best effort).', Icons.mouse_rounded),
  TvActionDef('bluetooth_manager', 'Bluetooth manager', kGroupFeatures, 'Open Bluetooth settings/manager.', Icons.bluetooth_rounded),
  TvActionDef('sleep_timer', 'Sleep timer', kGroupFeatures, 'Open sleep timer / sleep settings.', Icons.timer_rounded),
  TvActionDef('screen_recorder', 'Screen recorder', kGroupFeatures, 'Start screen recorder (best effort).', Icons.fiber_manual_record_rounded),
  TvActionDef('dock_apps', 'Dock with applications', kGroupFeatures, 'Open the app dock / all apps.', Icons.dock_rounded),
  TvActionDef('dialpad', 'Dialpad', kGroupFeatures, 'Open dialpad (if available).', Icons.dialpad_rounded),
  TvActionDef('clock_weather_widget', 'Clock/weather widget', kGroupFeatures, 'Open clock or weather widget/app.', Icons.access_time_rounded),
  TvActionDef('clean_all_apps_cache', '[ADB] Clean all apps cache', kGroupFeatures, 'Clean all apps cache (best effort; may require ADB/root).', Icons.cleaning_services_rounded),
  TvActionDef('toggle_system_info_overlay', 'Toggle system info overlay', kGroupFeatures, 'Toggle system info overlay (best effort).', Icons.info_outline_rounded),
  TvActionDef('close_any_menu', 'Close any menu', kGroupFeatures, 'Close open menus/dialogs (sends back/home as needed).', Icons.close_fullscreen_rounded),
  TvActionDef('volume_buttons_fix', 'Volume buttons fix', kGroupFeatures, 'Apply volume buttons fix (best effort toggle).', Icons.build_circle_outlined),
  TvActionDef('restart_adb_service', 'Restart ADB service', kGroupFeatures, 'Restart ADB service (best effort; may require root).', Icons.adb_rounded),
  TvActionDef('stop_all_recent_apps', 'Stop all recent apps', kGroupFeatures, 'Stop all recent apps (best effort).', Icons.clear_all_rounded),
  TvActionDef('restart_app', 'Restart app', kGroupFeatures, 'Restart the current foreground app (best effort).', Icons.refresh_rounded),
  TvActionDef('force_stop_foreground_app', 'Force stop foreground app', kGroupFeatures, 'Force stop the foreground app (best effort).', Icons.cancel_presentation_rounded),

  // ── AFR / Display ─────────────────────────────────────────────────────────
  TvActionDef('one_click_afr', 'One click AFR', kGroupAfr, 'Trigger one-click AFR (best effort).', Icons.autorenew_rounded),
  TvActionDef('framerate_panel', 'Framerate panel', kGroupAfr, 'Open framerate panel (best effort).', Icons.speed_rounded),
  TvActionDef('return_default_display_mode', 'Return to default display mode', kGroupAfr, 'Return to default display mode (best effort).', Icons.display_settings_rounded),
  TvActionDef('display_modes_menu', 'Display modes menu', kGroupAfr, 'Open display modes menu (best effort).', Icons.monitor_rounded),

  // ── Night mode ────────────────────────────────────────────────────────────
  TvActionDef('night_mode', 'Night mode', kGroupNightMode, 'Toggle night mode (best effort).', Icons.nightlight_round),
  TvActionDef('night_mode_on_off', 'Night mode on/off', kGroupNightMode, 'Toggle night mode on or off.', Icons.dark_mode_rounded),
  TvActionDef('night_mode_dialog', 'Night mode dialog', kGroupNightMode, 'Open night mode dialog/settings.', Icons.bedtime_rounded),
  TvActionDef('make_screen_black', 'Make the screen black', kGroupNightMode, 'Blank the screen without switching apps; press any button to restore.', Icons.dark_mode_outlined),

  // ── Messages / misc ───────────────────────────────────────────────────────
  TvActionDef('show_message', 'Show a message', kGroupOther, 'Show a short on-screen message.', Icons.chat_bubble_outline_rounded, needsMessage: true),
  TvActionDef('do_nothing', 'Do nothing', kGroupOther, 'Block the button without running anything.', Icons.block_rounded),
];

/// Sentinel action for keeping a button's original (passthrough) behaviour.
/// Never stored in a TvMapping — selecting it clears the action slot instead.
const String kActionNormal = 'normal';

const TvActionDef kTvActionNormal = TvActionDef(
  kActionNormal,
  'Normal (default)',
  'Default',
  'Keep the button’s original TV behaviour. No remapping for this press type.',
  Icons.remove_circle_outlined,
);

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
