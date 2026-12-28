import 'dart:convert';

import 'package:flutter/foundation.dart';

// ── Triggers (must match TvTriggers.kt) ─────────────────────────────────────
const String kTriggerPress = 'press';
const String kTriggerDoublePress = 'double_press';
const String kTriggerLongPress = 'long_press';
const String kTriggerNone = 'none';

const List<String> kAllTriggers = [kTriggerPress, kTriggerDoublePress, kTriggerLongPress, kTriggerNone];

/// The three action slots available for every remote button.
const List<String> kActionTriggers = [
  kTriggerPress,
  kTriggerDoublePress,
  kTriggerLongPress,
];

String triggerLabel(String trigger) =>
    switch (trigger) {
      kTriggerLongPress => 'Long press',
      kTriggerDoublePress => 'Double press',
      kTriggerNone => 'Normal',
      _ => 'Press',
    };

/// User-facing title for an action slot (matches the grouped button editor).
String triggerActionTitle(String trigger) =>
    switch (trigger) {
      kTriggerDoublePress => 'Double press',
      kTriggerLongPress => 'Long press',
      _ => 'Single press',
    };

String triggerShortLabel(String trigger) =>
    switch (trigger) {
      kTriggerLongPress => 'Hold 0.5s',
      kTriggerDoublePress => 'Double press',
      _ => 'Press',
    };

