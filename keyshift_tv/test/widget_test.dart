import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyshift_tv/main.dart';
import 'package:keyshift_tv/models/tv_action_catalog.dart';
import 'package:keyshift_tv/models/tv_models.dart';
import 'package:keyshift_tv/services/tv_bridge.dart';
import 'package:keyshift_tv/widgets/tv_dialogs.dart';

/// In-memory stand-in for MainActivity's method channel.
class FakeTvApi implements TvApi {
  FakeTvApi({
    List<TvMapping>? mappings,
    this.accessibilityEnabled = true,
    this.serviceConnected = true,
    this.paused = false,
    List<TvAppInfo>? apps,
  }) : stored = List<TvMapping>.from(mappings ?? const []),
       apps = List<TvAppInfo>.from(apps ?? const []);

  List<TvMapping> stored;
  List<TvAppInfo> apps;
  bool accessibilityEnabled;
  bool serviceConnected;
  bool paused;
  bool captureActive = false;
  int saveCalls = 0;
  int openAccessibilityCalls = 0;
  int openBatteryCalls = 0;
  bool batteryIgnored = true;
  int triggerCount = 0;
  Object? appsError;
  final List<String> testedActions = [];
  void Function(TvCapturedKey key)? _listener;

  @override
  Future<TvStatus> getStatus() async {
    return TvStatus(
      accessibilityEnabled: accessibilityEnabled,
      serviceConnected: serviceConnected,
      paused: paused,
      sdkInt: 34,
      lastKeyCode: -1,
      lastKeyName: '',
      lastKeyTime: '',
      lastActionStatus: '',
      lastActionTime: '',
      triggerCount: triggerCount,
      recentKeys: '12:00 OK (96)',
      batteryIgnored: batteryIgnored,
    );
  }

  @override
  Future<List<TvMapping>> getMappings() async => List<TvMapping>.from(stored);

  @override
  Future<void> saveMappings(List<TvMapping> mappings) async {
    saveCalls++;
    stored = List<TvMapping>.from(mappings);
  }

  @override
  Future<void> setPaused(bool value) async {
    paused = value;
  }

  @override
  Future<void> openAccessibilitySettings() async {
    openAccessibilityCalls++;
  }

  @override
  Future<void> openBatteryOptimizationSettings() async {
    openBatteryCalls++;
  }

  @override
  Future<void> setKeyCapture(bool active) async {
    captureActive = active;
  }

  @override
  Future<List<TvAppInfo>> getInstalledApps() async {
    if (appsError != null) throw appsError!;
    return List<TvAppInfo>.from(apps);
  }

  @override
  Future<String> testAction(
    String action, {
    String? param,
    String? paramLabel,
  }) async {
    testedActions.add(action);
    return 'Ran $action';
  }

  @override
  void setCaptureListener(void Function(TvCapturedKey key)? listener) {
    _listener = listener;
  }

  @override
  void dispose() {
    _listener = null;
  }

  void emitKey(int keyCode, String keyLabel) {
    _listener?.call(TvCapturedKey(keyCode: keyCode, keyLabel: keyLabel));
  }
}

TvMapping _map({
  String id = 'm1',
  int keyCode = kKeyCodeMenu,
  String keyLabel = 'Menu',
  String trigger = kTriggerPress,
  String action = 'open_settings',
  String? param,
  String? paramLabel,
  bool enabled = true,
}) {
  return TvMapping(
    id: id,
    keyCode: keyCode,
    keyLabel: keyLabel,
    trigger: trigger,
    action: action,
    param: param,
    paramLabel: paramLabel,
    enabled: enabled,
  );
}

