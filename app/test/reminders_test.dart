import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/buttons.dart';
import 'package:deadline_radar/core/reminders.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'helpers.dart';

void main() {
  late Rig rig;

  Future<void> begin(List<String> texts, {DateTime? now}) async {
    rig = await Rig.start(now ?? at(4, 10));
    addTearDown(rig.store.close);
    var minute = 0;
    for (final text in texts) {
      rig.phone.hear(text, at(4, 9, minute++));
    }
    await rig.load();
  }

  test('without a time: the evening before and at 8 on the day', () async {
    await begin(['DBMS assignment due 8 Jan']);
    expect(rig.times, [at(7, 19), at(8, 8)]);
    expect(rig.alerts.waiting.values.map((r) => r.body), [
      'Due tomorrow, Fri 8 Jan.',
      'Due today, Fri 8 Jan.',
    ]);
  });

  test('with a time: the evening before and 3 hours before', () async {
    await begin(['DBMS assignment due 8 Jan 5 pm']);
    expect(rig.times, [at(7, 19), at(8, 14)]);
  });

  test('3 hours before half past one at night', () async {
    await begin(['DBMS assignment due 8 Jan 1:30 am']);
    expect(rig.times, [at(7, 19), at(7, 22, 30)]);
  });

  test('a moved deadline drops its old reminders', () async {
    await begin(['DBMS assignment due 8 Jan']);
    rig.phone.hear('DBMS assignment moved to 12 Jan', at(4, 11));
    await rig.refresh();
    expect(rig.times, [at(11, 19), at(12, 8)]);
  });

  test('what the group cancelled is quiet, also in the status bar', () async {
    await begin(['DBMS assignment due 8 Jan']);
    rig.now = at(7, 19, 1);
    rig.alerts.passTime(rig.now);
    expect(rig.alerts.inBar, hasLength(1));
    rig.phone.hear('DBMS assignment cancelled', at(7, 19, 1));
    await rig.refresh();
    expect(rig.times, isEmpty);
    expect(rig.alerts.inBar, isEmpty);
  });

  test('ticked and dismissed ones are quiet, and back after undo', () async {
    await begin(['DBMS assignment due 8 Jan']);
    await rig.radar.tick(rig.radar.deadlines.single, true);
    await rig.radar.synced;
    expect(rig.times, isEmpty);
    await rig.radar.takeBack('cse');
    await rig.radar.synced;
    expect(rig.times, hasLength(2));
    await rig.radar.dismiss(rig.radar.deadlines.single);
    await rig.radar.synced;
    expect(rig.times, isEmpty);
  });

  test('every date in question is reminded for', () async {
    await begin([
      'DBMS assignment due 8 Jan',
      'OS assignment due 12 Jan',
      'assignment moved to 6 Jan',
    ]);
    expect(rig.radar.questions, isNotEmpty);
    await rig.radar.setTimes(const ReminderTimes(isOneSummary: false));
    await rig.radar.synced;
    expect(rig.times, containsAll([at(5, 19), at(6, 8), at(7, 19), at(8, 8)]));
    expect(rig.alerts.waiting.values.first.body, contains('not certain'));
  });

  test('a cancelled deadline with an open question is reminded for', () {
    final d = Deadline(
      id: 'x',
      groupId: 'cse',
      topic: const Topic(
        subject: 'DBMS',
        unknownSubject: null,
        kind: TaskKind.quiz,
        number: null,
      ),
      title: 'DBMS quiz',
      due: jan(8),
      status: DeadlineStatus.cancelled,
      ticked: false,
      flags: const {},
      reminderDates: [jan(8)],
      history: const [],
      messageIds: const {'x'},
      revision: 0,
    );
    const times = ReminderTimes();
    expect(remindersFor(d, times, isAsked: false), isEmpty);
    expect(remindersFor(d, times, isAsked: true), hasLength(2));
  });

  test('a big one is told a week and three days before as well', () async {
    await begin(['OS exam on 14 Jan at 10 am', 'DBMS assignment due 14 Jan']);
    final exam = rig.radar.deadlines.firstWhere((d) => d.title == 'OS exam');
    List<DateTime> of(Deadline d) => [
      for (final r in rig.radar.remindersAhead(d)) r.at,
    ];
    expect(of(exam), [at(7, 19), at(11, 19), at(13, 19), at(14, 7)]);
    expect(
      rig.alerts.waiting.values.firstWhere((r) => r.at == at(7, 19)).body,
      'Due Thu 14 Jan, 10 am.',
    );
    final small = rig.radar.deadlines.firstWhere((d) => d != exam);
    expect(of(small), [at(13, 19), at(14, 8)]);

    // Turned off for this one, or for all.
    await rig.radar.setOff(exam, {ReminderKind.week});
    expect(of(exam), hasLength(3));
    await rig.radar.setTimes(const ReminderTimes(isEarly: false));
    expect(of(exam), [at(13, 19), at(14, 7)]);
    await rig.radar.synced;
    expect(rig.times, isNot(contains(at(11, 19))));
  });

  test('a big one that is read late gets what is still ahead', () async {
    await begin(['OS exam on 8 Jan']);
    expect(rig.times, [at(5, 19), at(7, 19), at(8, 8)]);
    expect(rig.alerts.inBar, isEmpty);
  });

  test('settings from before the early reminders have them on', () {
    final times = ReminderTimes.fromJson({
      'evening': null,
      'hours': 2,
      'morning': 480,
      'summary': false,
    });
    expect(times.isEarly, isTrue);
    expect(times.early, 19 * 60);
    expect(ReminderTimes.fromJson(times.toJson()).evening, isNull);
  });

  test('a late reminder is kept, a lost one shown, neither twice', () async {
    await begin(['DBMS assignment due 8 Jan']);
    // Android is a little late with it.
    rig.now = at(7, 19, 10);
    await rig.refresh();
    expect(rig.times, [at(7, 19), at(8, 8)]);
    expect(rig.alerts.inBar, isEmpty);
    // It never came.
    rig.now = at(7, 22);
    await rig.refresh();
    expect(rig.times, [at(8, 8)]);
    expect(rig.alerts.inBar, hasLength(1));
    rig.alerts.inBar.clear();
    await rig.refresh();
    expect(rig.alerts.inBar, isEmpty);
  });

  test('read when its reminders are over: told at once, only once', () async {
    await begin(['DBMS quiz on 4 Jan 12 pm']);
    expect(rig.alerts.inBar.values.single.body, 'Due today, Mon 4 Jan, 12 pm.');
    rig.alerts.inBar.clear();
    await rig.refresh();
    rig.open();
    await rig.load();
    expect(rig.alerts.inBar, isEmpty);
  });

  test('no second word for a reminder that came at its time', () async {
    await begin(['DBMS quiz on 4 Jan 5 pm']);
    expect(rig.times, [at(4, 14)]);
    rig.now = at(4, 15);
    rig.alerts.passTime(rig.now);
    rig.alerts.inBar.clear();
    await rig.refresh();
    expect(rig.alerts.inBar, isEmpty);
  });

  test('with notifications off it is told once they are on', () async {
    rig = await Rig.start(at(4, 10));
    addTearDown(rig.store.close);
    rig.alerts.allowed = false;
    rig.phone.hear('DBMS quiz on 4 Jan 12 pm', at(4, 9));
    await rig.load();
    expect(rig.alerts.inBar, isEmpty);
    rig.alerts.allowed = true;
    await rig.refresh();
    expect(rig.alerts.inBar, hasLength(1));
  });

  test('only the next 14 days are set, and topped up later', () async {
    await begin(['DBMS assignment due 25 Jan']);
    expect(rig.times, isEmpty);
    rig.now = at(12, 9);
    await rig.refresh();
    expect(rig.times, [at(24, 19), at(25, 8)]);
  });

  test('what is due on one day is told in one the evening before', () async {
    await begin(['DBMS assignment due 8 Jan', 'OS quiz on 8 Jan 5 pm']);
    expect(rig.times, [at(8, 8), at(8, 14)]);
    final summary = rig.alerts.summaries.values.single;
    expect(summary.at, at(7, 19));
    expect(summary.title, '2 due tomorrow');
    expect(summary.body, contains('OS quiz: Due tomorrow, Fri 8 Jan, 5 pm.'));

    // With one of them done, the other has its own again.
    final [first, _] = rig.radar.deadlines;
    await rig.radar.tick(first, true);
    await rig.radar.synced;
    expect(rig.alerts.summaries, isEmpty);
    expect(rig.times, contains(at(7, 19)));
    await rig.radar.tick(rig.radar.deadline(first.id)!, false);
    await rig.radar.synced;
    expect(rig.alerts.summaries, hasLength(1));

    // Told once: nothing more is said when that evening is over.
    rig.now = at(7, 19, 5);
    await rig.refresh();
    await rig.load();
    expect(rig.alerts.inBar, isEmpty);

    await rig.radar.setTimes(const ReminderTimes(isOneSummary: false));
    await rig.radar.synced;
    expect(rig.alerts.inBar, isEmpty);
  });

  test('mails to check are told on the evening of their day', () async {
    await begin(['DBMS assignment due 5 Jan']);
    await rig.radar.setMailApp('com.google.android.gm', true);
    rig.phone.hear(
      'Hello\nHow are you?',
      at(4, 11),
      by: 'Arun',
      group: mailGroupId('com.google.android.gm', 'me@gmail.com'),
    );
    rig.now = at(4, 12);
    await rig.refresh();
    final summary = rig.alerts.summaries.values.single;
    expect(summary.title, '1 due tomorrow, 1 mail to check');
    expect(summary.at, at(4, 19));
    // Not again the evening after.
    rig.now = at(4, 20);
    await rig.refresh();
    expect(
      rig.alerts.summaries.values.where((s) => s.at.isAfter(rig.now)),
      isEmpty,
    );
  });

  test('the times can be changed for all and for one', () async {
    await begin(['DBMS assignment due 8 Jan', 'OS quiz on 9 Jan 5 pm']);
    await rig.radar.setTimes(
      const ReminderTimes(evening: 20 * 60, hoursBefore: 1, morning: null),
    );
    await rig.radar.synced;
    expect(rig.times, [at(7, 20), at(8, 20), at(9, 16)]);
    final dbms = rig.radar.deadlines.firstWhere((d) => d.due == jan(8));
    await rig.radar.setOff(dbms, {ReminderKind.evening});
    await rig.radar.synced;
    expect(rig.times, [at(8, 20), at(9, 16)]);
    rig.open();
    await rig.load();
    expect(rig.times, [at(8, 20), at(9, 16)]);
    expect(rig.radar.times.hoursBefore, 1);
  });

  group('the buttons', () {
    Future<void> press(String action) async {
      final r = rig.alerts.inBar.values.single;
      await pressButton(
        Tapped(id: r.id, action: action, payload: Tapped.payloadOf(r.payload)),
        store: rig.store,
        alerts: rig.alerts,
        now: rig.now,
      );
      rig.alerts.inBar.clear();
    }

    setUp(() async {
      await begin(['DBMS assignment due 8 Jan']);
      rig.now = at(7, 19, 5);
      rig.alerts.passTime(rig.now);
    });

    test('Done ticks it, without the app', () async {
      await press(doneAction);
      expect(rig.times, isEmpty);
      await rig.refresh();
      expect(rig.radar.deadlines.single.ticked, isTrue);
      expect(rig.times, isEmpty);
    });

    test('Remind me in 1 hour stays through an update', () async {
      await press(laterAction);
      await rig.refresh();
      expect(rig.times, [at(7, 20, 5), at(8, 8)]);
      rig.phone.hear('DBMS assignment moved to 12 Jan', at(7, 19, 30));
      await rig.refresh();
      expect(rig.times, [at(11, 19), at(12, 8)]);
    });
  });
}
