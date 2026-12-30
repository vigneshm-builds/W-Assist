import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/alarms.dart';
import 'package:deadline_radar/core/buttons.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _chat = 'OS record submission on 8 Jan 5 pm';

class _NoAlarms extends FakeAlerts {
  @override
  Future<void> setAlarms(
    List<AlarmCall> alarms, {
    required Set<String> kept,
    required Set<String> unknown,
  }) => Future.error(StateError('no alarms'));
}

void main() {
  setUpAll(loadFonts);

  group('the time', () {
    final day = DateTime(2027, 1, 8);
    const seven = AlarmChoice(how: AlarmHow.ring, daysBefore: 0, minute: 420);
    test('counts from the due date', () {
      expect(
        seven.at(DueDate(day: day, minuteOfDay: 17 * 60)),
        DateTime(2027, 1, 8, 7),
      );
      const evening = AlarmChoice(
        how: AlarmHow.vibrate,
        daysBefore: 1,
        minute: 19 * 60,
      );
      expect(
        evening.at(DueDate(day: day, minuteOfDay: null)),
        DateTime(2027, 1, 7, 19),
      );
    });

    test('is never after it is due', () {
      expect(
        seven.at(DueDate(day: day, minuteOfDay: 6 * 60)),
        DateTime(2027, 1, 8, 5),
      );
    });
  });

  for (final (name, size, scale, brightness) in [
    ('light', const Size(411, 891), 1.0, Brightness.light),
    ('dark', const Size(411, 891), 1.0, Brightness.dark),
    ('large', const Size(320, 640), 2.0, Brightness.light),
  ]) {
    testWidgets('off until the student sets it, $name', (tester) async {
      final alerts = FakeAlerts();
      final radar = await openApp(
        tester,
        [(_chat, at(4, 9), 'Priya')],
        phone: FakePhone(),
        alerts: alerts,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      expect(alerts.alarms, isEmpty);
      final card = find.textContaining('OS record').last;
      await tester.ensureVisible(card);
      await settle(tester);
      await tester.tap(card);
      await settle(tester);
      await tapText(tester, 'Alarm');
      expect(find.text('Try it now'), findsNothing);
      await tapText(tester, 'Ring and vibrate');
      await shoot(tester, 'alarm-$name');
      expect(alerts.alarms.single.at, DateTime(2027, 1, 8, 7));
      expect(alerts.alarms.single.rings, isTrue);
      expect(alerts.alarms.single.body, startsWith('Due today'));

      await tapText(tester, '7 pm the day before');
      expect(alerts.alarms.single.at, DateTime(2027, 1, 7, 19));
      await tapText(tester, 'Vibrate until I stop it');
      expect(alerts.alarms.single.at, DateTime(2027, 1, 7, 19));
      expect(alerts.alarms.single.rings, isFalse);

      await tapText(tester, 'Try it now');
      expect(alerts.tried.single.title, 'OS record');
      await tapText(tester, 'Notification');
      expect(alerts.alarms, isEmpty);
      expect(radar.alarmFor(radar.deadlines.single), isNull);
      await tapText(tester, 'Ring and vibrate');
      await tapText(tester, 'Done');
      expect(find.textContaining('Rings'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(find.textContaining('Rings'), findsOneWidget);
      await shoot(tester, 'alarm-home-$name');
    });
  }

  testWidgets('a silent alarm volume is told, and where to raise it', (
    tester,
  ) async {
    final phone = FakePhone();
    await openApp(
      tester,
      [(_chat, at(4, 9), 'Priya')],
      phone: phone,
      alerts: FakeAlerts(),
    );
    phone.now = const PhoneState(
      canRead: true,
      isListening: true,
      isBatteryFree: true,
      isAlarmLoud: false,
    );
    await tester.tap(find.textContaining('OS record').last);
    await settle(tester);
    await tapText(tester, 'Alarm');
    await tapText(tester, 'Ring and vibrate');
    await tapText(tester, 'Open sound settings');
    expect(phone.opened, [PhonePage.sound]);
  });

  testWidgets('it moves with the date and goes when done', (tester) async {
    final (phone, alerts) = (FakePhone(), FakeAlerts());
    final radar = await openApp(
      tester,
      [(_chat, at(4, 9), 'Priya')],
      phone: phone,
      alerts: alerts,
    );
    await radar.setAlarm(
      radar.deadlines.single,
      const AlarmChoice(how: AlarmHow.ring, daysBefore: 0, minute: 420),
    );
    await radar.synced;
    phone.hear('OS record submission postponed to 11 Jan 5 pm', at(5, 9));
    await radar.refresh();
    await radar.synced;
    expect(alerts.alarms.single.at, DateTime(2027, 1, 11, 7));
    await radar.tick(radar.deadlines.single, true);
    await radar.synced;
    expect(alerts.alarms, isEmpty);
    expect(alerts.kept, isEmpty);
    await radar.tick(radar.deadlines.single, false);
    await radar.synced;
    expect(alerts.alarms, hasLength(1));
    await settle(tester);
  });

  testWidgets('reminders are set also when the alarms cannot be', (
    tester,
  ) async {
    final alerts = _NoAlarms();
    await openApp(
      tester,
      [(_chat, at(4, 9), 'Priya')],
      phone: FakePhone(),
      alerts: alerts,
    );
    expect(alerts.waiting, isNotEmpty);
  });

  testWidgets('"Done" on a reminder keeps the alarm silent', (tester) async {
    final alerts = FakeAlerts();
    final radar = await openApp(
      tester,
      [(_chat, at(4, 9), 'Priya')],
      phone: FakePhone(),
      alerts: alerts,
    );
    final d = radar.deadlines.single;
    await pressButton(
      Tapped(
        id: 1,
        action: doneAction,
        payload: {'deadline': d.id, 'group': d.groupId},
      ),
      store: radar.store,
      alerts: alerts,
      now: at(5, 9),
    );
    expect(alerts.dropped, [d.id]);
    await settle(tester);
  });
}
