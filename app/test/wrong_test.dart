import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/data/edit_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _gmail = 'com.google.android.gm';
final _account = mailGroupId(_gmail, 'me@college.edu');

void main() {
  setUpAll(loadFonts);

  test('a correction survives being stored', () {
    for (final edit in [
      Rename(madeAt: at(4), id: 'a#0', title: 'Lab “A”'),
      PickSummary(
        madeAt: at(4),
        messageId: 'a',
        sender: 'Office',
        wanted: const ['pay the fee'],
        unwanted: const [],
      ),
    ]) {
      expect(editFromJson(editToJson(edit)), edit);
    }
  });

  testWidgets('a wrong name: the subject is learned, Undo forgets it', (
    tester,
  ) async {
    final radar = await openApp(tester, [
      ('Zorp assignment 2 due 8 Jan', at(4, 9), 'Priya'),
      ('Zorp quiz on 12 Jan', at(4, 10), 'Priya'),
    ]);
    await tapText(tester, 'Zorp assignment 2');
    await tapText(tester, 'This is wrong');
    await shoot(tester, 'wrong-1-sheet');
    await tapText(tester, 'The name');
    await tapText(tester, 'Maths');
    expect(find.text('Maths assignment 2'), findsOneWidget);
    expect(find.text('From now on “Zorp” means Maths.'), findsOneWidget);
    await shoot(tester, 'wrong-2-name');
    await tapText(tester, 'Save name');
    expect(find.text('Maths assignment 2'), findsOneWidget);
    expect({for (final d in radar.deadlines) d.topic.subject}, {'Maths'});
    // The name follows from the subject: no edit was needed.
    expect(await tester.runAsync(() => radar.store.edits('cse')), isEmpty);
    await tapText(tester, 'Undo');
    expect({for (final d in radar.deadlines) d.topic.subject}, {null});
    expect(radar.subjects.expand((s) => s.aliases), ['database']);
  });

  testWidgets('a name of one\'s own holds, also in reminders', (tester) async {
    final alerts = FakeAlerts();
    final radar = await openApp(tester, [
      ('DBMS quiz on 8 Jan', at(4, 9), 'Priya'),
    ], alerts: alerts);
    await tapText(tester, 'DBMS quiz');
    await tapText(tester, 'This is wrong');
    await tapText(tester, 'The name');
    await tester.enterText(find.byType(TextField), 'Unit 3 test');
    await tapText(tester, 'Save name');
    await tester.runAsync(() => radar.synced);
    expect(radar.deadlines.single.title, 'Unit 3 test');
    expect({for (final p in await alerts.pending()) p.title}, {'Unit 3 test'});
    await tapText(tester, 'Undo');
    expect(radar.deadlines.single.title, 'DBMS quiz');
  });

  testWidgets('a wrong date teaches a word for a day', (tester) async {
    final radar = await openApp(tester, [
      ('DBMS quiz on 8 Jan', at(3, 9), 'Priya'),
      ('DBMS assignment 2 due 14 Jan, draft zindle', at(4, 9), 'Priya'),
    ]);
    await tapText(tester, 'DBMS assignment 2');
    await tapText(tester, 'This is wrong');
    await tapText(tester, 'The date');
    await tapText(tester, 'Thu 14 Jan');
    await tapText(tester, '5');
    await tapText(tester, 'OK');
    await tapText(tester, 'Save date');
    await tapText(tester, 'zindle');
    await shoot(tester, 'wrong-3-word');
    await tapText(tester, 'Remember it');
    expect(radar.words, {'zindle': 'tomorrow'});
    await tester.runAsync(
      () => radar.service.update(
        'cse',
        imported: [say('OS record submit zindle', at(5, 9))],
      ),
    );
    await tester.runAsync(radar.load);
    await settle(tester);
    expect(
      radar.deadlines.singleWhere((d) => d.topic.subject == 'OS').due,
      jan(6),
    );
  });

  testWidgets('a wrong summary: the picked sentence, and the next mail', (
    tester,
  ) async {
    final phone = FakePhone();
    final radar = await openApp(tester, [
      ('DBMS quiz on 8 Jan', at(3, 9), 'Priya'),
    ], phone: phone);
    void hear(int locker, int hour) => phone.hear(
      'Results published\nYour locker $locker was opened again. The canteen menu '
      'has changed. A new shelf stands in room $locker.',
      at(5, hour),
      by: 'Warden',
      group: _account,
    );
    await radar.setMailApp(_gmail, true);
    hear(41, 8);
    await radar.refresh();
    await settle(tester);
    await openTab(tester, 'Important');
    await tapText(tester, 'Results published');
    await tapText(tester, 'This is wrong');
    await tapText(tester, 'The summary');
    await shoot(tester, 'wrong-4-summary');
    for (final box in tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    )) {
      if (box.value!) await tapText(tester, (box.title! as Text).data!);
    }
    await tapText(tester, 'A new shelf stands in room 41.');
    await tapText(tester, 'Save summary');
    expect(find.text('A new shelf stands in room 41.'), findsOneWidget);
    hear(87, 9);
    await radar.refresh();
    String next() => radar.summaryOfFinding(
      radar.important.firstWhere((f) => f.at == at(5, 9)),
    );
    expect(next(), contains('A new shelf stands in room 87.'));
    expect(next(), isNot(contains('locker')));
    expect(radar.pickedSenders, {'Warden'});
    await radar.forgetPicks('Warden');
    expect(radar.pickedSenders, isEmpty);
    expect(next(), contains('locker'));
  });
}
