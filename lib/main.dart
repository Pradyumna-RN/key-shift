import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/shortcut.dart';
import 'widgets/app_picker_sheet.dart';
import 'widgets/key_shift_home.dart';
import 'widgets/shortcut_editor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KeyShiftApp());
}

class KeyShiftApp extends StatelessWidget {
  const KeyShiftApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KeyShift',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: KeyShiftColors.bg,
        colorScheme: const ColorScheme.dark(
          primary: KeyShiftColors.lime,
          surface: KeyShiftColors.surface,
          error: KeyShiftColors.orange,
        ),
      ),
      home: const KeyShiftHomeScreen(),
    );
  }
}

class InstalledApp {
  final String packageName;
  final String appName;
  final Uint8List? icon;

  InstalledApp({
    required this.packageName,
    required this.appName,
    this.icon,
  });

  factory InstalledApp.fromMap(Map<dynamic, dynamic> map) {
    Uint8List? iconBytes;
    final iconBase64 = map['iconBase64'] as String?;
    if (iconBase64 != null && iconBase64.isNotEmpty) {
      try {
        iconBytes = base64Decode(iconBase64);
      } catch (_) {
        iconBytes = null;
      }
    }
    return InstalledApp(
      packageName: map['packageName']?.toString() ?? '',
      appName: map['appName']?.toString() ?? 'Unknown',
      icon: iconBytes,
    );
  }
}

class PlatformService {
  static const MethodChannel _channel =
      MethodChannel('com.example.powerremapper/accessibility');

  static Map<String, bool>? _lastPerms;

