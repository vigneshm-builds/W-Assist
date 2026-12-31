import 'package:deadline_radar/core/past.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:deadline_radar/screens/due_screen.dart';
import 'package:deadline_radar/screens/history_tab.dart';
import 'package:deadline_radar/ui/bar_views.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _insta = 'com.instagram.android';

FakePhone _phone({bool isOn = true}) {
  final phone = FakePhone()
    ..history = (isOn: isOn, days: 7, off: {}, first: at(3, 9));
  if (!isOn) return phone;
  return phone
    ..keep('Priya: Bring the lab record', at(5, 9, 5))
    ..keep('Arun: Which room?', at(5, 9, 20))
    ..keep(
      'Your order is on the way',
      at(5, 8),
      app: 'com.shop',
      appName: 'Shop',
      title: 'Shop',
      state: PastState.opened,
    )
    ..keep(
      'Coding club meets at 5',
      at(5, 9, 30),
      app: _insta,
      appName: 'Instagram',
      title: 'Coding club',
      state: PastState.waiting,
    )
    ..keep('Priya: Class test tomorrow', at(4, 18));
}

void main() {
  setUpAll(loadFonts);

  const chat = [('OS record submission on 8 Jan 5 pm', 'Priya')];
  Future<void> open(
    WidgetTester tester,
    FakePhone phone, {
    Size size = const Size(411, 891),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    bool isEmpty = false,
  }) => openApp(
    tester,
    isEmpty ? null : [for (final (text, by) in chat) (text, at(4, 9), by)],
    phone: phone,
    alerts: FakeAlerts(),
    size: size,
    textScale: textScale,
    brightness: brightness,
  );

  test('messages of one notification are one line, for each hour', () {
    final phone = _phone();
    final lines = linesOf(phone.kept.reversed.toList());
    expect(lines.map((l) => l.all.length), [1, 1, 1, 2]);
    expect(lines.last.last.text, 'Arun: Which room?');
    expect(appsOf(phone.kept).first.name, 'WhatsApp');
  });

  test('a title is taken from what was said', () {
    Past of(String text) => (FakePhone()..keep(text, at(5))).kept.single;
    expect(PastSheet.titleFrom(of('Priya: Bring it\nplease')), 'Bring it');
    expect(PastSheet.titleFrom(of('')), 'CSE-B');
    expect(PastSheet.titleFrom(of('a' * 200)), hasLength(80));
  });

  testWidgets('it is off until the student turns it on', (tester) async {
    final phone = _phone(isOn: false);
    await open(tester, phone);
    expect(find.textContaining('not opened'), findsNothing);
    await openTab(tester, 'History');
    expect(phone.history.isOn, isFalse);
    await shoot(tester, 'history-off');
    await tapText(tester, '30 days');
    await tapText(tester, 'Turn on history');
    expect((phone.history.isOn, phone.history.days), (true, 30));
    expect(find.text('Nothing came in'), findsOneWidget);
  });

  testWidgets('the history can be reached before there is a deadline', (
    tester,
  ) async {
    await open(tester, _phone(), isEmpty: true);
    await openTab(tester, 'History');
    expect(find.text('CSE-B'), findsOneWidget);
  });

  testWidgets('the radar tells what was missed, until it was looked at', (
    tester,
  ) async {
    await open(tester, _phone());
    final card = find.text('3 notifications not opened');
    await tester.scrollUntilVisible(card, 200, scrollable: page.first);
    await tester.tap(card);
    await settle(tester);
    expect(find.byType(HistoryTab), findsOneWidget);
    await openTab(tester, 'Radar');
    expect(card, findsNothing);
  });

  testWidgets('by time, by app, by hour and what was missed', (tester) async {
    await open(tester, _phone());
    await openTab(tester, 'History');
    expect(
      find.textContaining('4 came in, 2 you did not open'),
      findsOneWidget,
    );
    expect(find.textContaining('2 messages'), findsOneWidget);
    await shoot(tester, 'history-time');

    await tapText(tester, 'Not opened');
    expect(find.text('Coding club'), findsNothing);
    expect(find.text('CSE-B'), findsOneWidget);
    await tapText(tester, 'All');
    await tester.tap(find.bySemanticsLabel(RegExp('^8 am, 1 notif')));
    await settle(tester);
    expect(find.text('CSE-B'), findsNothing);
    expect(find.text('Your order is on the way'), findsOneWidget);
    await tapText(tester, 'All');

    await tester.tap(
      find.descendant(of: find.byType(BarViews), matching: find.text('By app')),
    );
    await settle(tester);
    expect(find.text('2 not opened'), findsOneWidget);
    await shoot(tester, 'history-app');
    await tapText(tester, 'Instagram');
    expect(find.text('Coding club'), findsOneWidget);
    expect(find.text('CSE-B'), findsNothing);
  });

  testWidgets('the days before', (tester) async {
    await open(tester, _phone());
    await openTab(tester, 'History');
    await tester.tap(find.byTooltip('The day before'));
    await settle(tester);
    expect(find.text('Priya: Class test tomorrow'), findsOneWidget);
    await tester.tap(find.byTooltip('The day before'));
    await settle(tester);
    expect(find.text('Nothing came in'), findsOneWidget);
    // Nothing older was kept.
    await tester.tap(find.byTooltip('The day before'));
    await settle(tester);
    await tester.tap(find.byTooltip('The day after'));
    await settle(tester);
    expect(find.text('Priya: Class test tomorrow'), findsOneWidget);
  });

  testWidgets('one becomes a deadline, is deleted, or its app is left out', (
    tester,
  ) async {
    final phone = _phone();
    await open(tester, phone);
    await openTab(tester, 'History');
    await tapText(tester, 'Coding club');
    expect(find.text('Coding club meets at 5'), findsNWidgets(2));
    await shoot(tester, 'history-sheet');
    await tapText(tester, 'Open Instagram');
    expect(phone.started, [_insta]);

    await tapText(tester, 'Coding club');
    await tapText(tester, 'Add as a deadline');
    expect(find.byType(DueScreen), findsOneWidget);
    expect(find.text('Coding club meets at 5'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tapText(tester, 'Coding club');
    await tapText(tester, 'Delete');
    expect(find.text('Coding club'), findsNothing);
    expect(phone.kept, hasLength(4));

    await tapText(tester, 'CSE-B');
    await tapText(tester, 'Stop keeping WhatsApp');
    expect(phone.history.off, {'com.whatsapp'});
    await tapText(tester, 'Undo');
    expect(phone.history.off, isEmpty);
  });

  testWidgets('a code is not shown', (tester) async {
    final phone = _phone()..keep(codeText, at(5, 9, 40), title: 'Bank');
    await open(tester, phone);
    await openTab(tester, 'History');
    expect(find.text('A one-time code, not kept'), findsOneWidget);
    await tapText(tester, 'Bank');
    expect(find.text('Add as a deadline'), findsNothing);
  });

  testWidgets('words are found on all days', (tester) async {
    await open(tester, _phone());
    await openTab(tester, 'History');
    await tester.tap(find.byTooltip('Search the history'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'class test');
    await settle(tester);
    expect(find.text('Priya: Class test tomorrow'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nowhere');
    await settle(tester);
    expect(find.text('Nothing found'), findsOneWidget);
  });

  testWidgets('it is turned off in the settings, after a question', (
    tester,
  ) async {
    final phone = _phone();
    await open(tester, phone);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Keep all notifications');
    await tapText(tester, 'Keep');
    expect(phone.history.isOn, isTrue);
    await tapText(tester, 'Keep all notifications');
    await tapText(tester, 'Turn off');
    expect(phone.history.isOn, isFalse);
    expect(phone.kept, isEmpty);
  });

  for (final (name, size, scale, brightness) in const [
    ('dark', Size(411, 891), 1.0, Brightness.dark),
    ('small', Size(320, 568), 1.3, Brightness.light),
    ('large', Size(360, 740), 2.0, Brightness.light),
  ]) {
    testWidgets('the pages fit: $name', (tester) async {
      final phone = _phone();
      await open(
        tester,
        phone,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      for (final tab in ['History', 'Alarms', 'Sources']) {
        await openTab(tester, tab);
        await shoot(tester, 'pages-$name-${tab.toLowerCase()}');
        for (var i = 0; i < 6; i++) {
          await tester.drag(page.first, const Offset(0, -350));
          await settle(tester);
        }
        expect(tester.takeException(), isNull);
      }
      await phone.setPastChoice(isOn: false, days: 7, off: {});
      await openTab(tester, 'Radar');
      await openTab(tester, 'History');
      expect(find.byType(HistoryOff), findsOneWidget);
      await shoot(tester, 'pages-$name-off');
      expect(tester.takeException(), isNull);
    });
  }
}
