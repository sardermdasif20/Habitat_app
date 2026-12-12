import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:habitat/core/data.dart';
import 'package:habitat/main.dart';
import 'package:habitat/environment.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  test('reloads local edits, settings and deletes', () async {
    final original = LocalData('test.store', habitatSeed);
    await original.load();
    final pending = original.put('example', {
      'id': 'one',
      'title': 'Persistent',
    });
    final next = original.set('theme', 'dark');
    await Future.wait([pending, next]);
    final reopened = LocalData('test.store', habitatSeed);
    await reopened.load();
    expect(reopened.setting('theme'), 'dark');
    expect(reopened.rows('example').single['title'], 'Persistent');
    await reopened.remove('example', 'one');
    await original.load();
    expect(original.rows('example'), isEmpty);
  });

  testWidgets(
    'renders overview and navigates to every tab on desktop and phone',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(habitatApp(LocalData('test.ui', habitatSeed)));
        await tester.pumpAndSettle();
        expect(
          find.text('Explore rooms and their most recent sensor readings.'),
          findsOneWidget,
        );
        for (final label in ['Rooms', 'Devices', 'Rules', 'Overview']) {
          final tab = find.text(label).first;
          await tester.tap(tab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$label at $size');
        }
        final settings = size.width > 860
            ? find.text('Settings')
            : find.byTooltip('Settings');
        await tester.tap(settings.first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dark').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );

  test('comfort and outlier logic handle ordinary and extreme samples', () {
    expect(conditionScore(22, 50), 100);
    expect(conditionScore(30, 80), 12);
    expect(unusual([20, 20.1, 19.9, 20, 20.1, 29]), true);
    expect(unusual([20, 20.1, 19.9, 20, 20.1, 20.2]), false);
  });
  test('bridge data validation and calibrated thresholds', () {
    final rows = decodeSnapshot(
      '{"version":1,"samples":[{"topic":"habitat/studio","time":"2026-12-01T10:00:00Z","temp":24,"humidity":50}]}',
    );
    final device = {'room': 'Studio', 'tempOffset': '2'};
    expect(corrected(rows.single, device, 'temp'), 26);
    expect(
      ruleMatches(
        {
          'room': 'Studio',
          'metric': 'Temperature',
          'direction': 'Above',
          'threshold': '25',
          'enabled': 'Enabled',
        },
        rows.single,
        device,
      ),
      true,
    );
    expect(() => decodeSnapshot('{"version":4}'), throwsFormatException);
  });
}
