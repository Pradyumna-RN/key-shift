import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_remapper_app_new/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const KeyShiftApp());
    expect(find.text('KeyShift'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
  });
}
