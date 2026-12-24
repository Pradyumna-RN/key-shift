import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_remapper_app_new/main.dart';
import 'package:power_remapper_app_new/models/shortcut.dart';
import 'package:power_remapper_app_new/widgets/app_picker_sheet.dart';
import 'package:power_remapper_app_new/widgets/key_shift_home.dart';
import 'package:power_remapper_app_new/widgets/shortcut_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.example.powerremapper/accessibility'),
      (call) async => null,
    );
  });

  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const KeyShiftApp());
    expect(find.text('KeyShift'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Home renders v2 status, filters and rows', (tester) async {
    final shortcuts = [
      const Shortcut(
        id: 'a',
        name: 'Circle to Search',
        mode: kModeShortTogether,
        keys: [kKeyVolUp, kKeyVolDown],
        action: kActionCircleToSearch,
      ),
      const Shortcut(
        id: 'b',
        name: 'Take screenshot',
        mode: kModeInSequence,
        keys: [kKeyVolUp, kKeyVolDown],
        action: kActionScreenshot,
      ),
      const Shortcut(
        id: 'c',
        name: 'Flashlight',
        mode: kModeSingleLong,
        keys: [kKeyPower],
        action: 'flashlight_toggle',
        enabled: false,
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      home: KeyShiftHome(
        shortcuts: shortcuts,
        paused: false,
        accessibilityEnabled: true,
        onTogglePaused: () {},
        onRecord: () {},
        onEditShortcut: (_) {},
        onToggleShortcut: (_) {},
        onOpenAccessibility: () {},
        onOpenAssistant: () {},
        onShowDiagnostics: () {},
        onOpenSettings: () {},
      ),
    ));
    await tester.pump();

    expect(find.text('Listening'), findsOneWidget);
    expect(find.text('2 of 3 shortcuts on'), findsOneWidget);
    expect(find.text('Circle to Search'), findsOneWidget);
    expect(find.text('Take screenshot'), findsOneWidget);
    expect(find.text('Flashlight'), findsOneWidget);
    expect(find.text('then'), findsOneWidget);

    // Filter: Power only keeps the shortcut that uses the Power key.
    await tester.tap(find.text('Power').first);
    await tester.pumpAndSettle();
    expect(find.text('Flashlight'), findsOneWidget);
    expect(find.text('Circle to Search'), findsNothing);

    // Volume filter keeps both volume-only shortcuts, hides Power-only one.
    await tester.tap(find.text('Volume'));
    await tester.pumpAndSettle();
    expect(find.text('Circle to Search'), findsOneWidget);
    expect(find.text('Take screenshot'), findsOneWidget);
    expect(find.text('Flashlight'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Circle to Search'), findsOneWidget);
  });

  testWidgets('Editor switches gestures and saves a sequence', (tester) async {
    Shortcut? saved;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(ctx).push(
                MaterialPageRoute<void>(
                  builder: (_) => ShortcutEditor(
                    onSave: (s) => saved = s,
                    onLoadApps: () async => const [],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('New shortcut'), findsOneWidget);
    expect(find.text('Recording'), findsOneWidget);
    expect(find.text('Gesture'), findsOneWidget);

    await tester.tap(find.text('Volume +'));
    await tester.pump();
    expect(find.text('Vol +'), findsOneWidget);
    // Once in the segmented control and once in the summary bar.
    expect(find.text('Short press'), findsNWidgets(2));

    await tester.tap(find.text('Together'));
    await tester.pump();
    await tester.tap(find.text('Volume −'));
    await tester.pump();
    expect(find.text('Vol −'), findsOneWidget);
    expect(find.text('+'), findsOneWidget);

    await tester.tap(find.text('Long press').first);
    await tester.pump();
    expect(find.text('Long press'), findsNWidgets(2));
    expect(find.text('Short press'), findsOneWidget);

    await tester.tap(find.text('Sequence'));
    await tester.pump();
    expect(find.text('then'), findsOneWidget);
    // The short/long segmented row is hidden for sequences.
    expect(find.text('Long press'), findsNothing);

    await tester.tap(find.text('Save shortcut'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.mode, kModeInSequence);
    expect(saved!.keys, [kKeyVolUp, kKeyVolDown]);
    expect(saved!.action, kActionOpenApp);
  });

  testWidgets('Choose action sheet and app picker update the editor',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(ctx).push(
                MaterialPageRoute<void>(
                  builder: (_) => ShortcutEditor(
                    onSave: (_) {},
                    onLoadApps: () async => const [
                      InstalledAppItem(
                          packageName: 'com.example.alpha', appName: 'Alpha'),
                      InstalledAppItem(
                          packageName: 'com.example.beta', appName: 'Beta'),
                    ],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Open the action picker from the action card row.
    await tester.tap(find.text('Open KeyShift'));
    await tester.pumpAndSettle();
    expect(find.text('Choose action'), findsOneWidget);
    expect(find.text('Pick an installed app'), findsOneWidget);
    expect(find.text('Apps'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    // Pick an installed app -> app picker sheet.
    await tester.tap(find.text('Pick an installed app'));
    await tester.pumpAndSettle();
    expect(find.text('Choose app'), findsOneWidget);
    expect(find.text('2 apps installed'), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha · com.example.alpha'), findsOneWidget);
  });
}
