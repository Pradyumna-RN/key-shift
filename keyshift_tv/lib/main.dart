import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/tv_home_screen.dart';
import 'services/tv_bridge.dart';
import 'theme/tv_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: TvColors.bg,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const KeyShiftTvApp());
}

class KeyShiftTvApp extends StatefulWidget {
  /// Optional controller for tests. The app takes ownership and disposes it.
  final TvController? controller;

  const KeyShiftTvApp({super.key, this.controller});

  @override
  State<KeyShiftTvApp> createState() => _KeyShiftTvAppState();
}

class _KeyShiftTvAppState extends State<KeyShiftTvApp> {
  late final TvController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TvController(MethodChannelTvApi());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KeyShift TV',
      debugShowCheckedModeBanner: false,
      theme: buildTvTheme(),
      darkTheme: buildTvTheme(),
      themeMode: ThemeMode.dark,
      home: TvHomeScreen(controller: _controller),
      builder: (context, child) {
        // Designed for the 10-foot layout; keep system font scaling from
        // shrinking or blowing up the TV panels.
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.0,
          maxScaleFactor: 1.3,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
