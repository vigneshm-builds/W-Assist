import 'dart:async';
import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/data/radar_store.dart';
import 'package:deadline_radar/screens/deadline_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'screen_helpers.dart';

/// A week of an invented class group, seen on Tuesday the 5th at 10 am.
final week = [
  ('OS record due 4 Jan', at(1, 9), 'Arun'),
  ('Maths assignment 1 due 5 Jan 5 pm', at(2, 9), 'Arun'),
  ('DBMS quiz on 8 Jan', at(4, 9), 'Arun'),
  ('DBMS quiz preponed to 7 Jan', at(4, 18, 42), 'Priya'),
  ('DBMS assignment 1 due 9 Jan', at(4, 19), 'Rahul'),
  ('DBMS assignment 2 due 11 Jan', at(4, 19, 5), 'Rahul'),
  ('OS seminar on 22 Jan', at(4, 20), 'Arun'),
  ('Maths quiz on 6 Jan', at(3, 9), 'Arun'),
  ('Maths quiz cancelled', at(4, 8), 'Priya'),
];

const export =
    '13/01/2027, 9:00 am - Arun: DBMS quiz on 18 Jan\n'
    '13/01/2027, 9:30 am - Priya: OS record due 20 Jan\n'
    '14/01/2027, 9:30 am - Priya: DBMS quiz preponed to 16 Jan\n';

