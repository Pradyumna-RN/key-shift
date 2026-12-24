import 'package:flutter/material.dart';

/// Action definitions mirroring ActionCatalog.kt — every permission-free
/// (🟢) action from Key Mapper's list, grouped by category.
class ActionDef {
  final String id;
  final String label;
  final String group;
  final String? paramHint;

  const ActionDef(this.id, this.label, this.group, {this.paramHint});
}

const String kGroupApps = 'Apps';
const String kGroupNavigation = 'Navigation';
const String kGroupFlashlight = 'Flashlight';
const String kGroupVolume = 'Volume';
const String kGroupDisplay = 'Display';
const String kGroupMedia = 'Media';
const String kGroupInterface = 'Interface';
const String kGroupKeyboard = 'Keyboard';
const String kGroupPhone = 'Phone';
const String kGroupNotifications = 'Notifications';
const String kGroupSpecial = 'Special';
const String kGroupVariables = 'Variables';

const List<String> kActionGroups = [
  kGroupApps,
  kGroupNavigation,
  kGroupFlashlight,
  kGroupVolume,
  kGroupDisplay,
  kGroupMedia,
  kGroupInterface,
  kGroupKeyboard,
  kGroupPhone,
  kGroupNotifications,
  kGroupSpecial,
  kGroupVariables,
];

