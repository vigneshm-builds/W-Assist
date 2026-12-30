import 'dart:convert';

import 'package:deadline_radar/core/apps.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _insta = 'com.instagram.android';
const _gmail = 'com.google.android.gm';
const _classroom = 'com.google.android.apps.classroom';
const _chat = 'chat:$_insta:Coding club';

void main() {
  setUpAll(loadFonts);

  testWidgets('a new student chooses the apps first; nothing is read before', (
    tester,
  ) async {
    final phone = FakePhone()
      ..now = const PhoneState(
        canRead: false,
        isListening: false,
        isBatteryFree: false,
      );
    final radar = await openApp(tester, null, phone: phone);
    await shoot(tester, 'apps-0-welcome');
    await tapText(tester, 'Set up my radar');
    await shoot(tester, 'apps-1-choose');
    expect(find.text('What should it listen to?'), findsOneWidget);
    expect(phone.read, isEmpty);
    await tapText(tester, 'Gmail');
    await tapText(tester, 'All other apps');
    await shoot(tester, 'apps-2-all');
    await tapText(tester, 'Classroom');
    await tester.pageBack();
    await settle(tester);
    expect(phone.read, isEmpty);
    await tapText(tester, 'Next');
    expect(phone.read, {_insta, _classroom});
    expect(radar.readApps, {...whatsApps, _insta, _classroom});
  });

  testWidgets('an app is turned off later in the settings', (tester) async {
    final phone = FakePhone();
    final radar = await openApp(tester, [
      ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
    ], phone: phone);
    expect(phone.groups, isNotEmpty);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Choose the apps');
    await tapText(tester, 'Gmail');
    expect(phone.read, {_gmail});
    await tapText(tester, 'WhatsApp');
    expect(phone.groups, isEmpty);
    expect(radar.readApps, {_gmail});
    await tapText(tester, 'WhatsApp');
    expect(phone.groups, isNotEmpty);
  });

  testWidgets('both kinds of WhatsApp have one switch', (tester) async {
    final phone = FakePhone();
    phone.installed = [
      ...phone.installed,
      (id: 'com.whatsapp.w4b', name: 'WhatsApp Business'),
    ];
    final radar = await openApp(tester, [
      ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
    ], phone: phone);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Choose the apps');
    expect(find.text('The groups you choose'), findsNWidgets(2));
    await tapText(tester, 'WhatsApp Business');
    expect(find.text('The groups you choose'), findsNothing);
    expect(radar.readApps, isEmpty);
    expect(phone.groups, isEmpty);
    expect(phone.off, {whatsApp});
    await tapText(tester, 'WhatsApp Business');
    expect(phone.off, isEmpty);
    expect(phone.groups, isNotEmpty);
  });

  testWidgets('with only WhatsApp Business the setup leaves it on', (
    tester,
  ) async {
    final phone = FakePhone()
      ..installed = [(id: 'com.whatsapp.w4b', name: 'WhatsApp Business')]
      ..now = const PhoneState(
        canRead: false,
        isListening: false,
        isBatteryFree: false,
      );
    final radar = await openApp(
      tester,
      [('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya')],
      phone: phone,
      alerts: FakeAlerts(),
    );
    await tapText(tester, 'Set it up');
    await tapText(tester, 'Next');
    expect(radar.readApps, whatsApps);
    expect(phone.groups, isNotEmpty);
  });

  testWidgets('a new app has its own icon; groups say their app is off', (
    tester,
  ) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
      'hgGAWjR9awAAAABJRU5ErkJggg==',
    );
    final phone = FakePhone()
      ..installed = [
        (id: 'com.whatsapp', name: 'WhatsApp'),
        (id: 'org.a', name: 'Alpha'),
        (id: 'org.b', name: 'Beta'),
      ]
      ..icons.addAll({'org.a': png, 'org.b': png});
    final radar = await openApp(tester, [
      ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
    ], phone: phone);
    await radar.setApp((id: 'org.b', name: 'Beta'), true);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Choose the apps');
    expect(find.byType(Image), findsOneWidget);
    await radar.setApp((id: 'org.a', name: 'Alpha'), true);
    await settle(tester);
    expect(find.byType(Image), findsNWidgets(2));
    await tapText(tester, 'WhatsApp');
    await tester.pageBack();
    await settle(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await settle(tester);
    expect(find.text('Its app is turned off'), findsOneWidget);
  });

  testWidgets('a chosen Instagram chat is read like a group', (tester) async {
    final phone = FakePhone()..seen = ['CSE-B', _chat];
    final radar = await openApp(tester, [
      ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
    ], phone: phone);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Choose the groups to read');
    expect(find.text('Coding club'), findsNothing);
    await tester.pageBack();
    await settle(tester);
    await radar.setApp((id: _insta, name: 'Instagram'), true);
    await settle(tester);
    await tapText(tester, 'Choose the groups to read');
    await tapText(tester, 'Coding club');
    expect(phone.groups[_chat], 'Coding club');
    phone
      ..hear('DBMS quiz on 9 Jan', at(5, 9), group: _chat)
      ..hear('DBMS quiz postponed to 12 Jan', at(5, 9, 5), group: _chat);
    await radar.refresh();
    await settle(tester);
    final form = radar.deadlines.where((d) => d.groupId == _chat).single;
    expect(form.due.day, DateTime(2027, 1, 12));
    await radar.setApp((id: _insta, name: 'Instagram'), false);
    expect(phone.groups.keys, isNot(contains(_chat)));
  });

  testWidgets('what another app says is sorted like a mail', (tester) async {
    final phone = FakePhone();
    final radar = await openApp(tester, [
      ('OS record submission on 8 Jan 5 pm', at(4, 9), 'Priya'),
    ], phone: phone);
    const group = 'mail:$_classroom:';
    phone.hear(
      'New assignment\nNetworks assignment is due on 11 Jan',
      at(5, 9),
      by: 'Classroom',
      group: group,
    );
    await radar.refresh();
    await settle(tester);
    expect(radar.deadlines.where((d) => d.groupId == group), isEmpty);
    await radar.setApp((id: _classroom, name: 'Classroom'), true);
    phone.hear(
      'New assignment\nNetworks assignment is due on 11 Jan',
      at(5, 9),
      by: 'Classroom',
      group: group,
    );
    await radar.refresh();
    await settle(tester);
    expect(radar.deadlines.where((d) => d.groupId == group), hasLength(1));
    expect(radar.sourceName(group), 'Classroom');
  });
}