void main() {
  setUpAll(loadFonts);

  testWidgets('home shows each group of deadlines', (tester) async {
    await openApp(tester, week);
    expect(find.text('Overdue (1)'), findsOneWidget);
    await openTab(tester, 'Week');
    for (final text in [
      'Overdue (1)',
      'OS record',
      'Next 7 days',
      'DBMS quiz',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('Today'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('moved from Fri 8 Jan')), findsWidgets);
    expect(find.text('Maths quiz'), findsNothing);
    await openTab(tester, 'Done');
    expect(find.text('Cancelled (1)'), findsOneWidget);
    expect(find.text('Maths quiz'), findsOneWidget);
  });

  testWidgets('a day and a category show only what belongs to them', (
    tester,
  ) async {
    await openApp(tester, [
      ...week,
      ('Hostel fee last date 14 Jan', at(5, 9), 'Priya'),
    ]);
    await openTab(tester, 'Week');
    await tester.tap(find.bySemanticsLabel('Thu 7 Jan, 1 due'));
    await settle(tester);
    expect(find.text('In 2 days, Thu 7 Jan'), findsOneWidget);
    expect(find.text('DBMS quiz'), findsOneWidget);
    expect(find.text('OS record'), findsNothing);
    await tapText(tester, 'Show all days');
    expect(find.text('OS record'), findsOneWidget);
    final fees = find.widgetWithText(ChoiceChip, 'Fees and bills');
    await tester.ensureVisible(fees);
    await settle(tester);
    await tester.tap(fees);
    await settle(tester);
    expect(find.text('OS record'), findsNothing);
    expect(find.text('Hostel fee'), findsOneWidget);
    final all = find.widgetWithText(ChoiceChip, 'All');
    await tester.ensureVisible(all);
    await settle(tester);
    await tester.tap(all);
    await settle(tester);
    expect(find.text('OS record'), findsOneWidget);
  });

  testWidgets('a swipe marks as done or removes, both with Undo', (
    tester,
  ) async {
    final radar = await openApp(tester, week);
    Deadline record() =>
        radar.deadlines.firstWhere((d) => d.title.toLowerCase() == 'os record');
    await tester.fling(find.text('OS record'), const Offset(300, 0), 1500);
    await settle(tester);
    expect(record().ticked, isTrue);
    expect(find.text('OS record'), findsNothing);
    await tapText(tester, 'Undo');
    expect(record().ticked, isFalse);
    await tester.fling(find.text('OS record'), const Offset(-300, 0), 1500);
    await settle(tester);
    expect(find.text('OS record'), findsNothing);
    expect(find.text('Removed from your list'), findsOneWidget);
    await tapText(tester, 'Undo');
    expect(find.text('OS record'), findsOneWidget);
  });

  testWidgets('a tick moves it to Done, and Undo brings it back', (
    tester,
  ) async {
    final radar = await openApp(tester, week);
    await tester.tap(find.byType(Checkbox).first);
    await settle(tester);
    expect(find.text('Overdue (1)'), findsNothing);
    final edits = await tester.runAsync(() => radar.store.edits('cse'));
    expect((edits!.single as Tick).ticked, isTrue);
    await tapText(tester, 'Undo');
    expect(find.text('Overdue (1)'), findsOneWidget);
    expect(await tester.runAsync(() => radar.store.edits('cse')), isEmpty);
  });

  testWidgets('a shared photo of a notice is read', (tester) async {
    final files = FakeFiles();
    final radar = await openApp(tester, [
      ('DBMS assignment due 8 Jan', at(4, 9), 'Priya'),
    ], files: files);
    files
      ..sent = photo('CIRCULAR\nOS record submission on 12 Jan 2027')
      ..share!();
    await settle(tester);
    expect(find.textContaining('OS record submission'), findsOneWidget);
    await shoot(tester, 'light-48-photo');
    await tapText(tester, 'Look for dates');
    expect(find.text('1 thing found in the photo'), findsOneWidget);
    expect(radar.deadlines, hasLength(2));

    // A photo without a notice brings nothing, and says so.
    files
      ..sent = photo('Good morning to all of you')
      ..share!();
    await settle(tester);
    await tapText(tester, 'Look for dates');
    expect(find.text('Nothing new was found in this text.'), findsOneWidget);
  });

  testWidgets('detail: who said what, undo and not a deadline', (tester) async {
    final radar = await openApp(tester, week);
    await tapText(tester, 'DBMS quiz');
    expect(find.text('“DBMS quiz preponed to 7 Jan”'), findsOneWidget);
    expect(find.text('Priya, yesterday, 6:42 pm'), findsOneWidget);
    await tapText(tester, 'Undo: back to Fri 8 Jan');
    final edits = await tester.runAsync(() => radar.store.edits('cse'));
    expect(edits!.single, isA<UndoChange>());
    expect(find.textContaining('Fri 8 Jan'), findsWidgets);
    expect(find.text('Undo: back to Fri 8 Jan'), findsNothing);
    await tapText(tester, 'This is wrong');
    await tapText(tester, 'It is not a deadline');
    expect(find.text('Radar'), findsWidgets);
    expect(find.text('DBMS quiz'), findsNothing);
  });

  testWidgets('change the date and remove nothing else', (tester) async {
    final radar = await openApp(tester, week);
    await tapText(tester, 'DBMS quiz');
    await tapText(tester, 'Change the date');
    await tapText(tester, 'Thu 7 Jan');
    await tapText(tester, '6');
    await tapText(tester, 'OK');
    await tapText(tester, 'Save date');
    final quiz = radar.deadlines.firstWhere((d) => d.title == 'DBMS quiz');
    expect(quiz.due, jan(6));
    expect(find.textContaining('Tomorrow'), findsOneWidget);
  });

  testWidgets('add by hand asks for what is missing', (tester) async {
    final radar = await openApp(tester, week);
    await tapText(tester, 'Add');
    await tapText(tester, 'Add deadline');
    expect(find.text('Write what is due'), findsOneWidget);
    expect(find.text('Choose the day it is due'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Lab fees');
    await tapText(tester, 'Choose the day');
    await tapText(tester, '12');
    await tapText(tester, 'OK');
    await tapText(tester, 'Add deadline');
    final added = radar.deadlines.firstWhere((d) => d.title == 'Lab fees');
    expect((added.due, added.groupId), (jan(12), classGroup.id));
  });

  testWidgets('a question is answered on the home screen', (tester) async {
    final radar = await openApp(tester, [
      ...week,
      ('DBMS assignment moved to 12 Jan', at(5, 9), 'Priya'),
    ]);
    final heading = find.text('Needs your answer (1)');
    await tester.scrollUntilVisible(heading, 200, scrollable: page.first);
    await tapText(tester, 'Choose an answer');
    await tapText(tester, 'DBMS assignment 1');
    expect(find.textContaining('All answered'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.textContaining('Needs your answer'), findsNothing);
    expect(
      radar.deadlines.firstWhere((d) => d.title == 'DBMS assignment 1').due,
      jan(12),
    );
    await tapText(tester, 'Undo');
    expect(find.text('Needs your answer (1)'), findsOneWidget);
  });

  testWidgets('from an empty app to a list: the whole import', (tester) async {
    final files = FakeFiles()..next = chatFile(export);
    await openApp(tester, null, files: files, now: at(15));
    await openImport(tester);
    await tapText(tester, 'Choose the file');
    expect(
      find.text('3 messages from Wed 13 Jan to Thu 14 Jan'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Import chat'));
    await settle(tester);
    expect(find.text('2 changes to your deadlines'), findsOneWidget);
    expect(find.text('New, due Sat 16 Jan'), findsOneWidget);
    await tapText(tester, 'See my deadlines');
    await openTab(tester, 'Week');
    expect(find.text('DBMS quiz'), findsOneWidget);
    expect(find.text('CSE-B'), findsOneWidget);

    // The same file again.
    files.next = chatFile(export);
    await openImport(tester);
    await tapText(tester, 'Choose the file');
    await tester.tap(find.widgetWithText(FilledButton, 'Import chat'));
    await settle(tester);
    expect(find.text('Your deadlines are already up to date.'), findsOneWidget);
    expect(find.text('0 new messages read.'), findsOneWidget);
  });

  testWidgets('a file of another group is not mixed in unseen', (tester) async {
    final files = FakeFiles();
    final radar = await openApp(tester, week, files: files);
    await openImport(tester);
    files.next = chatFile(export, name: 'WhatsApp Chat with Hostel.txt');
    await tapText(tester, 'Choose the file');
    // It goes into a group of its own, unless the student says otherwise.
    expect(find.widgetWithText(TextField, 'Hostel'), findsOneWidget);
    await tapText(tester, 'CSE-B');
    expect(find.textContaining('This file is from Hostel'), findsOneWidget);
    expect(find.text('Import into CSE-B anyway'), findsOneWidget);
    expect(
      await tester.runAsync(() => radar.store.messages('cse')),
      hasLength(week.length),
    );
  });

  testWidgets('a chat shared from WhatsApp opens the import', (tester) async {
    final files = FakeFiles()..sent = chatFile(export);
    await openApp(tester, week, files: files);
    expect(find.text('Which group is this?'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    files
      ..sent = chatFile(export)
      ..share!();
    await settle(tester);
    expect(find.text('Which group is this?'), findsOneWidget);
  });

  testWidgets('subjects: add, take one that was found, remove', (tester) async {
    final radar = await openApp(tester, [
      ('Physics assignment due 9 Jan', at(4, 9), 'Arun'),
      ('DS quiz on 8 Jan', at(4, 10), 'Arun'),
    ]);
    await openTab(tester, 'Sources');
    await tester.tap(find.bySemanticsLabel(RegExp('your subjects')));
    await settle(tester);
    final [name, short] = find.byType(TextField).evaluate().toList();
    await tester.enterText(find.byWidget(name.widget), 'Data Structures');
    await tester.enterText(find.byWidget(short.widget), 'DS, os');
    await tapText(tester, 'Add subject');
    expect(find.text('os is already used for OS'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'DS, DSA');
    await tapText(tester, 'Add subject');
    expect(
      radar.deadlines.map((d) => d.title),
      contains('Data Structures quiz'),
    );
    await tapText(tester, 'Physics');
    expect(radar.subjects.map((s) => s.name), contains('Physics'));
    expect(find.text('Found in your chats'), findsNothing);
    await tester.scrollUntilVisible(
      find.byTooltip('Remove DBMS'),
      200,
      scrollable: page.first,
    );
    await tester.tap(find.byTooltip('Remove DBMS'));
    await settle(tester);
    expect(radar.subjects.map((s) => s.name), isNot(contains('DBMS')));
    await shoot(tester, 'light-9-subjects');
  });

  testWidgets('something else than a chat changes nothing', (tester) async {
    final files = FakeFiles();
    await openApp(tester, week, files: files);
    await openImport(tester);
    files.next = chatFile('shopping list', name: 'notes.txt');
    await tapText(tester, 'Choose the file');
    expect(find.textContaining('Nothing was changed'), findsOneWidget);
    expect(find.text('Choose the file'), findsOneWidget);
  });

  testWidgets('asks for the day order when it is not clear', (tester) async {
    final files = FakeFiles();
    final radar = await openApp(tester, week, files: files);
    await openImport(tester);
    files.next = chatFile(
      '02/01/2027, 9:00 am - Arun: OS quiz on friday\n'
      '03/01/2027, 9:00 am - Arun: ok\n',
    );
    await tapText(tester, 'Choose the file');
    final button = find.widgetWithText(FilledButton, 'Import chat');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(find.text('Mon 1 Feb'), findsOneWidget);
    await tapText(tester, 'Sat 2 Jan');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await settle(tester);
    expect(radar.deadlines.firstWhere((d) => d.title == 'OS quiz').due, jan(8));
  });

  for (final (name, size, scale, brightness) in [
    ('light', const Size(411, 891), 1.0, Brightness.light),
    ('dark', const Size(411, 891), 1.0, Brightness.dark),
    ('large', const Size(320, 640), 2.0, Brightness.light),
  ]) {
    // Text that does not fit fails the test by itself.
    testWidgets('every screen fits: $name', (tester) async {
      final files = FakeFiles();
      await openApp(
        tester,
        [
          ...week,
          ('DBMS assignment moved to 12 Jan', at(5, 9), 'Priya'),
          ('OS quiz on 13 Jan', at(5, 9, 10), 'Arun'),
          ('OS quiz on 14 Jan', at(5, 9, 11), 'Priya'),
        ],
        files: files,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      await shoot(tester, '$name-1-home');
      for (var i = 0; i < (scale > 1 ? 12 : 3); i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -500));
        await tester.pumpAndSettle();
      }
      await shoot(tester, '$name-2-home-end');
      await tester.drag(find.byType(ListView).first, const Offset(0, 9000));
      await tester.pumpAndSettle();
      if (find.textContaining('See all').evaluate().isNotEmpty) {
        await tapText(tester, 'See all 2 questions');
        await shoot(tester, '$name-3-questions');
        await tester.pageBack();
        await settle(tester);
      }
      await openTab(tester, 'Week');
      await shoot(tester, '$name-12-week');
      final row = find.widgetWithText(DeadlineRow, 'DBMS quiz');
      await tester.scrollUntilVisible(row, 150, scrollable: page.first);
      await settle(tester);
      await tester.tap(row);
      await settle(tester);
      await shoot(tester, '$name-4-detail');
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);
      await shoot(tester, '$name-5-add');
      await tester.pageBack();
      await settle(tester);
      await openTab(tester, 'Sources');
      await shoot(tester, '$name-13-sources');
      final shelf = find.bySemanticsLabel(RegExp('your subjects'));
      await tester.scrollUntilVisible(shelf, 200, scrollable: page.first);
      await settle(tester);
      await tester.tap(shelf);
      await settle(tester);
      await shoot(tester, '$name-9-subjects');
      await tester.pageBack();
      await settle(tester);
      await openTab(tester, 'Alarms');
      await shoot(tester, '$name-14-alarms');
      await openTab(tester, 'Done');
      await shoot(tester, '$name-10-done');
      await openTab(tester, 'Notices');
      await shoot(tester, '$name-11-nothing');
      await openTab(tester, 'Radar');
      await tester.tap(find.byIcon(Icons.upload_file_outlined));
      await settle(tester);
      await shoot(tester, '$name-6-import');
      files.next = chatFile(export, name: 'WhatsApp Chat with Hostel.txt');
      await tapText(tester, 'Choose the file');
      await tapText(tester, 'CSE-B');
      await shoot(tester, '$name-7-confirm');
      await tapText(tester, 'Import into CSE-B anyway');
      await shoot(tester, '$name-8-summary');
    });
  }

  testWidgets('the empty app fits', (tester) async {
    final radar = await openApp(tester, null);
    expect((await tester.runAsync(radar.store.groups))!.single.id, ownGroup.id);
    expect(find.text('Add a deadline by hand'), findsOneWidget);
    await shoot(tester, 'light-0-empty');
  });

  test('the internet is only there for new versions of the app', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    // The build checks the list of permissions. Without these the reader of
    // photos cannot tell Google how it is used.
    expect(
      RegExp('<[^>]*(?:datatransport|ACCESS_NETWORK_STATE)[^>]*>')
          .allMatches(manifest)
          .map((m) => m[0]),
      allOf(hasLength(4), everyElement(contains('tools:node="remove"'))),
    );
    final users = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            RegExp('HttpClient|Socket|https?:').hasMatch(f.readAsStringSync()))
          f.uri.pathSegments.last,
    ];
    expect(users, ['releases.dart']);
  });

  testWidgets('what is like the removed is marked, one tap corrects it', (
    tester,
  ) async {
    const marked = 'Zeta group\nCricket practice trials on 28 Jan';
    final radar = await openApp(tester, [
      for (var i = 0; i < 22; i++) (choiceText(i), at(1, 1 + i), 'Arun'),
      (marked, at(4, 9), 'Priya'),
    ]);
    Deadline item() => radar.deadlines.singleWhere(
      (d) => radar.message(d.groupId, d.messageIds.first)?.text == marked,
    );
    Future<void> choose(int from, int to) async {
      for (var i = from; i < to; i++) {
        final d = radar.deadlines.singleWhere(
          (d) => d.messageIds.contains(
            messageId('cse', at(1, 1 + i), choiceText(i)),
          ),
        );
        // As a tap does, which waits for nothing.
        unawaited(i.isEven ? radar.dismiss(d) : radar.tick(d, true));
        await settle(tester);
      }
    }

    await choose(0, 19);
    expect(find.text('Probably not for you'), findsNothing);
    await choose(19, 22);
    expect(item().flags, contains(DeadlineFlag.unlikely));
    expect(find.text('Probably not for you'), findsWidgets);
    await shoot(tester, 'unlikely_home');
    await tapText(tester, 'Cricket practice trials');
    expect(find.text('Probably not for you'), findsOneWidget);
    await shoot(tester, 'unlikely_detail');
    await tapText(tester, 'This matters to me');
    expect(find.text('Probably not for you'), findsNothing);
    expect(item().flags, isNot(contains(DeadlineFlag.unlikely)));
    expect(item().status, DeadlineStatus.open);
  });
}

/// What was said as number [i] in the test of the mark.
String choiceText(int i) =>
    '${i.isEven ? 'Cricket practice trials' : 'Placement talk'} '
    '${String.fromCharCode(97 + i) * 4} on ${7 + i} Jan';
