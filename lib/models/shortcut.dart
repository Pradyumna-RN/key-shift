import 'dart:convert';

import 'action_catalog.dart';

// ── Gesture modes (must match ShortcutModes.kt) ──────────────────────────────
const String kModeSinglePress = 'single_press';
const String kModeSingleLong = 'single_long';
const String kModeShortTogether = 'short_together';
const String kModeLongTogether = 'long_together';
const String kModeInSequence = 'in_sequence';

const List<String> kAllModes = [
  kModeSinglePress,
  kModeSingleLong,
  kModeShortTogether,
  kModeLongTogether,
  kModeInSequence,
];

// ── Actions (must match ShortcutActions.kt) ──────────────────────────────────
const String kActionOpenApp = 'open_app';
const String kActionLaunchApp = 'launch_app';
const String kActionScreenshot = 'screenshot';
const String kActionVibrate = 'ringer_vibrate';
const String kActionSilent = 'ringer_silent';
const String kActionRing = 'ringer_ring';
const String kActionCycleRinger = 'cycle_ringer';
const String kActionChangeRinger = 'change_ringer';
const String kActionCircleToSearch = 'circle_to_search';

// ── Keys (must match TriggerKeys.kt) ─────────────────────────────────────────
const String kKeyPower = 'POWER';
const String kKeyVolUp = 'VOLUME_UP';
const String kKeyVolDown = 'VOLUME_DOWN';

// Buttons available on connected input devices (gamepads, keyboards,
// mice, TV remotes). They surface as key events with these keycodes.
const String kKeyButtonA = 'BUTTON_A';
const String kKeyButtonB = 'BUTTON_B';
const String kKeyButtonX = 'BUTTON_X';
const String kKeyButtonY = 'BUTTON_Y';
const String kKeyDpadUp = 'DPAD_UP';
const String kKeyDpadDown = 'DPAD_DOWN';
const String kKeyDpadLeft = 'DPAD_LEFT';
const String kKeyDpadRight = 'DPAD_RIGHT';
const String kKeyBack = 'BACK';
const String kKeyHome = 'HOME';
const String kKeyMenu = 'MENU';
const String kKeySearch = 'SEARCH';
const String kKeyMediaPlay = 'MEDIA_PLAY';
const String kKeyMediaPlayPause = 'MEDIA_PLAY_PAUSE';
const String kKeyMediaPause = 'MEDIA_PAUSE';
const String kKeyMediaStop = 'MEDIA_STOP';
const String kKeyMediaNext = 'MEDIA_NEXT';
const String kKeyMediaPrevious = 'MEDIA_PREVIOUS';
const String kKeyMediaFastForward = 'MEDIA_FAST_FORWARD';
const String kKeyMediaRewind = 'MEDIA_REWIND';

const List<String> kAllKeys = [
  kKeyVolUp,
  kKeyVolDown,
  kKeyPower,
  kKeyButtonA,
  kKeyButtonB,
  kKeyButtonX,
  kKeyButtonY,
  kKeyDpadUp,
  kKeyDpadDown,
  kKeyDpadLeft,
  kKeyDpadRight,
  kKeyBack,
  kKeyHome,
  kKeyMenu,
  kKeySearch,
  kKeyMediaPlay,
  kKeyMediaPlayPause,
  kKeyMediaPause,
  kKeyMediaStop,
  kKeyMediaNext,
  kKeyMediaPrevious,
  kKeyMediaFastForward,
  kKeyMediaRewind,
];

/// Any button from a connected device is valid: either one of the fixed
/// [kAllKeys] names, or a dynamically recorded `KEY_*` keycode name.
bool isValidKey(String key) =>
    kAllKeys.contains(key) || key.startsWith('KEY_');

String keyLabel(String key) => switch (key) {
      kKeyPower => 'Power',
      kKeyVolUp => 'Vol Up',
      kKeyVolDown => 'Vol Down',
      kKeyButtonA => 'Btn A',
      kKeyButtonB => 'Btn B',
      kKeyButtonX => 'Btn X',
      kKeyButtonY => 'Btn Y',
      kKeyDpadUp => 'D-pad Up',
      kKeyDpadDown => 'D-pad Down',
      kKeyDpadLeft => 'D-pad Left',
      kKeyDpadRight => 'D-pad Right',
      kKeyBack => 'Back',
      kKeyHome => 'Home',
      kKeyMenu => 'Menu',
      kKeySearch => 'Search',
      kKeyMediaPlay => 'Media Play',
      kKeyMediaPlayPause => 'Media Play/Pause',
      kKeyMediaPause => 'Media Pause',
      kKeyMediaStop => 'Media Stop',
      kKeyMediaNext => 'Media Next',
      kKeyMediaPrevious => 'Media Previous',
      kKeyMediaFastForward => 'Media Fast Forward',
      kKeyMediaRewind => 'Media Rewind',
      _ => key.startsWith('KEY_')
          ? key.substring(4).replaceAll('_', ' ')
          : key,
    };

