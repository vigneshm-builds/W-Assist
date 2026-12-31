import 'package:deadline_radar/core/alarms.dart';
import 'package:deadline_radar/core/wake.dart';
import 'package:deadline_radar/screens/detail_screen.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  Future<FakePhone> open(WidgetTester tester, {FakeAlerts? alerts}) async {
    final phone = FakePhone();
    await openApp(
      tester,
      [('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya')],
      phone: phone,
      alerts: alerts ?? FakeAlerts(),
    );
    await openTab(tester, 'Alarms');
    await tapText(tester, 'Add someone');
    return phone;
  }

  testWidgets('a person can ring, is told to the phone and can be turned off', (
    tester,
  ) async {
    final alerts = FakeAlerts();
    final phone = await open(tester, alerts: alerts);
    await tester.enterText(find.byType(TextField).first, ' Meena ');
    await tapText(tester, 'Ring');
    await tapText(tester, 'Try it now');
    expect(alerts.tried.single.title, 'Meena');
    expect(alerts.tried.single.rings, isTrue);
    expect(alerts.tried.single.vibrates, isFalse);
    await tapText(tester, 'Save');
    final told = phone.wakes.single;
    expect(
      (told.app, told.from, told.how),
      ('com.whatsapp', 'Meena', WakeHow.ring),
    );
    expect(find.text('WhatsApp, rings'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await settle(tester);
    expect(phone.wakes, isEmpty);
    expect(find.text('Meena'), findsOneWidget);
    await tapText(tester, 'Meena');
    await tapText(tester, 'Remove');
    expect(find.text('Meena'), findsNothing);
  });

  testWidgets('a mail needs a sender or a word', (tester) async {
    final phone = await open(tester);
    await tapText(tester, 'Gmail');
    await tapText(tester, 'Save');
    expect(find.text('Fill in a name or a word'), findsOneWidget);
    expect(phone.wakes, isEmpty);
    await tester.enterText(find.byType(TextField).first, 'Placement');
    await tester.enterText(find.byType(TextField).last, 'interview');
    await tapText(tester, 'Save');
    expect(phone.wakes.single.app, 'com.google.android.gm');
    expect(
      find.text('Gmail, with "interview", rings and vibrates'),
      findsOneWidget,
    );
  });

  test('it outlives a restart, and a backup keeps it', () async {
    final phone = FakePhone();
    final radar = await openRadar(() => at(5, 10), phone: phone);
    await radar.load();
    await radar.setWake(
      Wake(
        id: '1',
        app: 'com.whatsapp',
        appName: 'WhatsApp',
        from: 'Meena',
        word: '',
        how: WakeHow.both,
        since: at(5),
      ),
    );
    final backup = await radar.backup();
    await radar.deleteAll();
    expect(radar.wakes, isEmpty);
    phone.wakes = [];
    await radar.restore(backup);
    expect(radar.wakes.single.from, 'Meena');
    expect(phone.wakes.single.from, 'Meena');
  });

  testWidgets('it fits, also dark and with very large text', (tester) async {
    for (final (name, brightness, scale) in [
      ('light', Brightness.light, 1.0),
      ('dark', Brightness.dark, 1.0),
      ('large', Brightness.light, 2.0),
    ]) {
      final radar = await openApp(
        tester,
        [('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya')],
        phone: FakePhone(),
        alerts: FakeAlerts(),
        brightness: brightness,
        textScale: scale,
      );
      for (final (id, app, appName, from, word) in [
        ('1', 'com.whatsapp', 'WhatsApp', 'Meena', ''),
        ('2', 'com.google.android.gm', 'Gmail', 'Placement', 'interview'),
      ]) {
        await tester.runAsync(
          () => radar.setWake(
            Wake(
              id: id,
              app: app,
              appName: appName,
              from: from,
              word: word,
              how: WakeHow.both,
              since: at(5),
            ),
          ),
        );
      }
      await openTab(tester, 'Alarms');
      await shoot(tester, 'wake-$name');
      await tapText(tester, 'Add someone');
      await shoot(tester, 'wake-sheet-$name');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('without access to notifications it says so', (tester) async {
    final phone = FakePhone()
      ..now = const PhoneState(
        canRead: false,
        isListening: false,
        isBatteryFree: true,
      );
    await openApp(tester, [
      ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
    ], phone: phone);
    await openTab(tester, 'Alarms');
    await tapText(tester, 'Let the app see notifications');
    expect(phone.opened, [PhonePage.access]);
  });

  testWidgets('alarms for deadlines are there with their time', (tester) async {
    final radar = await openApp(
      tester,
      [('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya')],
      phone: FakePhone(),
      alerts: FakeAlerts(),
    );
    await radar.setAlarm(
      radar.deadlines.single,
      const AlarmChoice(how: AlarmHow.vibrate, daysBefore: 1, minute: 20 * 60),
    );
    await openTab(tester, 'Alarms');
    await tester.scrollUntilVisible(
      find.text('8 pm'),
      200,
      scrollable: page.first,
    );
    await settle(tester);
    await shoot(tester, 'alarms-ticket');
    await tapText(tester, '8 pm');
    expect(find.byType(DetailScreen), findsOneWidget);
  });
}