void _useTvSurface(WidgetTester tester) {
  // 1920x1080 at 2x density = 960x540 logical pixels, typical Android TV.
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<TvController> _pumpApp(WidgetTester tester, FakeTvApi api) async {
  _useTvSurface(tester);
  final controller = TvController(api);
  await tester.pumpWidget(KeyShiftTvApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapDialogOption(WidgetTester tester, Finder target) async {
  final dialog = find.byType(Dialog);
  expect(dialog, findsOneWidget);
  if (target.evaluate().isEmpty) {
    final scrollable = find
        .descendant(of: dialog, matching: find.byType(Scrollable))
        .last;
    await tester.scrollUntilVisible(
      target,
      120,
      scrollable: scrollable,
      maxScrolls: 40,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('TV action catalog and key list stay consistent', () {
    // Verify no duplicates and all actions have descriptions
    for (final action in kTvActions) {
      expect(kTvActionGroups, contains(action.group));
      expect(tvActionById(action.id), same(action));
      expect(action.description, isNotEmpty);
    }
    // Verify all groups have at least one action
    for (final group in kTvActionGroups) {
      expect(kTvActions.any((a) => a.group == group), isTrue);
    }
    // Verify unique key codes in remote key list
    expect(
      kTvRemoteKeys.map((k) => k.keyCode).toSet(),
      hasLength(kTvRemoteKeys.length),
    );
    expect(kTvRemoteKeys.map((k) => k.label).toSet(), hasLength(kTvRemoteKeys.length));
    for (final action in kTvActions) {
      expect(kTvActionGroups, contains(action.group));
      expect(tvActionById(action.id), same(action));
      expect(action.description, isNotEmpty);
    }
    for (final group in kTvActionGroups) {
      expect(kTvActions.any((a) => a.group == group), isTrue);
    }
    expect(
      kTvRemoteKeys.map((k) => k.keyCode).toSet(),
      hasLength(kTvRemoteKeys.length),
    );
    expect(kTvRemoteKeys.map((k) => k.label).toSet(), hasLength(kTvRemoteKeys.length));
  });

  test('mapping JSON round-trips and matches native shape', () {
    final mapping = TvMapping(
      id: 'm1',
      keyCode: kKeyCodeMenu,
      keyLabel: 'Menu',
      trigger: kTriggerLongPress,
      action: 'launch_app',
      param: 'com.example.video',
      paramLabel: 'Video App',
      enabled: false,
    );
    final json = mapping.toJson();
    expect(json['id'], 'm1');
    expect(json['keyCode'], kKeyCodeMenu);
    expect(json['trigger'], kTriggerLongPress);
    expect(json['enabled'], false);

    final parsed = TvMapping.fromJson(json);
    expect(parsed.id, 'm1');
    expect(parsed.keyCode, kKeyCodeMenu);
    expect(parsed.keyLabel, 'Menu');
    expect(parsed.trigger, kTriggerLongPress);
    expect(parsed.action, 'launch_app');
    expect(parsed.param, 'com.example.video');
    expect(parsed.paramLabel, 'Video App');
    expect(parsed.enabled, isFalse);

    final decoded = decodeMappings(
      jsonEncode({
        'mappings': [json],
      }),
    );
    expect(decoded, hasLength(1));
    expect(decoded.single.action, 'launch_app');
    expect(decodeMappings('not json'), isEmpty);
    expect(decodeMappings(null), isEmpty);
    expect(TvMapping.fromJson({'id': 'x', 'keyCode': 3, 'action': 'go_home'}).enabled, isTrue);
  });

  testWidgets('home shows mappings, status and toggles a mapping', (
    tester,
  ) async {
    final api = FakeTvApi(
      mappings: [
        _map(id: 'm1'),
        _map(
          id: 'm2',
          keyCode: kKeyCodeGuide,
          keyLabel: 'Guide',
          action: 'go_home',
        ),
      ],
    );
    final controller = await _pumpApp(tester, api);

    expect(find.text('KeyShift TV'), findsOneWidget);
    expect(find.text('Remote buttons'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('2 buttons · 2 active'), findsOneWidget);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('TV settings'), findsOneWidget);
    expect(find.text('Guide'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);

    await _tapKey(tester, const ValueKey('mapping-toggle-m1'));
    expect(api.stored.first.enabled, isFalse);
    expect(controller.mappings.first.enabled, isFalse);
    expect(find.text('2 buttons · 1 active'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pause toggle persists and shows the paused banner', (
    tester,
  ) async {
    final api = FakeTvApi(mappings: [_map()]);
    await _pumpApp(tester, api);

    expect(find.text('Pause listening'), findsOneWidget);
    await _tapKey(tester, const Key('pause-toggle'));
    expect(api.paused, isTrue);
    expect(find.text('Resume listening'), findsOneWidget);
    expect(
      find.text(
        'Listening paused — remote buttons keep their normal behaviour.',
      ),
      findsOneWidget,
    );

    await _tapKey(tester, const Key('banner-resume'));
    expect(api.paused, isFalse);
    expect(find.text('Pause listening'), findsOneWidget);
  });

  testWidgets('accessibility-off state guides to settings', (tester) async {
    final api = FakeTvApi(
      accessibilityEnabled: false,
      serviceConnected: false,
    );
    await _pumpApp(tester, api);

    expect(find.text('Setup needed'), findsOneWidget);
    expect(find.text('Remapping is off'), findsOneWidget);
    expect(find.byKey(const Key('sidebar-enable-service')), findsOneWidget);

    await _tapKey(tester, const Key('sidebar-enable-service'));
    expect(api.openAccessibilityCalls, 1);
  });

  testWidgets('new mapping captures a remote button and saves it', (
    tester,
  ) async {
    final api = FakeTvApi();
    await _pumpApp(tester, api);
    expect(find.text('No mappings yet'), findsOneWidget);

    await _tapKey(tester, const Key('empty-new-mapping'));
    expect(find.text('New button mapping'), findsOneWidget);
    expect(find.text('No button chosen'), findsOneWidget);

    await _tapKey(tester, const Key('capture-button'));
    expect(api.captureActive, isTrue);
    expect(find.text('Press a button on your remote'), findsOneWidget);

    api.emitKey(kKeyCodeMenu, 'Menu');
    await tester.pumpAndSettle();

    expect(find.text('Press a button on your remote'), findsNothing);
    expect(api.captureActive, isFalse);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.textContaining('Captured Menu'), findsOneWidget);

    // All three press types are available for the same button
    expect(find.byKey(const Key('action-selector-press')), findsOneWidget);
    expect(find.byKey(const Key('action-selector-double-press')), findsOneWidget);
    expect(find.byKey(const Key('action-selector-long-press')), findsOneWidget);
    expect(find.text('Normal (default)'), findsNWidgets(3));

    await _tapKey(tester, const Key('action-selector-press'));
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('action-option-open_settings')),
    );
    expect(find.text('TV settings'), findsOneWidget);

    await _tapKey(tester, const Key('save-mapping'));
    expect(find.text('Remote buttons'), findsOneWidget);
    expect(find.text('No mappings yet'), findsNothing);
    expect(api.stored, hasLength(1));
    final saved = api.stored.single;
    expect(saved.keyCode, kKeyCodeMenu);
    expect(saved.keyLabel, 'Menu');
    expect(saved.trigger, kTriggerPress);
    expect(saved.action, 'open_settings');
    expect(saved.param, isNull);
    expect(saved.enabled, isTrue);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('TV settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('capture times out and disarms the service', (tester) async {
    final api = FakeTvApi();
    await _pumpApp(tester, api);

    await _tapKey(tester, const Key('new-mapping'));
    await _tapKey(tester, const Key('capture-button'));
    expect(find.text('Press a button on your remote'), findsOneWidget);
    expect(api.captureActive, isTrue);

    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();

    expect(find.text('Press a button on your remote'), findsNothing);
    expect(api.captureActive, isFalse);
    expect(find.textContaining('No button was captured'), findsOneWidget);
    expect(find.text('No button chosen'), findsOneWidget);
  });

  testWidgets('one button holds single, double and long press actions', (
    tester,
  ) async {
    final api = FakeTvApi();
    await _pumpApp(tester, api);

    await _tapKey(tester, const Key('new-mapping'));
    await _tapKey(tester, const Key('choose-key-button'));
    expect(find.text('Choose a button'), findsOneWidget);
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('key-option-82')),
    );
    expect(find.textContaining('Selected Menu'), findsOneWidget);

    // Assigning no action keeps normal behaviour.
    expect(find.text('Normal (default)'), findsNWidgets(3));
    expect(api.stored, isEmpty);

    await _tapKey(tester, const Key('action-selector-press'));
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('action-option-go_home')),
    );

    await _tapKey(tester, const Key('action-selector-double-press'));
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('action-option-open_recents')),
    );

    await _tapKey(tester, const Key('action-selector-long-press'));
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('action-option-open_settings')),
    );

    await _tapKey(tester, const Key('save-mapping'));

    expect(find.text('Remote buttons'), findsOneWidget);
    // One button card with three action slots
    expect(find.text('1 button · 1 active'), findsOneWidget);
    expect(find.text('Menu'), findsOneWidget);
    expect(api.stored, hasLength(3));
    expect(api.stored.every((m) => m.keyCode == kKeyCodeMenu), isTrue);
    expect(
      api.stored.map((m) => m.trigger).toSet(),
      {kTriggerPress, kTriggerDoublePress, kTriggerLongPress},
    );
    expect(
      api.stored
          .firstWhere((m) => m.trigger == kTriggerPress)
          .action,
      'go_home',
    );
    expect(
      api.stored
          .firstWhere((m) => m.trigger == kTriggerDoublePress)
          .action,
      'open_recents',
    );
    expect(
      api.stored
          .firstWhere((m) => m.trigger == kTriggerLongPress)
          .action,
      'open_settings',
    );

    // Re-opening the same button shows all three assigned actions
    await _tapKey(tester, const ValueKey('mapping-card-$kKeyCodeMenu'));
    expect(find.text('Edit button'), findsOneWidget);
    expect(find.text('Normal (default)'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Recent apps'), findsOneWidget);
    expect(find.text('TV settings'), findsOneWidget);

    // Clearing a slot returns it to Normal
    await _tapKey(tester, const Key('clear-action-double-press'));
    expect(find.textContaining('Double press set to Normal'), findsOneWidget);
    await _tapKey(tester, const Key('save-mapping'));
    expect(api.stored, hasLength(2));
    expect(find.text('1 button · 1 active'), findsOneWidget);
  });

  testWidgets('Normal (default) can be picked from the action menu to revert', (
    tester,
  ) async {
    final api = FakeTvApi(mappings: [_map(id: 'm1')]);
    await _pumpApp(tester, api);

    await _tapKey(tester, const ValueKey('mapping-card-$kKeyCodeMenu'));
    expect(find.text('TV settings'), findsOneWidget);

    // Open the action picker for an already-assigned slot
    await _tapKey(tester, const Key('action-selector-press'));
    expect(find.text('Choose an action'), findsOneWidget);
    expect(find.byKey(const ValueKey('action-option-normal')), findsOneWidget);

    // Selecting Normal (default) clears the action slot
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('action-option-normal')),
    );
    expect(find.text('Normal (default)'), findsNWidgets(3));
    expect(find.textContaining('Single press set to Normal'), findsOneWidget);

    await _tapKey(tester, const Key('save-mapping'));
    expect(api.stored, isEmpty);
    expect(find.text('No mappings yet'), findsOneWidget);
  });

  testWidgets('editing a mapping to open an app picks from installed apps', (
    tester,
  ) async {
    final api = FakeTvApi(
      mappings: [_map(id: 'm1')],
      apps: [
        TvAppInfo(
          packageName: 'com.example.video',
          appName: 'Video App',
          iconBase64: '',
        ),
      ],
    );
    await _pumpApp(tester, api);

    await _tapKey(tester, const ValueKey('mapping-card-$kKeyCodeMenu'));
    expect(find.text('Edit button'), findsOneWidget);

    await _tapKey(tester, const Key('action-selector-press'));
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('action-option-launch_app')),
    );
    expect(find.text('Open an app'), findsOneWidget);

    await _tapKey(tester, const Key('app-selector-press'));
    await _tapDialogOption(
      tester,
      find.byKey(const ValueKey('app-option-com.example.video')),
    );
    expect(find.text('Video App'), findsOneWidget);

    await _tapKey(tester, const Key('test-action-press'));
    expect(api.testedActions, ['launch_app']);
    expect(find.text('Test: Ran launch_app'), findsOneWidget);

    await _tapKey(tester, const Key('save-mapping'));
    expect(find.text('Remote buttons'), findsOneWidget);
    final saved = api.stored.single;
    expect(saved.action, 'launch_app');
    expect(saved.param, 'com.example.video');
    expect(saved.paramLabel, 'Video App');
    expect(saved.enabled, isTrue);
    expect(find.text('Open an app'), findsOneWidget);
    expect(find.text('Video App'), findsOneWidget);
  });

  testWidgets('deleting a mapping asks for confirmation', (tester) async {
    final api = FakeTvApi(mappings: [_map(id: 'm1')]);
    await _pumpApp(tester, api);

    await _tapKey(tester, const ValueKey('mapping-card-$kKeyCodeMenu'));
    await _tapKey(tester, const Key('delete-mapping'));
    expect(find.text('Delete button mapping?'), findsOneWidget);

    await _tapKey(tester, const Key('confirm-dialog-action'));
    expect(find.text('Remote buttons'), findsOneWidget);
    expect(api.stored, isEmpty);
    expect(find.text('No mappings yet'), findsOneWidget);
  });

  testWidgets('diagnostics dialog shows live status and closes', (
    tester,
  ) async {
    final api = FakeTvApi(mappings: [_map()]);
    await _pumpApp(tester, api);

    await _tapKey(tester, const Key('diagnostics-button'));
    final dialog = find.byType(Dialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Diagnostics')),
      findsOneWidget,
    );
    expect(find.text('Accessibility service'), findsOneWidget);
    expect(find.text('Enabled'), findsOneWidget);
    expect(find.text('None yet'), findsNWidgets(2));
    expect(find.text('Battery optimization'), findsOneWidget);
    expect(find.text('Ignored (good)'), findsOneWidget);
    expect(find.text('RECENT REMOTE BUTTONS'), findsOneWidget);
    expect(find.text('12:00 OK (96)'), findsOneWidget);
    expect(find.byKey(const Key('diag-battery-button')), findsNothing);

    await _tapKey(tester, kDialogCloseKey);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Remote buttons'), findsOneWidget);
  });

  testWidgets('diagnostics shows battery action when battery is optimized', (
    tester,
  ) async {
    final api = FakeTvApi(mappings: [_map()]);
    api.batteryIgnored = false;
    await _pumpApp(tester, api);

    await _tapKey(tester, const Key('diagnostics-button'));
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('Active (may kill service)')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('diag-battery-button')), findsOneWidget);

    await _tapKey(tester, const Key('diag-battery-button'));
    expect(api.openBatteryCalls, 1);
  });
}
