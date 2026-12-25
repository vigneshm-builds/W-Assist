import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/mail.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Size;

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _gmail = 'com.google.android.gm';
final _college = mailGroupId(_gmail, 'me@college.edu');
final _own = mailGroupId(_gmail, 'me@gmail.com');

void main() {
  setUpAll(loadFonts);

  group('mails', () {
    late Rig rig;
    setUp(() async {
      rig = await Rig.start(at(4, 10));
      await rig.load();
      await rig.radar.setMailApp(_gmail, true);
    });
    tearDown(() => rig.store.close());

    void mail(
      String text, {
      String by = 'Office',
      String? to,
      int minute = 0,
    }) => rig.phone.hear(text, at(4, 9, minute), by: by, group: to ?? _college);

    test('are sorted, listed with reminders and told', () async {
      mail('Exam fee\nPay before 8 Jan');
      mail('Results published\nSee the portal', minute: 1);
      mail('Flat 50% off\nShop now', by: 'Shop', minute: 2);
      mail('Hello\nHow are you?', by: 'Arun', to: _own, minute: 3);
      rig.phone.hear(codeMark, at(4, 9, 4), by: '', group: _own);
      await rig.refresh();
      final radar = rig.radar;
      expect(rig.phone.apps, {_gmail});
      expect(radar.deadlines.single.title, 'Exam fee');
      expect(radar.important.single.title, 'Results published');
      expect(radar.unsure.single.title, 'Hello');
      expect(rig.times, [at(7, 19), at(8, 8)]);
      expect(rig.alerts.notices.map((n) => n.title), [
        'New: Exam fee',
        'Important: Results published',
      ]);
      expect(radar.mailAccounts.map((a) => a.name), [
        'me@college.edu',
        'me@gmail.com',
      ]);
      final [college, own] = radar.mailAccounts;
      expect(radar.mailSeen(college)!.fate, MailFate.promotion);
      expect(radar.mailSeen(own)!.fate, MailFate.code);
      // Neither the promotion nor the code is kept.
      final kept = [
        for (final id in [_college, _own])
          for (final m in await rig.store.messages(id)) m.text,
      ];
      expect(kept, hasLength(3));
      expect(kept.join(), isNot(contains('off')));
      // They are no chats.
      expect(radar.chats.map((g) => g.id), ['cse']);
      expect(rig.phone.groups.keys, ['cse']);

      // All of it is there after a restart.
      rig.open();
      await rig.load();
      expect(rig.radar.unsure, hasLength(1));
      expect(rig.radar.mailSeen(own)!.counts[MailFate.unsure], 1);
      expect(rig.radar.mailApps, {_gmail});
    });

    test('of an app or account that is off are not kept', () async {
      mail('Exam fee\nPay before 8 Jan');
      await rig.refresh();
      await rig.radar.setMailRead(rig.radar.mailAccounts.single, false);
      expect(rig.phone.off, {_college});
      mail('Hostel fee\nPay before 9 Jan', minute: 1);
      await rig.refresh();
      expect(rig.radar.deadlines, hasLength(1));
      await rig.radar.setMailApp(_gmail, false);
      mail('Bus fee\nPay before 9 Jan', to: _own, minute: 2);
      await rig.refresh();
      expect(rig.radar.deadlines, hasLength(1));
    });

    test('follow what the student decides', () async {
      mail('Hello\nFrom the club', by: 'Club');
      mail('Notes\nSee the attachment', by: 'Arun', minute: 1);
      await rig.refresh();
      final radar = rig.radar;
      await radar.keepFinding(radar.unsure.last);
      expect(radar.important.single.title, 'Hello');
      await radar.takeBack(_college);
      expect(radar.unsure, hasLength(2));
      await radar.setSender('Arun', SenderRule.always);
      expect(radar.important.single.title, 'Notes');
      await radar.setSender('Club', SenderRule.never);
      expect(radar.unsure, isEmpty);
      mail('Hello again\nFrom the club', by: 'Club', minute: 2);
      await rig.refresh();
      expect(await rig.store.messages(_college), hasLength(2));
      await radar.tickFinding(radar.important.single);
      expect(radar.important, isEmpty);
    });

    test('nobody decided on are deleted after two weeks', () async {
      mail('Hello\nHow are you?');
      mail('Exam fee\nPay before 8 Jan', minute: 1);
      await rig.refresh();
      rig.now = at(20);
      rig.open();
      await rig.load();
      expect(rig.radar.unsure, isEmpty);
      final kept = await rig.store.messages(_college);
      expect(kept.single.text, startsWith('Exam fee'));
    });

    test('go with all other data', () async {
      mail('Hello\nHow are you?');
      await rig.refresh();
      await rig.radar.setSender('Office', SenderRule.always);
      await rig.radar.deleteAll();
      expect(rig.radar.mailApps, isEmpty);
      expect(rig.radar.senders, isEmpty);
      expect(rig.radar.mailAccounts, isEmpty);
      expect(await rig.store.messages(_college), isEmpty);
    });
  });

  testWidgets('news in a chat is told and listed', (tester) async {
    await tester.runAsync(() async {
      final rig = await Rig.start(at(4, 10));
      await rig.load();
      rig.phone.hear('Class shifted to room 204', at(4, 9));
      await rig.refresh();
      expect(rig.radar.important.single.title, 'Class shifted to room 204');
      expect(rig.alerts.notices.single.payload['finding'], isNotNull);
      await rig.store.close();
    });
  });

  for (final (name, size, scale, brightness) in [
    ('light', const Size(411, 891), 1.0, Brightness.light),
    ('dark', const Size(411, 891), 1.0, Brightness.dark),
    ('large', const Size(360, 640), 2.0, Brightness.light),
  ]) {
    testWidgets('the mail screens, $name', (tester) async {
      final phone = FakePhone();
      final taps = Taps();
      final radar = await openApp(
        tester,
        [('DBMS assignment due 8 Jan', at(4, 9), 'Priya')],
        phone: phone,
        alerts: FakeAlerts(),
        taps: taps,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      await tester.tap(find.byTooltip('Settings'));
      await settle(tester);
      await tapText(tester, 'Read important mails');
      await tapText(tester, 'Gmail');
      expect(phone.apps, {_gmail});
      phone
        ..hear(
          'Semester fee reminder\nThe last date to pay is 12 Jan, 5 pm.',
          at(5, 8),
          by: 'Accounts Office',
          group: _college,
        )
        ..hear(
          'Results published\nThe results of the November exams are out.',
          at(5, 8, 5),
          by: 'Exam Cell',
          group: _college,
        )
        ..hear(
          'Your order has been shipped\nIt is on the way.',
          at(5, 9),
          by: 'Book Store',
          group: _own,
        );
      await radar.refresh();
      await settle(tester);
      await shoot(tester, '$name-40-mail');
      expect(radar.mailAccounts, hasLength(2));
      if (scale == 1) expect(find.text('me@college.edu'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      await tester.pageBack();
      await settle(tester);
      await shoot(tester, '$name-41-home');
      await openTab(tester, 'Important');
      await shoot(tester, '$name-45-important');
      await tapText(tester, 'Results published');
      await shoot(tester, '$name-42-finding');
      await tapText(tester, 'Mark as done');
      expect(radar.important, isEmpty);
      // The bar with Undo goes.
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await tapText(tester, '1 mail to check');
      await shoot(tester, '$name-43-unsure');
      await tapText(tester, 'Never from this sender');
      expect(radar.unsure, isEmpty);
      expect(find.text('No mails to check'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      await openTab(tester, 'Deadlines');
      await tapText(tester, 'Semester fee reminder');
      await shoot(tester, '$name-44-detail');
      await tapText(tester, 'Open Gmail');
      expect(phone.started, [_gmail]);
    });
  }
}