String? _nonEmpty(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

/// A single remote-button → action mapping.
///
/// JSON keys mirror TvMapping.toJson() in TvMappingStore.kt.
@immutable
class TvMapping {
  final String id;
  final int keyCode;
  final String keyLabel;
  final String trigger;
  final String action;
  final String? param;
  final String? paramLabel;
  final bool enabled;

  const TvMapping({
    required this.id,
    required this.keyCode,
    required this.keyLabel,
    this.trigger = kTriggerPress,
    required this.action,
    this.param,
    this.paramLabel,
    this.enabled = true,
  });

  factory TvMapping.fromJson(Map<String, dynamic> json) {
    final rawKeyCode = (json['keyCode'] as num?)?.toInt() ?? -1;
    final rawLabel = _nonEmpty(json['keyLabel']);
    final rawTrigger = json['trigger']?.toString();
    return TvMapping(
      id: (json['id'] ?? '').toString(),
      keyCode: rawKeyCode,
      keyLabel:
          rawLabel ?? (rawKeyCode >= 0 ? 'Key $rawKeyCode' : 'Unknown button'),
      trigger:
          rawTrigger == kTriggerDoublePress
              ? kTriggerDoublePress
              : rawTrigger == kTriggerLongPress
              ? kTriggerLongPress
              : kTriggerPress,
      action: (json['action'] ?? '').toString(),
      param: _nonEmpty(json['param']),
      paramLabel: _nonEmpty(json['paramLabel']),
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'keyCode': keyCode,
    'keyLabel': keyLabel,
    'trigger': trigger,
    'action': action,
    if (param != null && param!.isNotEmpty) 'param': param,
    if (paramLabel != null && paramLabel!.isNotEmpty) 'paramLabel': paramLabel,
    'enabled': enabled,
  };

  TvMapping copyWith({
    String? keyLabel,
    String? trigger,
    String? action,
    String? param,
    String? paramLabel,
    bool? enabled,
  }) {
    return TvMapping(
      id: id,
      keyCode: keyCode,
      keyLabel: keyLabel ?? this.keyLabel,
      trigger: trigger ?? this.trigger,
      action: action ?? this.action,
      param: param ?? this.param,
      paramLabel: paramLabel ?? this.paramLabel,
      enabled: enabled ?? this.enabled,
    );
  }
}

/// Status snapshot returned by MainActivity.getStatus().
@immutable
class TvStatus {
  final bool accessibilityEnabled;
  final bool serviceConnected;
  final bool paused;
  final int sdkInt;
  final int lastKeyCode;
  final String lastKeyName;
  final String lastKeyTime;
  final String lastActionStatus;
  final String lastActionTime;
  final int triggerCount;
  final String recentKeys;
  final bool batteryIgnored;

  const TvStatus({
    required this.accessibilityEnabled,
    required this.serviceConnected,
    required this.paused,
    required this.sdkInt,
    required this.lastKeyCode,
    required this.lastKeyName,
    required this.lastKeyTime,
    required this.lastActionStatus,
    required this.lastActionTime,
    required this.triggerCount,
    this.recentKeys = '',
    this.batteryIgnored = true,
  });

  const TvStatus.empty()
    : accessibilityEnabled = false,
      serviceConnected = false,
      paused = false,
      sdkInt = 0,
      lastKeyCode = -1,
      lastKeyName = '',
      lastKeyTime = '',
      lastActionStatus = '',
      lastActionTime = '',
      triggerCount = 0,
      recentKeys = '',
      batteryIgnored = true;

  factory TvStatus.fromMap(Map<dynamic, dynamic> map) {
    return TvStatus(
      accessibilityEnabled: map['accessibilityEnabled'] == true,
      serviceConnected: map['serviceConnected'] == true,
      paused: map['paused'] == true,
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      lastKeyCode: (map['lastKeyCode'] as num?)?.toInt() ?? -1,
      lastKeyName: (map['lastKeyName'] ?? '').toString(),
      lastKeyTime: (map['lastKeyTime'] ?? '').toString(),
      lastActionStatus: (map['lastActionStatus'] ?? '').toString(),
      lastActionTime: (map['lastActionTime'] ?? '').toString(),
      triggerCount: (map['triggerCount'] as num?)?.toInt() ?? 0,
      recentKeys: (map['recentKeys'] ?? '').toString(),
      batteryIgnored: map['batteryIgnored'] != false,
    );
  }

  bool get isListening => accessibilityEnabled && serviceConnected && !paused;

  TvStatus copyWith({bool? paused}) {
    return TvStatus(
      accessibilityEnabled: accessibilityEnabled,
      serviceConnected: serviceConnected,
      paused: paused ?? this.paused,
      sdkInt: sdkInt,
      lastKeyCode: lastKeyCode,
      lastKeyName: lastKeyName,
      lastKeyTime: lastKeyTime,
      lastActionStatus: lastActionStatus,
      lastActionTime: lastActionTime,
      triggerCount: triggerCount,
      recentKeys: recentKeys,
      batteryIgnored: batteryIgnored,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is TvStatus &&
        other.accessibilityEnabled == accessibilityEnabled &&
        other.serviceConnected == serviceConnected &&
        other.paused == paused &&
        other.sdkInt == sdkInt &&
        other.lastKeyCode == lastKeyCode &&
        other.lastKeyName == lastKeyName &&
        other.lastKeyTime == lastKeyTime &&
        other.lastActionStatus == lastActionStatus &&
        other.lastActionTime == lastActionTime &&
        other.triggerCount == triggerCount &&
        other.recentKeys == recentKeys &&
        other.batteryIgnored == batteryIgnored;
  }

  @override
  int get hashCode => Object.hash(
    accessibilityEnabled,
    serviceConnected,
    paused,
    sdkInt,
    lastKeyCode,
    lastKeyName,
    lastKeyTime,
    lastActionStatus,
    lastActionTime,
    triggerCount,
    recentKeys,
    batteryIgnored,
  );
}

/// A remote button captured by the accessibility service for the editor.
@immutable
class TvCapturedKey {
  final int keyCode;
  final String keyLabel;

  const TvCapturedKey({required this.keyCode, required this.keyLabel});

  factory TvCapturedKey.fromMap(Map<dynamic, dynamic> map) {
    return TvCapturedKey(
      keyCode: (map['keyCode'] as num?)?.toInt() ?? -1,
      keyLabel: (map['keyLabel'] ?? '').toString(),
    );
  }
}

/// An installed, launchable TV or phone app.
class TvAppInfo {
  final String packageName;
  final String appName;
  final String iconBase64;

  Uint8List? _iconBytes;
  bool _iconDecoded = false;

  TvAppInfo({
    required this.packageName,
    required this.appName,
    required this.iconBase64,
  });

  factory TvAppInfo.fromMap(Map<dynamic, dynamic> map) {
    return TvAppInfo(
      packageName: (map['packageName'] ?? '').toString(),
      appName: (map['appName'] ?? '').toString(),
      iconBase64: (map['iconBase64'] ?? '').toString(),
    );
  }

  Uint8List? get iconBytes {
    if (!_iconDecoded) {
      _iconDecoded = true;
      try {
        _iconBytes = iconBase64.isEmpty ? null : base64Decode(iconBase64);
      } catch (_) {
        _iconBytes = null;
      }
    }
    return _iconBytes;
  }
}
