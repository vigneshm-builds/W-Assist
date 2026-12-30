import 'dart:convert';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/reminders.dart';
import 'package:deadline_radar/data/backup.dart';
import 'package:deadline_radar/data/edit_codec.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

const _gmail = 'com.google.android.gm';

void main() {
  setUpAll(loadFonts);

  Future<Rig> filled() async {
    final rig = await Rig.start(at(5, 10));
    await rig.radar.service.update(
      'cse',
      imported: [
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say('OS quiz on 12 Jan', at(4, 10)),
      ],
    );
    await rig.load();
    final radar = rig.radar;
    await radar.setMailApp(_gmail, true);
    rig.phone.hear(
      'Semester fee\nPay the fee before 9 Jan.',
      at(5, 9),
      by: 'Office',
      group: mailGroupId(_gmail, 'me@college.edu'),
    );
    await rig.refresh();
    Deadline of(String title) =>
        radar.deadlines.firstWhere((d) => d.title.contains(title));
    await radar.tick(of('OS'), true);
    await radar.setDate(of('DBMS'), jan(9));
    await radar.rename('cse', of('DBMS').id, 'The long one');
    await radar.add('own', 'Buy “lab” coat', jan(10));
    await radar.teachWord('zindle', 'tomorrow');
    await radar.setSender('Shop', SenderRule.never);
    await radar.setTimes(const ReminderTimes(evening: 20 * 60));
    await radar.synced;
    return rig;
  }

  test('a restored backup gives the same list on another phone', () async {
    final old = await filled();
    addTearDown(() => old.store.close());
    final file = (await old.radar.backup()).write();

    final fresh = await Rig.start(at(5, 11));
    addTearDown(() => fresh.store.close());
    await fresh.radar.service.update(
      'cse',
      imported: [say('Maths quiz 7 Jan', at(4))],
    );
    await fresh.load();
    await fresh.radar.restore(Backup.read(file));
    await fresh.radar.synced;

    expect(fresh.radar.deadlines, old.radar.deadlines);
    expect(fresh.radar.deadlines, hasLength(4));
    expect(fresh.radar.words, old.radar.words);
    expect(fresh.radar.senders, old.radar.senders);
    expect(fresh.radar.mailApps, {_gmail});
    expect(fresh.radar.times.evening, 20 * 60);
    expect(
      [for (final s in fresh.radar.subjects) s.name],
      [for (final s in old.radar.subjects) s.name],
    );
    expect(await fresh.store.edits('cse'), await old.store.edits('cse'));
    // The reminders are those of the restored list, and none is missing.
    final titles = {for (final p in await fresh.alerts.pending()) p.title};
    expect(titles, contains('The long one'));
    expect(titles.where((t) => t.contains('Maths')), isEmpty);
    // Undo still works on what came from the file.
    final d = fresh.radar.deadlines.firstWhere(
      (d) => d.title == 'The long one',
    );
    await fresh.radar.setDate(d, jan(11));
    await fresh.radar.takeBack('cse');
    expect(fresh.radar.deadline(d.id)!.due, jan(9));
  });

  test('what one phone told is not in the file', () async {
    final rig = await filled();
    addTearDown(() => rig.store.close());
    await rig.store.setSetting('told', [1, 2]);
    await rig.store.setSetting('reading', true);
    final settings = (await rig.radar.backup()).settings;
    expect(settings.keys, isNot(contains('told')));
    expect(settings.keys, isNot(contains('reading')));
    expect(settings.keys, contains('reminders'));
  });

  test('a file that is no whole backup is refused', () async {
    final rig = await filled();
    addTearDown(() => rig.store.close());
    final good = (await rig.radar.backup()).write();
    final json = jsonDecode(good) as Map<String, Object?>;
    String broken(void Function(Map<String, dynamic> tables) change) {
      final copy = jsonDecode(good) as Map<String, dynamic>;
      change(copy['tables'] as Map<String, dynamic>);
      return jsonEncode(copy);
    }

    for (final (text, says) in [
      ('', 'not a Deadline Radar backup'),
      ('hello', 'not a Deadline Radar backup'),
      ('[1]', 'not a Deadline Radar backup'),
      ('{"app":"Other","version":1}', 'not a Deadline Radar backup'),
      (good.substring(0, good.length ~/ 2), 'damaged'),
      (jsonEncode({...json, 'version': 2}), 'newer version'),
      (broken((t) => t.remove('edit')), 'damaged'),
      (broken((t) => (t['chat_group'] as List).clear()), 'damaged'),
      (broken((t) => (t['message'] as List).first['sent_at'] = 'x'), 'damaged'),
      (broken((t) => (t['edit'] as List).first['json'] = '{}'), 'damaged'),
    ]) {
      expect(
        () => Backup.read(text),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains(says),
          ),
        ),
        reason: says,
      );
    }
    expect(Backup.read(good).write(), good);
  });

  test('an edit of every kind goes through a backup', () async {
    final rig = await filled();
    addTearDown(() => rig.store.close());
    final edits = <StudentEdit>[
      Tick(madeAt: at(5), deadlineId: 'a#0', ticked: true),
      UndoChange(madeAt: at(5), deadlineId: 'a#0', messageId: 'b'),
      Dismiss(madeAt: at(5), deadlineId: 'a#0'),
      AnswerDate(madeAt: at(5), questionId: 'a#0?', due: jan(9, 5)),
    ];
    for (final e in edits) {
      await rig.store.addEdit('own', e);
    }
    final file = Backup.read((await rig.radar.backup()).write());
    final kept = [
      for (final row in file.tables['edit']!)
        editFromJson((jsonDecode(row['json']! as String) as Map).cast()),
    ];
    expect(kept, containsAll(edits));
  });

  testWidgets('saved in the settings, restored in an empty app', (
    tester,
  ) async {
    final files = FakeFiles();
    final radar = await openApp(tester, [
      ('DBMS quiz on 8 Jan', at(4, 9), 'Priya'),
    ], files: files);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Save a backup');
    await shoot(tester, 'backup-1-save');
    await tapText(tester, 'Choose a place');
    expect(find.text('Backup saved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tapText(tester, 'Delete all data');
    await tapText(tester, 'Delete all');
    expect(radar.deadlines, isEmpty);
    await shoot(tester, 'backup-2-empty');
    await tapText(tester, 'Restore a backup');
    await shoot(tester, 'backup-3-restore');
    await tapText(tester, 'Restore');
    expect(find.text('DBMS quiz'), findsOneWidget);
    // A wrong file changes nothing.
    files.saved = utf8.encode('something else');
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Restore a backup');
    expect(
      find.text('This file is not a Deadline Radar backup.'),
      findsOneWidget,
    );
    expect(radar.deadlines, hasLength(1));
  });
}
