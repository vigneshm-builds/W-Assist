import 'package:deadline_radar/core/style.dart';
import 'package:deadline_radar/ui/radar_dial.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'screen_helpers.dart';

final _texts = [
  ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
  ('DBMS assignment 2 due on 11 Jan', at(4, 9, 5), 'Priya'),
];

/// Every tick the app asked the phone for.
List<String?> _ticks(WidgetTester tester) {
  final ticks = <String?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        ticks.add(call.arguments as String?);
      }
      return null;
    },
  );
  return ticks;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('dark and light can be chosen, and are kept', (tester) async {
    final radar = await openApp(tester, _texts);
    Brightness shade() =>
        Theme.of(tester.element(find.byType(NavigationBar))).brightness;
    expect(shade(), Brightness.light);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await shoot(tester, 'look-settings');
    await tapText(tester, 'Dark');
    await shoot(tester, 'look-settings-dark');
    await tester.pageBack();
    await settle(tester);
    expect(shade(), Brightness.dark);
    final kept = (await tester.runAsync(() => radar.store.setting('style')))!;
    expect(Style.fromJson((kept as Map).cast()).shade, Shade.dark);
  });

  testWidgets('a touch is felt, until that is turned off', (tester) async {
    final ticks = _ticks(tester);
    await openApp(tester, _texts);
    expect(ticks, isEmpty);
    await openTab(tester, 'Week');
    expect(ticks, ['HapticFeedbackType.selectionClick']);
    await tester.tap(find.byType(Checkbox).first);
    await settle(tester);
    expect(ticks.last, 'HapticFeedbackType.mediumImpact');
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Touch feedback');
    ticks.clear();
    await tester.pageBack();
    await settle(tester);
    await openTab(tester, 'Radar');
    expect(ticks, isEmpty);
  });

  testWidgets('a deadline opens from the radar', (tester) async {
    await openApp(tester, _texts);
    expect(find.text('2 on your radar'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(RadarDial),
        matching: find.textContaining('DBMS'),
      ),
    );
    await settle(tester);
    expect(find.text('Mark as done'), findsOneWidget);
    await shoot(tester, 'look-detail');
  });

  testWidgets('the beam turns on after a visit to another page or tab', (
    tester,
  ) async {
    Future<void> wait() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 90));
      }
    }

    double beam() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint, skipOffstage: false))
        .map((p) => p.painter)
        .whereType<Rings>()
        .single
        .sweep!
        .value;
    Future<bool> turns() async {
      final before = beam();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      return beam() != before;
    }

    await openApp(tester, _texts);
    RadarDial.isTurning = true;
    addTearDown(() => RadarDial.isTurning = false);
    await tester.tap(find.text('Week'));
    await wait();
    await tester.tap(find.text('Radar').first);
    await wait();
    expect(await turns(), isTrue);
    await tester.pump(const Duration(minutes: 1));
    expect(await turns(), isTrue);

    await tester.tap(find.byTooltip('Settings'));
    await wait();
    expect(await turns(), isFalse);
    await tester.pageBack();
    await wait();
    expect(await turns(), isTrue);
    // Nothing may still move when the test ends.
    await tester.tap(find.text('Week'));
    await wait();
  });

  testWidgets('the week keeps its choice, and the radar its deadlines', (
    tester,
  ) async {
    await openApp(tester, _texts);
    double shown() => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byType(RadarDial),
                  matching: find.text('OS record'),
                ),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    await tapText(tester, 'Week');
    await tapText(tester, '11');
    expect(find.text('OS record'), findsNothing);
    await tester.tap(find.text('Radar').first);
    await tester.pump();
    expect(shown(), 1);
    await settle(tester);
    await tapText(tester, 'Week');
    expect(find.text('OS record'), findsNothing);
    expect(find.text('DBMS assignment 2'), findsOneWidget);
  });

  testWidgets('five deadlines fit on a small phone', (tester) async {
    await openApp(
      tester,
      [
        for (final (i, name) in const [
          'OS record submission',
          'DBMS assignment 2',
          'Maths tutorial sheet',
          'Networks lab record',
          'English essay',
        ].indexed)
          ('$name due on ${8 + i} Jan', at(4, 9, i), 'Priya'),
      ],
      size: const Size(320, 640),
      textScale: 1.3,
      brightness: Brightness.dark,
    );
    expect(find.text('5 on your radar'), findsOneWidget);
    final labels = [
      for (final e
          in find
              .descendant(
                of: find.byType(RadarDial),
                matching: find.byType(GestureDetector),
              )
              .evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];
    for (final a in labels) {
      expect(a.left, greaterThanOrEqualTo(-8));
      expect(a.right, lessThanOrEqualTo(328));
    }
    await shoot(tester, 'look-small');
  });
}
