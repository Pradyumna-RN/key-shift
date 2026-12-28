import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/tv_models.dart';

/// Platform boundary used by [TvController]. Production uses
/// [MethodChannelTvApi]; widget tests swap in a fake.
abstract class TvApi {
  Future<TvStatus> getStatus();
  Future<List<TvMapping>> getMappings();
  Future<void> saveMappings(List<TvMapping> mappings);
  Future<void> setPaused(bool paused);
  Future<void> openAccessibilitySettings();
  Future<void> openBatteryOptimizationSettings();
  Future<void> setKeyCapture(bool active);
  Future<List<TvAppInfo>> getInstalledApps();
  Future<String> testAction(
    String action, {
    String? param,
    String? paramLabel,
  });
  void setCaptureListener(void Function(TvCapturedKey key)? listener);
  void dispose();
}

/// Method channel bridge to MainActivity.kt. Channel:
/// com.example.keyshift_tv/control
class MethodChannelTvApi implements TvApi {
  static const MethodChannel channel = MethodChannel(
    'com.example.keyshift_tv/control',
  );

  void Function(TvCapturedKey key)? _captureListener;

  MethodChannelTvApi() {
    channel.setMethodCallHandler(_handleMethod);
  }

  Future<dynamic> _handleMethod(MethodCall call) async {
    if (call.method == 'onKeyCaptured') {
      final args = call.arguments;
      if (args is Map) {
        final key = TvCapturedKey.fromMap(args);
        if (key.keyCode >= 0) _captureListener?.call(key);
      }
    }
    return null;
  }

  @override
  Future<TvStatus> getStatus() async {
    final raw = await channel.invokeMethod<dynamic>('getStatus');
    if (raw is Map) return TvStatus.fromMap(raw);
    return const TvStatus.empty();
  }

  @override
  Future<List<TvMapping>> getMappings() async {
    final raw = await channel.invokeMethod<dynamic>('getMappings');
    return decodeMappings(raw);
  }

  @override
  Future<void> saveMappings(List<TvMapping> mappings) async {
    final payload = jsonEncode({
      'mappings': mappings.map((m) => m.toJson()).toList(),
    });
    await channel.invokeMethod<void>('saveMappings', payload);
  }

  @override
  Future<void> setPaused(bool paused) async {
    await channel.invokeMethod<void>('setPaused', paused);
  }

  @override
  Future<void> openAccessibilitySettings() async {
    await channel.invokeMethod<void>('openAccessibilitySettings');
  }

  @override
  Future<void> openBatteryOptimizationSettings() async {
    await channel.invokeMethod<void>('openBatteryOptimizationSettings');
  }

  @override
  Future<void> setKeyCapture(bool active) async {
    await channel.invokeMethod<void>('setKeyCapture', active);
  }

  @override
  Future<List<TvAppInfo>> getInstalledApps() async {
    final raw = await channel.invokeMethod<dynamic>('getInstalledApps');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(TvAppInfo.fromMap)
        .where((app) => app.packageName.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<String> testAction(
    String action, {
    String? param,
    String? paramLabel,
  }) async {
    final raw = await channel.invokeMethod<dynamic>('testAction', {
      'action': action,
      'param': param,
      'paramLabel': paramLabel,
    });
    return raw?.toString() ?? '';
  }

  @override
  void setCaptureListener(void Function(TvCapturedKey key)? listener) {
    _captureListener = listener;
  }

  @override
  void dispose() {
    _captureListener = null;
    channel.setMethodCallHandler(null);
  }
}

/// Decodes the JSON string returned by MainActivity.getMappings().
@visibleForTesting
List<TvMapping> decodeMappings(Object? raw) {
  if (raw is! String || raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['mappings'] is! List) return const [];
    final result = <TvMapping>[];
    for (final item in decoded['mappings'] as List) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = (map['id'] ?? '').toString();
      final action = (map['action'] ?? '').toString();
      if (id.isEmpty || action.isEmpty || map['keyCode'] == null) continue;
      result.add(TvMapping.fromJson(map));
    }
    return result;
  } catch (_) {
    return const [];
  }
}

/// App-wide state for KeyShift TV. Screens listen to this controller.
class TvController extends ChangeNotifier {
  TvController(this._api) {
    _api.setCaptureListener(_handleCapturedKey);
  }

  final TvApi _api;

  List<TvMapping> _mappings = const [];
  TvStatus _status = const TvStatus.empty();
  bool _loading = true;
  bool _started = false;
  bool _disposed = false;
  String? _error;

  List<TvAppInfo> _apps = const [];
  bool _appsLoaded = false;
  Future<List<TvAppInfo>>? _appsRequest;

  /// Latest remote button captured by the accessibility service.
  final ValueNotifier<TvCapturedKey?> capturedKey =
      ValueNotifier<TvCapturedKey?>(null);

