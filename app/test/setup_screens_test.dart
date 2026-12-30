import 'package:deadline_radar/core/reminders.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _nothingAllowed = PhoneState(
  canRead: false,
  isListening: false,
  isBatteryFree: false,
  brand: 'samsung',
);

void main() {
  setUpAll(loadFonts);

  final chat = [
    ('DBMS assignment due 8 Jan', at(4, 9), 'Priya'),
    ('OS quiz on 9 Jan 5 pm', at(4, 10), 'Arun'),
  ];

  Future<void> back(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
  }

  for (final (name, size, scale, brightness) in [
    ('light', const Size(411, 891), 1.0, Brightness.light),
    ('dark', const Size(411, 891), 1.0, Brightness.dark),
    ('large', const Size(360, 640), 2.0, Brightness.light),
  ]) {
    testWidgets('the whole setup, $name', (tester) async {
      final phone = FakePhone()
        ..now = _nothingAllowed
        ..seen = ['CSE-B', 'Hostel'];
      final alerts = FakeAlerts()..allowed = false;
      final radar = await openApp(
        tester,
        chat,
        phone: phone,
        alerts: alerts,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      expect(find.text('Reminders are off'), findsOneWidget);
      await shoot(tester, '$name-20-banner');
      alerts.allowed = true;
      await back(tester);
      alerts.allowed = false;
      await tapText(tester, 'Set it up');
      await shoot(tester, '$name-19-apps');
      await tapText(tester, 'Next');

      await back(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Allow reminders'));
      await settle(tester);
      expect(find.text('Reminders are allowed'), findsOneWidget);
      await tapText(tester, 'Next');

      await shoot(tester, '$name-21-access');
      expect(find.text('Skip for now'), findsOneWidget);
      await tapText(tester, 'Open notification access');
      expect(phone.opened, [PhonePage.access]);
      phone.now = const PhoneState(
        canRead: true,
        isListening: true,
        isBatteryFree: false,
        brand: 'samsung',
      );
      await back(tester);
      expect(find.text('The app can read new messages'), findsOneWidget);
      expect(radar.isReadingWanted, isTrue);
      await tapText(tester, 'Next');

      await shoot(tester, '$name-22-groups');
      await tapText(tester, 'Hostel');
      expect(phone.groups.values, unorderedEquals(['CSE-B', 'Hostel']));
      await tapText(tester, 'Next');
      await tapText(tester, 'Next');

      await shoot(tester, '$name-23-battery');
      await tapText(tester, 'Finish');
      expect(find.text('Radar'), findsWidgets);
      expect(find.text('Let the app read new messages'), findsNothing);

      await tester.tap(find.byTooltip('Settings'));
      await settle(tester);
      await shoot(tester, '$name-24-settings');
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await settle(tester);
      await shoot(tester, '$name-25-settings');
      await tapText(tester, 'Send the deadlines to a calendar');
      await shoot(tester, '$name-26-calendar');
      await tapText(tester, 'Share the file');
      expect(phone.sent.single, contains('SUMMARY:DBMS assignment'));
      expect(phone.sent.single, isNot(contains('Priya')));
      await tapText(tester, 'Open in a calendar app');
      expect(find.textContaining('No calendar app'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the reminders of one deadline', (tester) async {
    final alerts = FakeAlerts();
    final radar = await openApp(
      tester,
      chat,
      phone: FakePhone(),
      alerts: alerts,
    );
    await tapText(tester, 'DBMS assignment');
    expect(find.text('Thu 7 Jan, 7 pm\nFri 8 Jan, 8 am'), findsOneWidget);
    await tapText(tester, 'Reminders');
    await shoot(tester, 'light-27-reminders');
    await tapText(tester, 'The evening before, 7 pm');
    await tester.tapAt(const Offset(200, 60));
    await settle(tester);
    expect(find.text('Fri 8 Jan, 8 am'), findsOneWidget);
    await tester.runAsync(() => radar.synced);
    expect(alerts.waiting.values.map((r) => r.at), isNot(contains(at(7, 19))));
  });

  testWidgets('a stopped listener is shown first, with the way out', (
    tester,
  ) async {
    final phone = FakePhone();
    await openApp(tester, chat, phone: phone, alerts: FakeAlerts());
    expect(find.text('New messages are not being read'), findsNothing);
    phone.now = _nothingAllowed;
    await back(tester);
    expect(find.text('New messages are not being read'), findsOneWidget);
    await shoot(tester, 'light-28-stopped');
    await tapText(tester, 'Fix this');
    await tapText(tester, 'Reading new messages');
    expect(phone.opened, [PhonePage.access]);
  });

  testWidgets('delete all data, after asking', (tester) async {
    final phone = FakePhone();
    final radar = await openApp(
      tester,
      chat,
      phone: phone,
      alerts: FakeAlerts(),
    );
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Delete all data');
    await tapText(tester, 'Keep');
    expect(radar.deadlines, isNotEmpty);
    await tapText(tester, 'Delete all data');
    await tapText(tester, 'Delete all');
    expect(radar.deadlines, isEmpty);
    expect(find.text('All data was deleted'), findsOneWidget);
  });

  testWidgets('Undo on a notification takes the change back', (tester) async {
    final taps = Taps();
    final radar = await openApp(
      tester,
      [
        ('DBMS assignment due 8 Jan', at(4, 9), 'Priya'),
        ('DBMS assignment moved to 12 Jan', at(4, 10), 'Arun'),
      ],
      phone: FakePhone(),
      alerts: FakeAlerts(),
      taps: taps,
    );
    final d = radar.deadlines.single;
    expect(d.due, jan(12));
    taps.add(
      Tapped(
        id: noticeId(NoticeKind.change, d.id),
        action: undoAction,
        payload: {
          'deadline': d.id,
          'group': d.groupId,
          'undo': d.history.last.messageId,
        },
      ),
    );
    await settle(tester);
    expect(radar.deadlines.single.due, jan(8));
    expect(find.text('Back to Fri 8 Jan'), findsOneWidget);
    expect(find.text('What the group said'), findsOneWidget);
  });
}