  static void init() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onHardwareKeyEvent') {
        final json = call.arguments as String?;
        if (json != null) PlatformServiceBridge.onHardwareKeyEvent?.call(json);
      }
    });
  }

  static Future<List<Shortcut>> getShortcuts() async {
    try {
      final json = await _channel.invokeMethod<String>('getShortcuts');
      return ShortcutCollection.fromJsonString(json ?? '{"shortcuts":[]}')
          .shortcuts;
    } catch (e) {
      debugPrint('getShortcuts error: $e');
      return const [];
    }
  }

  static Future<List<Shortcut>> _applyShortcutJson(String method, Object? args) async {
    try {
      final json = await _channel.invokeMethod<String>(method, args);
      return ShortcutCollection.fromJsonString(json ?? '{"shortcuts":[]}')
          .shortcuts;
    } catch (e) {
      debugPrint('$method error: $e');
      return ShortcutStoreFallback.current;
    }
  }

  static Future<List<Shortcut>> saveShortcut(Shortcut shortcut) =>
      _applyShortcutJson('saveShortcut', {'shortcut': shortcut.toJson()});

  static Future<List<Shortcut>> deleteShortcut(String id) =>
      _applyShortcutJson('deleteShortcut', {'id': id});

  static Future<List<Shortcut>> setShortcutEnabled(String id, bool enabled) =>
      _applyShortcutJson('setShortcutEnabled', {
        'id': id,
        'enabled': enabled,
      });

  static Future<void> setPaused(bool paused) async {
    try {
      await _channel.invokeMethod('setPaused', {'paused': paused});
    } catch (e) {
      debugPrint('setPaused error: $e');
    }
  }

  static Future<bool> getPaused() async {
    try {
      return await _channel.invokeMethod<bool>('getPaused') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> testShortcut(Shortcut shortcut) async {
    try {
      return await _channel.invokeMethod<String>('testShortcut', {
        'shortcut': shortcut.toJson(),
      });
    } catch (e) {
      debugPrint('testShortcut error: $e');
      return null;
    }
  }

  static Future<void> setVibrateOnTrigger(bool enabled) async {
    await _invoke('setVibrateOnTrigger', {'enabled': enabled});
  }

  static Future<bool> getVibrateOnTrigger() async {
    try {
      return await _channel.invokeMethod<bool>('getVibrateOnTrigger') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> getAssistantStatus() async {
    try {
      return await _channel.invokeMapMethod<String, dynamic>('getCtsStatus');
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, bool>> checkAllPermissions() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, bool>('checkAllPermissions');
      if (res != null) {
        _lastPerms = res;
        return res;
      }
    } catch (e) {
      debugPrint('checkAllPermissions error: $e');
    }
    // Keep the last known good state so a transient channel failure
    // doesn't flip the UI to "accessibility off".
    return _lastPerms ?? {'accessibility': false};
  }

  static Future<List<String>> getInputDevices() async {
    try {
      final res =
          await _channel.invokeMethod<List<String>>('getInputDevices');
      return res ?? const [];
    } catch (e) {
      debugPrint('getInputDevices error: $e');
      return const [];
    }
  }

  static Future<Map<String, dynamic>> getDebugStatus() async {
    try {
      return await _channel.invokeMapMethod<String, dynamic>('getDebugStatus') ??
          {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> openAccessibilitySettings() =>
      _invoke('openAccessibilitySettings');

  static Future<void> openAssistantSettings() =>
      _invoke('openAssistantSettings');

  static Future<void> openNotificationPolicySettings() =>
      _invoke('openNotificationPolicySettings');

  static Future<void> openNotificationAccessSettings() =>
      _invoke('openNotificationAccessSettings');

  static Future<void> _invoke(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod(method, args);
    } catch (e) {
      debugPrint('$method error: $e');
    }
  }

  static Future<List<InstalledAppItem>> getInstalledApps() async {
    try {
      final List<dynamic>? rawList =
          await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
      if (rawList == null) return [];
      return rawList
          .map((e) => InstalledApp.fromMap(e as Map<dynamic, dynamic>))
          .map((a) => InstalledAppItem(
                packageName: a.packageName,
                appName: a.appName,
                icon: a.icon,
              ))
          .toList();
    } catch (e) {
      debugPrint('getInstalledApps error: $e');
      return [];
    }
  }
}

/// Last known shortcut list in-memory (used if a channel call fails).
class ShortcutStoreFallback {
  static List<Shortcut> current = const [];
}

class KeyShiftHomeScreen extends StatefulWidget {
  const KeyShiftHomeScreen({super.key});

  @override
  State<KeyShiftHomeScreen> createState() => _KeyShiftHomeScreenState();
}

class _KeyShiftHomeScreenState extends State<KeyShiftHomeScreen>
    with WidgetsBindingObserver {
  List<Shortcut> _shortcuts = const [];
  bool _paused = false;
  bool _accessibilityEnabled = false;
  bool _vibrateOnTrigger = false;
  List<InstalledAppItem>? _cachedApps;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    PlatformService.init();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _refreshPermissions();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final shortcuts = await PlatformService.getShortcuts();
    final paused = await PlatformService.getPaused();
    final perms = await PlatformService.checkAllPermissions();
    final vibrate = await PlatformService.getVibrateOnTrigger();
    ShortcutStoreFallback.current = shortcuts;
    if (!mounted) return;
    setState(() {
      _shortcuts = shortcuts;
      _paused = paused;
      _accessibilityEnabled = perms['accessibility'] ?? false;
      _vibrateOnTrigger = vibrate;
    });
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: KeyShiftColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Settings',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: KeyShiftColors.white)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: KeyShiftColors.bg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.vibration_rounded,
                          color: KeyShiftColors.lime, size: 20),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Vibrate on trigger',
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: KeyShiftColors.white)),
                            Text('Short pulse when a shortcut succeeds',
                                style: TextStyle(
                                    fontSize: 13, color: KeyShiftColors.muted)),
                          ],
                        ),
                      ),
                      KeyShiftToggle(
                        value: _vibrateOnTrigger,
                        onTap: () async {
                          final v = !_vibrateOnTrigger;
                          setSheetState(() => _vibrateOnTrigger = v);
                          setState(() => _vibrateOnTrigger = v);
                          await PlatformService.setVibrateOnTrigger(v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FutureBuilder<Map<String, bool>>(
                  future: PlatformService.checkAllPermissions(),
                  builder: (context, snapshot) {
                    final granted = snapshot.data?['dndAccess'] == true;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: KeyShiftColors.bg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.do_not_disturb_on_total_silence,
                              color: granted
                                  ? KeyShiftColors.lime
                                  : KeyShiftColors.muted,
                              size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Do Not Disturb access',
                                    style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                        color: KeyShiftColors.white)),
                                Text(
                                  granted
                                      ? 'Granted - Silent / ringer cycling works'
                                      : 'Optional - Silent uses the volume-key path without it',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: KeyShiftColors.muted),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await PlatformService
                                  .openNotificationPolicySettings();
                              if (context.mounted) {
                                setSheetState(() {});
                              }
                            },
                            child: Text(granted ? 'Granted' : 'Grant',
                                style: const TextStyle(
                                    color: KeyShiftColors.lime,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                FutureBuilder<Map<String, bool>>(
                  future: PlatformService.checkAllPermissions(),
                  builder: (context, snapshot) {
                    final granted = snapshot.data?['notificationAccess'] == true;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: KeyShiftColors.bg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.notifications_active_outlined,
                              color: granted
                                  ? KeyShiftColors.lime
                                  : KeyShiftColors.muted,
                              size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Notification access',
                                    style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                        color: KeyShiftColors.white)),
                                Text(
                                  granted
                                      ? 'Granted - enables DND on Vivo/OriginOS'
                                      : 'Optional - only needed for full DND control',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: KeyShiftColors.muted),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await PlatformService
                                  .openNotificationAccessSettings();
                              if (context.mounted) {
                                setSheetState(() {});
                              }
                            },
                            child: Text(granted ? 'Granted' : 'Grant',
                                style: const TextStyle(
                                    color: KeyShiftColors.lime,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'The confirmation vibrates once when the action runs',
                  style: TextStyle(fontSize: 12, color: KeyShiftColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _refreshPermissions() async {
    final perms = await PlatformService.checkAllPermissions();
    final enabled = perms['accessibility'] ?? false;
    if (mounted && enabled != _accessibilityEnabled) {
      setState(() => _accessibilityEnabled = enabled);
    }
  }

  Future<void> _update(List<Shortcut> shortcuts) async {
    ShortcutStoreFallback.current = shortcuts;
    if (mounted) setState(() => _shortcuts = shortcuts);
  }

  Future<void> _togglePaused() async {
    final next = !_paused;
    setState(() => _paused = next);
    await PlatformService.setPaused(next);
  }

  Future<void> _openEditor({Shortcut? existing}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ShortcutEditor(
          existing: existing,
          onLoadApps: _loadApps,
          onLoadInputDevices: PlatformService.getInputDevices,
          onSave: (s) async => _update(await PlatformService.saveShortcut(s)),
          onDelete: existing == null
              ? null
              : () async =>
                  _update(await PlatformService.deleteShortcut(existing.id)),
          onTest: (s) async {
            final status = await PlatformService.testShortcut(s);
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(status ?? 'Action triggered'),
                backgroundColor: KeyShiftColors.surfaceElevated,
              ),
            );
          },
        ),
      ),
    );
    await _refresh();
  }

  Future<List<InstalledAppItem>> _loadApps() async {
    _cachedApps ??= await PlatformService.getInstalledApps();
    return _cachedApps!;
  }

  Future<void> _showDiagnostics() async {
    final debug = await PlatformService.getDebugStatus();
    final assistant = await PlatformService.getAssistantStatus();
    if (!mounted) return;
    final isOurs = assistant?['ourDefaultAssistant'] == true;
    final isGoogle = assistant?['googleDefaultAssistant'] == true;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KeyShiftColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Diagnostics & Setup',
            style: TextStyle(
                color: KeyShiftColors.white, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Triggers: ${debug['triggerCount'] ?? 0}\n'
              'Last key: ${debug['lastEventPkg'] ?? 'None'}\n'
              'Detail: ${debug['lastEventText'] ?? 'None'}\n'
              'Last action: ${debug['lastActionStatus'] ?? 'None'}\n'
              'Last window: ${debug['lastWindowTime'] ?? 'None'} '
              '${debug['lastWindowPkg'] ?? 'None'}/${debug['lastWindowClass'] ?? 'None'}',
              style: const TextStyle(
                  color: KeyShiftColors.muted,
                  fontFamily: 'monospace',
                  fontSize: 13),
            ),
            const SizedBox(height: 10),
            Text(
              'Window events:\n${debug['windowLog'] ?? 'None'}',
              style: const TextStyle(
                  color: KeyShiftColors.muted,
                  fontFamily: 'monospace',
                  fontSize: 11),
            ),
            const SizedBox(height: 16),
            Text(
              isOurs
                  ? '✓ KeyShift is the default digital assistant — press and hold power runs your "Long Power" shortcut.'
                  : isGoogle
                      ? 'Google is the default assistant — select "KeyShift" in Assistant settings to remap long-press power.'
                      : 'No default assistant selected.',
              style: const TextStyle(
                  color: KeyShiftColors.lime, fontSize: 13, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              PlatformService.openAssistantSettings();
            },
            child: const Text('Assistant settings',
                style: TextStyle(color: KeyShiftColors.lime)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close',
                style: TextStyle(color: KeyShiftColors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyShiftHome(
      shortcuts: _shortcuts,
      paused: _paused,
      accessibilityEnabled: _accessibilityEnabled,
      onTogglePaused: _togglePaused,
      onRecord: () => _openEditor(),
      onEditShortcut: (s) => _openEditor(existing: s),
      onToggleShortcut: (s) async =>
          _update(await PlatformService.setShortcutEnabled(s.id, !s.enabled)),
      onOpenAccessibility: PlatformService.openAccessibilitySettings,
      onOpenAssistant: PlatformService.openAssistantSettings,
      onShowDiagnostics: _showDiagnostics,
      onOpenSettings: _openSettings,
    );
  }
}
