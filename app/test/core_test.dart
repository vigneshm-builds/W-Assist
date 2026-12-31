import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/changes.dart';
import 'package:deadline_radar/core/choices.dart';
import 'package:deadline_radar/core/home_list.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:deadline_radar/core/wording.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Deadline item(
  String title,
  DueDate due, {
  bool ticked = false,
  DeadlineStatus status = DeadlineStatus.open,
  Set<DeadlineFlag> flags = const {},
}) => Deadline(
  id: title,
  groupId: classGroup.id,
  topic: const Topic(
    subject: null,
    kind: null,
    number: null,
    unknownSubject: null,
  ),
  title: title,
  due: due,
  status: status,
  ticked: ticked,
  flags: flags,
  reminderDates: [due],
  history: const [],
  messageIds: const {},
  revision: 0,
);

void main() {
  test('dates in words', () {
    final now = at(8, 10);
    expect(dueInWords(jan(8, 17), now), 'Fri 8 Jan, 5 pm');
    expect(dayInWords(DateTime(2028, 1, 8), now), 'Sat 8 Jan 2028');
    expect([0, 725, 750].map(timeInWords), ['12 am', '12:05 pm', '12:30 pm']);
    expect([8, 9, 7, 13, 3].map((d) => howLong(DateTime(2027, 1, d), now)), [
      'Today',
      'Tomorrow',
      'Yesterday',
      'In 5 days',
      '5 days ago',
    ]);
    expect(momentInWords(at(8, 6, 5), now), 'today, 6:05 am');
  });

  test('each deadline is in its section', () {
    final now = at(8, 10);
    final sections = sectionsOf([
      item('late', jan(7)),
      item('this morning', jan(8, 9)),
      item('today', jan(8)),
      item('tonight', jan(8, 17)),
      item('next week', jan(14)),
      item('later', jan(15)),
      item('long ago', DueDate(day: DateTime(2026, 12, 1), minuteOfDay: null)),
      item('ticked', jan(9), ticked: true),
      item('off', jan(9), status: DeadlineStatus.cancelled),
      item('chat', jan(9), status: DeadlineStatus.dismissed),
      item('no date yet', jan(6), flags: {DeadlineFlag.postponedNoDate}),
      // Nobody missed it, so it is gone once it is over.
      item('see you', jan(7), flags: {DeadlineFlag.casual}),
    ], now);
    expect(
      sections.map((s, list) => MapEntry(s, [for (final d in list) d.id])),
      {
        Section.overdue: ['late', 'this morning'],
        Section.nextDays: ['tonight', 'today', 'next week'],
        Section.later: ['no date yet', 'later'],
        Section.earlier: ['long ago'],
        Section.done: ['ticked'],
        Section.cancelled: ['off'],
      },
    );
  });

  test('the group name comes from the file name', () {
    expect(groupNameOf('WhatsApp Chat with CSE-B.txt'), 'CSE-B');
    expect(groupNameOf('WhatsApp Chat with CSE-B (1).zip'), 'CSE-B');
    expect(groupNameOf('WhatsApp Chat - CSE B.zip'), 'CSE B');
    expect(groupNameOf('notes.txt'), isNull);
  });

  group('with a chat', () {
    late Radar radar;
    var now = at(4, 12);
    setUp(() async {
      now = at(4, 12);
      radar = await openRadar(() => now);
    });
    tearDown(() => radar.store.close());

    Future<void> hear(List<ChatMessage> messages) async {
      await radar.service.update(classGroup.id, imported: messages);
      await radar.load();
    }

    Deadline named(String title) =>
        radar.deadlines.firstWhere((d) => d.title == title);

    test('tick, date, dismiss, undo and take back', () async {
      await hear([
        say('DBMS quiz on 8 Jan', at(4)),
        say('DBMS quiz preponed to 7 Jan', at(4, 10), by: 'Priya'),
        say('OS record due 11 Jan', at(4, 11)),
      ]);
      expect(movedFrom(named('DBMS quiz')), jan(8));
      await radar.undo(named('DBMS quiz'), undoable(named('DBMS quiz'))!);
      expect(named('DBMS quiz').due, jan(8));
      expect(undoable(named('DBMS quiz')), isNull);
      await radar.setDate(named('OS record'), jan(9, 17));
      expect(named('OS record').due, jan(9, 17));
      await radar.tick(named('OS record'), true);
      expect(sectionOf(named('OS record'), now), Section.done);
      await radar.takeBack(classGroup.id);
      expect(sectionOf(named('OS record'), now), Section.nextDays);
      await radar.dismiss(named('OS record'));
      expect(radar.deadlines.map((d) => d.title), ['DBMS quiz']);
    });

    test('what is added by hand can be moved by a message', () async {
      await hear([say('hi', at(4))]);
      await radar.add(classGroup.id, 'OS record', jan(11));
      expect(named('OS record').due, jan(11));
      await hear([say('OS record preponed to 9 Jan', at(4, 13))]);
      expect(named('OS record').due, jan(9));
    });

    test('old questions are hidden', () async {
      await hear([
        say('DBMS assignment 1 due 8 Jan', at(4)),
        say('DBMS assignment 2 due 9 Jan', at(4)),
        say('DBMS assignment moved to 12 Jan', at(4, 10)),
      ]);
      expect(radar.questions, isNotEmpty);
      now = at(19);
      expect(radar.questions, isNotEmpty);
      now = at(20);
      expect(radar.questions, isEmpty);
    });

    test('a word the app does not know can become a subject', () async {
      await hear([
        say('OS assignment due 9 Jan', at(4)),
        say('CNS assignment due 11 Jan', at(4, 10)),
      ]);
      for (final asked in radar.questions) {
        for (final choice in choicesFor(asked, now)) {
          if (choice.newSubject == null) continue;
          expect(await radar.answer(asked, choice), isTrue);
          expect(
            (await radar.store.subjects()).map((s) => s.name),
            contains(choice.newSubject),
          );
        }
      }
    });

    test('an import shows a date that was missed before an own one', () async {
      await hear([say('DBMS quiz on 8 Jan', at(4))]);
      await radar.setDate(named('DBMS quiz'), jan(11));
      final file = await radar.read(
        'WhatsApp Chat with CSE-B.txt',
        '04/01/2027, 9:00 am - Arun: DBMS quiz on 8 Jan\n'
                '04/01/2027, 11:30 am - Priya: DBMS quiz preponed to 7 Jan\n'
            .codeUnits,
      );
      expect((file.groupName, file.messages), ('CSE-B', 2));
      final result = await radar.import(
        file,
        await radar.chooseGroup('CSE-B'),
        dayFirst: true,
      );
      expect(result.added, 1);
      final isAsked = radar.questions.any((a) => datesOf(a).contains(jan(7)));
      final isShown =
          result.missed.any((m) => m.said == jan(7)) ||
          result.changes.any(
            (c) => c.kind == ChangeKind.earlier && c.after == jan(7),
          );
      expect(isAsked || isShown, isTrue);
    });
  });

  test('every choice that is offered settles its question', () async {
    // A line is "day hour text", "!" when Priya says it, "=" when the student
    // sets the date to the 11th.
    const chats = [
      '4 8 DBMS quiz on 8 Jan|4 9 DBMS quiz moved to 7 Jan|'
          '4 9 !DBMS quiz moved to 9 Jan',
      '4 8 DBMS assignment 1 due 8 Jan|4 9 DBMS assignment 2 due 9 Jan|'
          '4 10 DBMS assignment moved to 12 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 OS quiz on 9 Jan|4 10 quiz moved to 12 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 OS record due 9 Jan|4 10 moved to 12 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 DBMS quiz cancelled|4 10 DBMS quiz on 9 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 DBMS quiz cancelled|'
          '4 10 DBMS quiz moved to 9 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 OS quiz on 9 Jan|4 10 quiz cancelled',
      '4 8 DBMS quiz on 8 Jan|4 9 CNS quiz on 9 Jan|4 10 CNS moved to 12 Jan',
      '4 8 DBMS assignment due 8 Jan|4 9 deadline extended by 2 days',
      '4 8 DBMS assignment due 8 Jan|4 9 OS record due 8 Jan|'
          '4 10 extended by 2 days',
      '4 8 OS record due 6/7|4 9 OS record moved to next friday',
      '4 8 moved to 12 Jan',
      '4 8 Maths assignment due 9 Jan|4 9 Maths assignment 2 due 9 Jan|'
          '4 10 Maths assignment extended to monday',
      '1 8 DBMS assignment due 3 Jan|5 8 DBMS assignment extended to 9 Jan',
      '1 8 DBMS assignment due 4 Jan|1 9 OS record due 4 Jan|'
          '5 8 deadline extended to 9 Jan',
      '4 8 DBMS quiz on 8 Jan|=|5 8 DBMS quiz moved to 7 Jan',
      '4 8 DBMS quiz on 8 Jan|=|5 8 DBMS quiz cancelled',
      '4 8 DBMS quiz on 8 Jan|=|5 8 DBMS quiz moved to 9 Jan or 12 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 DSA moved to 12 Jan',
      '4 8 DBMS quiz on 8 Jan|4 9 ML assignment moved to 12 Jan',
    ];
    final now = at(5, 9);
    final kinds = <QuestionKind>{};
    final refused = <String>[];

    Future<Radar> start(String chat) async {
      final radar = await openRadar(() => now);
      for (final line in chat.split('|')) {
        if (line == '=') {
          await radar.load();
          await radar.store.addEdit(
            classGroup.id,
            SetDate(
              madeAt: at(4, 12),
              deadlineId: radar.deadlines.single.id,
              due: jan(11),
            ),
          );
          continue;
        }
        final [day, hour, ...words] = line.split(' ');
        final text = words.join(' ');
        await radar.store.enqueue(
          say(
            text.replaceFirst('!', ''),
            at(int.parse(day), int.parse(hour)),
            by: text.startsWith('!') ? 'Priya' : 'Arun',
          ),
        );
      }
      await radar.load();
      return radar;
    }

    for (final chat in chats) {
      final first = await start(chat);
      final choices = [
        for (final a in first.questions) choicesFor(a, now).length,
      ];
      await first.store.close();
      for (final (q, length) in choices.indexed) {
        for (var c = 0; c < length; c++) {
          final radar = await start(chat);
          final asked = radar.questions[q];
          final choice = choicesFor(asked, now)[c];
          kinds.add(asked.question.kind);
          if (!await radar.answer(asked, choice)) {
            refused.add('$chat ${asked.question}: ${choice.label}');
          }
          await radar.store.close();
        }
      }
    }
    expect(refused, isEmpty);
    expect(kinds, QuestionKind.values.toSet());
  });
}
