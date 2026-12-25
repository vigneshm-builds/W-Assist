import 'dart:math';

import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// Two weeks of an invented class group.
final chat = [
  say('Good morning all', at(4, 8), by: 'Bala'),
  say('DBMS assignment 2 submit by Wednesday', at(4, 9), id: 'a2'),
  say('ok da', at(4, 9, 1), by: 'Bala'),
  say('OS record due Thursday', at(4, 9, 30), by: 'Priya', id: 'record'),
  say('DBMS quiz on 14 Jan', at(4, 10), id: 'quiz'),
  say('is the quiz online or in class?', at(4, 10, 5), by: 'Chitra'),
  say('OS class moved to Friday', at(4, 12), by: 'Priya'),
  say('DBMS assignment 2 due Wednesday, dont forget', at(4, 20), by: 'Bala'),
  say('Is DBMS assignment 2 moved to Friday?', at(5, 9), by: 'Chitra'),
  say('I think they may postpone the quiz', at(5, 9, 5), by: 'Deepa'),
  say('no idea da', at(5, 9, 6), by: 'Bala'),
  say('DBMS assgn Friday ku maathitanga', at(5, 11), by: 'Priya', id: 'moved'),
  say('super', at(5, 11, 1), by: 'Chitra'),
  say('thanks macha', at(5, 11, 2), by: 'Deepa'),
  say('OS record naalaiku submit pannunga', at(6, 18), by: 'Priya'),
  say('ok da', at(6, 18, 1), by: 'Bala'),
  say('OS assignment 1 submit by 13 Jan', at(7, 10), by: 'Priya', id: 'os1'),
  say('No extension for OS record, today only', at(7, 11), by: 'Priya'),
  say('DBMS quiz cancel aagiduchu', at(8, 10), id: 'cancel'),
  say('yay', at(8, 10, 1), by: 'Chitra'),
  say('DBMS quiz cancelled', at(8, 15), by: 'Bala'),
  say('OS assignment 1 extended by 2 days', at(11, 9), by: 'Priya', id: 'ext'),
  say('anyone finished OS assignment 1?', at(11, 9, 30), by: 'Deepa'),
  say('OS record due 14 Jan', at(11, 10), by: 'Priya', id: 'record2'),
  say('ok da', at(11, 10, 1), by: 'Bala'),
];

void main() {
  group('a class chat', () {
    final result = run(chat);

    test('ends in the right list with nothing to ask', () {
      expect(listed(result), [
        'OS record: 7',
        'DBMS assignment 2: 8',
        'DBMS quiz: 14 cancelled',
        'OS record: 14',
        'OS assignment 1: 15',
      ]);
      expect(result.questions, isEmpty);
    });

    test('explains each date', () {
      List<String> story(String id) => [
        for (final h in result.deadlines.singleWhere((d) => d.id == id).history)
          '${h.sender} ${h.from?.day.day} -> ${h.to?.day.day}',
      ];
      expect(story('a2#0'), ['Arun null -> 6', 'Bala 6 -> 6', 'Priya 6 -> 8']);
      expect(story('record#0'), [
        'Priya null -> 7',
        'Priya 7 -> 7',
        'Priya 7 -> 7',
      ]);
      expect(story('quiz#0'), [
        'Arun null -> 14',
        'Arun 14 -> null',
        'Bala 14 -> null',
      ]);
      expect(story('os1#0'), ['Priya null -> 13', 'Priya 13 -> 15']);
    });

    test('gives the same result in any order', () {
      final sameMinute = [
        ...chat,
        say('DBMS record due 12 Jan', at(11, 11), id: 'x'),
        say('DBMS record moved to 15 Jan', at(11, 11), by: 'Bala', id: 'b'),
        say('DBMS record moved to 16 Jan', at(11, 11), by: 'Priya', id: 'a'),
      ];
      final expected = run(sameMinute);
      expect(kinds(expected), [QuestionKind.conflict]);
      expect(run(sameMinute.reversed.toList()), expected);
      for (var seed = 0; seed < 10; seed++) {
        expect(run([...sameMinute]..shuffle(Random(seed))), expected);
      }
    });

    test('does not change when every message comes twice', () {
      expect(run([...chat, ...chat]), result);
    });
  });

  test('a class that moves leaves the assignment alone', () {
    final assignment = say('OS assignment 1 due 13 Jan', at(4));
    final result = run([assignment, say('OS class moved to Friday', at(5))]);
    expect(result, run([assignment]));
    expect(listed(result), ['OS assignment 1: 13']);
  });

  group('quiz cancelled, assignment due friday', () {
    const text = 'quiz cancelled, assignment due friday';

    test('right after the quiz was announced, cancels it', () {
      final result = run([
        say('DBMS quiz on 14 Jan', at(5, 17)),
        say(text, at(5, 18)),
      ]);
      expect(listed(result), ['assignment: 8', 'DBMS quiz: 14 cancelled']);
      expect(result.questions, isEmpty);
    });

    test('with two quizzes open, asks which and keeps both', () {
      final result = run([
        say('DBMS quiz on 14 Jan', at(4)),
        say('OS quiz on 15 Jan', at(4, 19)),
        say(text, at(5), by: 'Priya', id: 'both'),
      ]);
      expect(listed(result), ['assignment: 8', 'DBMS quiz: 14', 'OS quiz: 15']);
      final q = result.questions.single;
      expect(q.id, 'both#0?');
      expect(q.kind, QuestionKind.whichDeadline);
      expect(q.deadlineIds, hasLength(2));
      expect(q.proposed, isNull);
    });
  });

  test('a list in one message gives a deadline for each line', () {
    final result = run([
      say('DBMS A2 - Friday\nOS record - Thursday', at(4), id: 'list'),
    ]);
    expect([for (final d in result.deadlines) d.id], ['list#1', 'list#0']);
  });

  test('two dates for the same work in one message are both kept', () {
    final result = run([say('OS record - 14 Jan\nOS record - 12 Jan', at(4))]);
    expect(listed(result), ['OS record: 14']);
    expect(result.deadlines.single.reminderDates, [jan(12), jan(14)]);
    expect(kinds(result), [QuestionKind.newOrChange]);
  });

  test('two dates for one number in one message are both kept', () {
    final list = say(
      'DBMS assignment 2 - 12 Jan\nDBMS assignment 2 - 14 Jan',
      at(5),
    );
    for (final messages in [
      [list],
      [say('DBMS assignment 2 due 11 Jan', at(4)), list],
    ]) {
      final result = run(messages);
      expect(listed(result), ['DBMS assignment 2: 12']);
      expect(result.deadlines.single.reminderDates, [jan(12), jan(14)]);
      expect(kinds(result), [QuestionKind.newOrChange]);
    }
  });

  test('twenty groups with the same chat each get the same list', () {
    final result = run([
      for (var group = 0; group < 20; group++)
        for (final m in chat)
          say(m.text, m.sentAt, by: m.sender, id: m.id, group: 'group $group'),
    ]);
    final alone = listed(run(chat));
    for (var group = 0; group < 20; group++) {
      final own = result.deadlines.where((d) => d.groupId == 'group $group');
      expect(
        listed(ReplayResult(deadlines: own.toList(), questions: const [])),
        alone,
      );
    }
    expect(result.deadlines, hasLength(20 * alone.length));
  });
}
