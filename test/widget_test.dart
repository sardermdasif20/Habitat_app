// A smoke test: the app starts and shows its overview.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:habitat/core/data.dart';
import 'package:habitat/environment.dart';
import 'package:habitat/main.dart';

void main() {
  testWidgets('Habitat starts on the overview', (WidgetTester tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    await tester.pumpWidget(habitatApp(LocalData('test.smoke', habitatSeed)));
    await tester.pumpAndSettle();

    expect(
      find.text('Space conditions and device performance'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