const List<ActionDef> kActionCatalog = [
  // Apps
  ActionDef('open_app', 'Open KeyShift', kGroupApps),
  ActionDef('launch_app', 'Launch app', kGroupApps),
  ActionDef('launch_app_shortcut', 'Launch app shortcut', kGroupApps,
      paramHint: 'Activity class (optional)'),
  ActionDef('open_url', 'Open URL', kGroupApps, paramHint: 'https://...'),
  ActionDef('send_intent', 'Send intent', kGroupApps,
      paramHint: 'android.intent.action...'),
  ActionDef('launch_voice_assistant', 'Voice assistant', kGroupApps),
  ActionDef('launch_device_assistant', 'Device assistant', kGroupApps),
  ActionDef('open_camera', 'Open camera', kGroupApps),
  ActionDef('open_settings', 'Open settings', kGroupApps),

  // Navigation
  ActionDef('expand_notifications', 'Expand notification drawer', kGroupNavigation),
  ActionDef('toggle_notifications', 'Toggle notification drawer', kGroupNavigation),
  ActionDef('expand_quick_settings', 'Expand quick settings', kGroupNavigation),
  ActionDef('toggle_quick_settings', 'Toggle quick settings drawer', kGroupNavigation),
  ActionDef('go_back', 'Go back', kGroupNavigation),
  ActionDef('go_home', 'Go home', kGroupNavigation),
  ActionDef('open_recents', 'Open recents', kGroupNavigation),
  ActionDef('go_last_app', 'Go to last app', kGroupNavigation),

  // Flashlight
  ActionDef('flashlight_toggle', 'Toggle flashlight', kGroupFlashlight),
  ActionDef('flashlight_on', 'Enable flashlight', kGroupFlashlight),
  ActionDef('flashlight_off', 'Disable flashlight', kGroupFlashlight),
  ActionDef('flashlight_brightness', 'Change flashlight brightness', kGroupFlashlight),

  // Volume
  ActionDef('volume_up', 'Volume up', kGroupVolume),
  ActionDef('volume_down', 'Volume down', kGroupVolume),
  ActionDef('show_volume_dialog', 'Show volume dialog', kGroupVolume),
  ActionDef('increase_stream', 'Increase stream', kGroupVolume),
  ActionDef('decrease_stream', 'Decrease stream', kGroupVolume),
  ActionDef('cycle_ringer', 'Cycle ringer modes (Normal, Vibrate, Silent)', kGroupVolume),
  ActionDef('change_ringer', 'Change ringer mode', kGroupVolume,
      paramHint: 'ring / vibrate / silent'),
  ActionDef('cycle_ringer_normal_vibrate', 'Cycle ringer modes (Normal, Vibrate)', kGroupVolume),
  ActionDef('ringer_vibrate', 'Vibrate', kGroupVolume),
  ActionDef('ringer_ring', 'Ring', kGroupVolume),
  ActionDef('ringer_silent', 'Silent', kGroupVolume),
  ActionDef('unmute_volume', 'Unmute volume', kGroupVolume),
  ActionDef('mute_volume', 'Mute volume', kGroupVolume),
  ActionDef('toggle_mute', 'Toggle mute', kGroupVolume),
  ActionDef('mute_mic', 'Mute microphone', kGroupVolume),
  ActionDef('unmute_mic', 'Unmute microphone', kGroupVolume),
  ActionDef('toggle_mute_mic', 'Toggle mute microphone', kGroupVolume),

  // Display
  ActionDef('screenshot', 'Screenshot', kGroupDisplay),
  ActionDef('circle_to_search', 'Circle to Search', kGroupDisplay),

  // Media
  ActionDef('play_sound', 'Play sound', kGroupMedia),
  ActionDef('media_pause', 'Pause media playback', kGroupMedia),
  ActionDef('media_pause_app', 'Pause media playback for an app', kGroupMedia),
  ActionDef('media_resume', 'Resume media playback', kGroupMedia),
  ActionDef('media_resume_app', 'Resume media playback for an app', kGroupMedia),
  ActionDef('media_play_pause', 'Play/Pause media playback', kGroupMedia),
  ActionDef('media_play_pause_app', 'Play/Pause media playback for an app', kGroupMedia),
  ActionDef('media_next', 'Next track', kGroupMedia),
  ActionDef('media_next_app', 'Next track for an app', kGroupMedia),
  ActionDef('media_previous', 'Previous track', kGroupMedia),
  ActionDef('media_previous_app', 'Previous track for an app', kGroupMedia),
  ActionDef('media_fast_forward', 'Fast forward', kGroupMedia),
  ActionDef('media_fast_forward_app', 'Fast forward for an app', kGroupMedia),
  ActionDef('media_rewind', 'Rewind', kGroupMedia),
  ActionDef('media_rewind_app', 'Rewind for an app', kGroupMedia),
  ActionDef('media_stop', 'Stop media', kGroupMedia),
  ActionDef('media_stop_app', 'Stop media for an app', kGroupMedia),
  ActionDef('media_step_forward', 'Step media forward', kGroupMedia),
  ActionDef('media_step_forward_app', 'Step media forward for an app', kGroupMedia),
  ActionDef('media_step_backward', 'Step media backward', kGroupMedia),
  ActionDef('media_step_backward_app', 'Step media backward for an app', kGroupMedia),

  // Interface
  ActionDef('lock_device', 'Lock device', kGroupInterface),
  ActionDef('sleep_wake', 'Sleep/wake device', kGroupInterface),
  ActionDef('secure_lock', 'Secure lock device', kGroupInterface),

  // Keyboard
  ActionDef('cut', 'Cut', kGroupKeyboard),
  ActionDef('copy', 'Copy', kGroupKeyboard),
  ActionDef('paste', 'Paste', kGroupKeyboard),
  ActionDef('move_cursor', 'Move cursor', kGroupKeyboard),
  ActionDef('select_word', 'Select word at cursor', kGroupKeyboard),
  ActionDef('select_all', 'Select all text', kGroupKeyboard),
  ActionDef('toggle_keyboard', 'Toggle keyboard', kGroupKeyboard),
  ActionDef('show_keyboard', 'Show keyboard', kGroupKeyboard),
  ActionDef('hide_keyboard', 'Hide keyboard', kGroupKeyboard),
  ActionDef('keyboard_enter', 'Keyboard enter/send', kGroupKeyboard),
  ActionDef('switch_keyboard', 'Switch keyboard', kGroupKeyboard),
  ActionDef('cycle_keyboard_language', 'Cycle keyboard language', kGroupKeyboard),
  ActionDef('cycle_keyboards', 'Cycle through keyboards', kGroupKeyboard),

  // Phone
  ActionDef('start_call', 'Start phone call', kGroupPhone, paramHint: 'Phone number'),
  ActionDef('compose_sms', 'Compose SMS', kGroupPhone, paramHint: 'Phone number'),

  // Notifications
  ActionDef('show_message', 'Show on-screen message', kGroupNotifications,
      paramHint: 'Message text'),
  ActionDef('vibrate', 'Vibrate', kGroupNotifications),

  // Special
  ActionDef('do_nothing', 'Do nothing', kGroupSpecial),

  // Variables
  ActionDef('set_variable', 'Set variable', kGroupVariables, paramHint: 'name=value'),
  ActionDef('modify_variable', 'Modify variable', kGroupVariables, paramHint: 'name=+1'),
];