  List<TvMapping> get mappings => _mappings;
  TvStatus get status => _status;
  bool get loading => _loading;
  String? get error => _error;
  bool get paused => _status.paused;
  List<TvAppInfo> get apps => _apps;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    await load();
  }

  /// Loads mappings and status; also used by Retry after an error.
  Future<void> load() async {
    _loading = _mappings.isEmpty;
    _error = null;
    _notify();
    await Future.wait([_loadMappings(), refreshStatus()]);
    _loading = false;
    _notify();
  }

  Future<void> _loadMappings() async {
    try {
      final loaded = await _api.getMappings();
      if (_disposed) return;
      _mappings = List.unmodifiable(loaded);
      _error = null;
    } catch (e) {
      if (_disposed) return;
      _error = 'Could not load mappings: $e';
    }
    _notify();
  }

  /// Best-effort status poll; keeps the last snapshot on failure.
  Future<void> refreshStatus() async {
    try {
      final next = await _api.getStatus();
      if (_disposed) return;
      if (next != _status) {
        _status = next;
        _notify();
      }
    } catch (_) {
      // Status polling is best-effort.
    }
  }

  Future<void> togglePaused() async {
    final next = !_status.paused;
    await _api.setPaused(next);
    if (_disposed) return;
    _status = _status.copyWith(paused: next);
    _notify();
  }

  Future<void> saveMapping(TvMapping mapping) async {
    final next = List<TvMapping>.from(_mappings);
    final index = next.indexWhere((m) => m.id == mapping.id);
    if (index >= 0) {
      next[index] = mapping;
    } else {
      next.add(mapping);
    }
    await _api.saveMappings(next);
    if (_disposed) return;
    _mappings = List.unmodifiable(next);
    _notify();
  }

  Future<void> deleteMapping(String id) async {
    final next = _mappings.where((m) => m.id != id).toList();
    if (next.length == _mappings.length) return;
    await _api.saveMappings(next);
    if (_disposed) return;
    _mappings = List.unmodifiable(next);
    _notify();
  }

  /// Replaces every action slot for [keyCode] in one atomic save.
  /// [replacement] contains one [TvMapping] per assigned trigger
  /// (single press, double press, long press).
  Future<void> replaceButtonMappings(
    int keyCode,
    List<TvMapping> replacement,
  ) async {
    final next = <TvMapping>[
      ..._mappings.where((m) => m.keyCode != keyCode),
      ...replacement,
    ];
    await _api.saveMappings(next);
    if (_disposed) return;
    _mappings = List.unmodifiable(next);
    _notify();
  }

  /// Enables or disables every action slot assigned to [keyCode].
  Future<void> setButtonEnabled(int keyCode, bool enabled) async {
    var changed = false;
    final next = _mappings.map((m) {
      if (m.keyCode == keyCode && m.enabled != enabled) {
        changed = true;
        return m.copyWith(enabled: enabled);
      }
      return m;
    }).toList();
    if (!changed) return;
    await _api.saveMappings(next);
    if (_disposed) return;
    _mappings = List.unmodifiable(next);
    _notify();
  }

  /// Removes every action slot assigned to [keyCode].
  Future<void> deleteButtonMappings(int keyCode) async {
    final next = _mappings.where((m) => m.keyCode != keyCode).toList();
    if (next.length == _mappings.length) return;
    await _api.saveMappings(next);
    if (_disposed) return;
    _mappings = List.unmodifiable(next);
    _notify();
  }

  Future<void> setMappingEnabled(String id, bool enabled) async {
    final index = _mappings.indexWhere((m) => m.id == id);
    if (index < 0) return;
    final current = _mappings[index];
    if (current.enabled == enabled) return;
    final next = List<TvMapping>.from(_mappings);
    next[index] = current.copyWith(enabled: enabled);
    await _api.saveMappings(next);
    if (_disposed) return;
    _mappings = List.unmodifiable(next);
    _notify();
  }

  Future<void> openAccessibilitySettings() => _api.openAccessibilitySettings();

  Future<void> openBatteryOptimizationSettings() =>
      _api.openBatteryOptimizationSettings();

  /// Clears the previous capture and arms the accessibility service.
  Future<void> startCapture() async {
    capturedKey.value = null;
    await _api.setKeyCapture(true);
  }

  Future<void> stopCapture() async {
    try {
      await _api.setKeyCapture(false);
    } catch (_) {
      // Disarming is best-effort; the service also stops on activity pause.
    }
  }

  Future<List<TvAppInfo>> loadApps({bool force = false}) {
    if (_appsLoaded && !force) return Future.value(_apps);
    final inFlight = _appsRequest;
    if (!force && inFlight != null) return inFlight;

    late final Future<List<TvAppInfo>> request;
    request = _api
        .getInstalledApps()
        .then((apps) {
          if (!_disposed) {
            _apps = List.unmodifiable(apps);
            _appsLoaded = true;
          }
          return _apps;
        })
        .whenComplete(() {
          if (identical(_appsRequest, request)) _appsRequest = null;
        });
    _appsRequest = request;
    return request;
  }

  Future<String> testAction(
    String action, {
    String? param,
    String? paramLabel,
  }) {
    return _api.testAction(action, param: param, paramLabel: paramLabel);
  }

  void _handleCapturedKey(TvCapturedKey key) {
    if (_disposed) return;
    capturedKey.value = key;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.setCaptureListener(null);
    _api.dispose();
    capturedKey.dispose();
    super.dispose();
  }
}