/// Compact label used on key chips in the v2 UI.
String keyChipLabel(String key) => switch (key) {
      kKeyPower => 'Power',
      kKeyVolUp => 'Vol +',
      kKeyVolDown => 'Vol −',
      _ => keyLabel(key),
    };

class Shortcut {
  final String id;
  final String name;
  final String mode;
  final List<String> keys;
  final String action;
  final String? packageName;
  final bool enabled;
  final String? param;

  const Shortcut({
    required this.id,
    required this.name,
    required this.mode,
    required this.keys,
    required this.action,
    this.packageName,
    this.enabled = true,
    this.param,
  });

  Shortcut copyWith({
    String? id,
    String? name,
    String? mode,
    List<String>? keys,
    String? action,
    String? packageName,
    bool? enabled,
    String? param,
  }) =>
      Shortcut(
        id: id ?? this.id,
        name: name ?? this.name,
        mode: mode ?? this.mode,
        keys: keys ?? this.keys,
        action: action ?? this.action,
        packageName: packageName ?? this.packageName,
        enabled: enabled ?? this.enabled,
        param: param ?? this.param,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mode': mode,
        'keys': keys,
        'action': action,
        if (packageName != null && packageName!.isNotEmpty)
          'packageName': packageName,
        'enabled': enabled,
        if (param != null && param!.isNotEmpty) 'param': param,
      };

  factory Shortcut.fromJson(Map<String, dynamic> json) => Shortcut(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        mode: json['mode']?.toString() ?? kModeSinglePress,
        keys: (json['keys'] as List<dynamic>? ?? []).cast<String>(),
        action: json['action']?.toString() ?? kActionOpenApp,
        packageName: json['packageName']?.toString(),
        enabled: json['enabled'] != false,
        param: json['param']?.toString(),
      );

  /// Human-readable sequence, e.g. "Long Power", "Short Vol Up + Power".
  String get sequenceLabel {
    final names = keys.map(keyLabel).toList();
    if (names.isEmpty) return 'No buttons';
    return switch (mode) {
      kModeSingleLong => 'Long ${names.join(' + ')}',
      kModeShortTogether => 'Short ${names.join(' + ')}',
      kModeLongTogether => 'Long ${names.join(' + ')}',
      kModeInSequence => names.join(' → '),
      _ => 'Short ${names.join(' + ')}',
    };
  }

  /// Title shown on the home screen card.
  String get actionSummary => switch (action) {
        kActionLaunchApp => 'Open app',
        kActionOpenApp => 'Open KeyShift',
        kActionScreenshot => 'Take screenshot',
        kActionCycleRinger => 'Cycle ringer modes',
        kActionVibrate => 'Vibrate',
        kActionRing => 'Ring',
        kActionSilent => 'Silent',
        'flashlight_toggle' ||
        'flashlight_on' ||
        'flashlight_off' ||
        'flashlight_brightness' =>
          'Flashlight',
        _ => findActionDef(action)?.label ?? action,
      };

  bool get usesPower => keys.contains(kKeyPower);
  bool get usesVolume =>
      keys.contains(kKeyVolUp) || keys.contains(kKeyVolDown);
}

class ShortcutCollection {
  final List<Shortcut> shortcuts;

  const ShortcutCollection({this.shortcuts = const []});

  factory ShortcutCollection.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['shortcuts'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Shortcut.fromJson)
          .where((s) => s.id.isNotEmpty && s.keys.isNotEmpty)
          .toList();
      return ShortcutCollection(shortcuts: list);
    } catch (_) {
      return const ShortcutCollection();
    }
  }

  String toJsonString() => jsonEncode({
        'shortcuts': shortcuts.map((s) => s.toJson()).toList(),
      });
}

/// Default demo shortcuts matching the reference mockup, installed on first
/// launch so the user immediately sees how multiple shortcuts work.
List<Shortcut> defaultShortcuts() => [
      const Shortcut(
        id: 'default_long_power',
        name: 'Long Power',
        mode: kModeSingleLong,
        keys: [kKeyPower],
        action: kActionOpenApp,
      ),
      const Shortcut(
        id: 'default_short_volup_power',
        name: 'Short Vol Up + Power',
        mode: kModeShortTogether,
        keys: [kKeyVolUp, kKeyPower],
        action: kActionScreenshot,
      ),
      const Shortcut(
        id: 'default_long_volup_voldown',
        name: 'Long Vol Up + Down',
        mode: kModeLongTogether,
        keys: [kKeyVolUp, kKeyVolDown],
        action: kActionCycleRinger,
      ),
    ];