ActionDef? findActionDef(String id) {
  for (final a in kActionCatalog) {
    if (a.id == id) return a;
  }
  return null;
}

/// Icon shown next to an action on the home list, in the action picker and
/// in the editor (v2 mockup style: thin line icons).
IconData actionIconFor(String id) => switch (id) {
      'open_app' => Icons.bolt_rounded,
      'launch_app' || 'launch_app_shortcut' => Icons.north_east_rounded,
      'open_url' => Icons.language_rounded,
      'send_intent' => Icons.send_outlined,
      'launch_voice_assistant' ||
      'launch_device_assistant' =>
        Icons.mic_none_rounded,
      'open_camera' => Icons.photo_camera_outlined,
      'open_settings' => Icons.tune_rounded,
      'expand_notifications' ||
      'toggle_notifications' =>
        Icons.notifications_none_rounded,
      'expand_quick_settings' ||
      'toggle_quick_settings' =>
        Icons.tune_rounded,
      'go_back' => Icons.arrow_back_rounded,
      'go_home' => Icons.home_outlined,
      'open_recents' => Icons.view_agenda_outlined,
      'go_last_app' => Icons.swap_horiz_rounded,
      'flashlight_toggle' ||
      'flashlight_on' ||
      'flashlight_off' ||
      'flashlight_brightness' =>
        Icons.bolt_rounded,
      'volume_up' || 'increase_stream' => Icons.volume_up_rounded,
      'volume_down' || 'decrease_stream' => Icons.volume_down_rounded,
      'show_volume_dialog' => Icons.volume_up_outlined,
      'cycle_ringer' ||
      'cycle_ringer_normal_vibrate' ||
      'change_ringer' ||
      'ringer_ring' =>
        Icons.music_note_rounded,
      'ringer_vibrate' => Icons.vibration_rounded,
      'ringer_silent' => Icons.volume_off_rounded,
      'unmute_volume' || 'mute_volume' || 'toggle_mute' => Icons.volume_off_rounded,
      'mute_mic' || 'unmute_mic' || 'toggle_mute_mic' => Icons.mic_off_outlined,
      'screenshot' => Icons.crop_free_rounded,
      'circle_to_search' => Icons.search_rounded,
      'play_sound' => Icons.play_circle_outline_rounded,
      'media_pause' || 'media_pause_app' => Icons.pause_rounded,
      'media_resume' || 'media_resume_app' => Icons.play_arrow_rounded,
      'media_play_pause' || 'media_play_pause_app' => Icons.play_arrow_rounded,
      'media_next' || 'media_next_app' || 'media_step_forward' || 'media_step_forward_app' =>
        Icons.skip_next_rounded,
      'media_previous' ||
      'media_previous_app' ||
      'media_step_backward' ||
      'media_step_backward_app' =>
        Icons.skip_previous_rounded,
      'media_fast_forward' || 'media_fast_forward_app' => Icons.fast_forward_rounded,
      'media_rewind' || 'media_rewind_app' => Icons.fast_rewind_rounded,
      'media_stop' || 'media_stop_app' => Icons.stop_rounded,
      'lock_device' || 'secure_lock' => Icons.lock_outline_rounded,
      'sleep_wake' => Icons.power_settings_new_rounded,
      'cut' => Icons.content_cut_rounded,
      'copy' => Icons.content_copy_rounded,
      'paste' => Icons.content_paste_rounded,
      'move_cursor' => Icons.open_with_rounded,
      'select_word' || 'select_all' => Icons.text_fields_rounded,
      'toggle_keyboard' ||
      'show_keyboard' ||
      'hide_keyboard' ||
      'keyboard_enter' ||
      'switch_keyboard' ||
      'cycle_keyboard_language' ||
      'cycle_keyboards' =>
        Icons.keyboard_alt_outlined,
      'start_call' => Icons.call_outlined,
      'compose_sms' => Icons.sms_outlined,
      'show_message' => Icons.chat_bubble_outline_rounded,
      'vibrate' => Icons.vibration_rounded,
      'do_nothing' => Icons.block_rounded,
      'set_variable' => Icons.data_object_rounded,
      'modify_variable' => Icons.code_rounded,
      _ => Icons.bolt_rounded,
    };
