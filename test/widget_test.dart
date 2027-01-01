import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitat/core/data.dart';
import 'package:habitat/environment.dart';
import 'package:habitat/main.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('starts in simulation mode with manual sampling', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await tester.pumpWidget(habitatApp(LocalData('test.smoke', habitatSeed)));
    await tester.pumpAndSettle();

    final simulation = find.widgetWithText(ChoiceChip, 'Simulation');
    expect(tester.widget<ChoiceChip>(simulation).selected, isTrue);
    expect(find.text('Next sample'), findsOneWidget);
  });
}
