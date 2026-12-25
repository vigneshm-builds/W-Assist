import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// News that comes twice, and news that only looks like it.
void main() {
  group('a change that names no work', () {
    final a2 = say('DBMS assignment 2 due 6 Jan', at(4, 9));
    final moved = say(
      'DBMS assignment 2 extended to Friday',
      at(4, 12),
      by: 'Priya',
    );
    ReplayResult after(
      String text, {
      List<ChatMessage> others = const [],
      int hour = 13,
      int day = 4,
    }) => run([a2, ...others, moved, say(text, at(day, hour), by: 'Bala')]);

    test('confirms a recent move to its date', () {
      for (final text in [
        'Yes extended to Friday',
        'Yes moved to 8 Jan',
        'Yes postponed to Friday',
        'Yeah its on friday',
        'Friday ku maathitanga',
      ]) {
        final result = after(text);
        expect(result.questions, isEmpty, reason: text);
        expect(listed(result), ['DBMS assignment 2: 8'], reason: text);
      }
    });

    test('means the one of two that just moved there', () {
      for (final day in [7, 8]) {
        final result = after(
          'Yes extended to Friday',
          others: [say('OS record due $day Jan', at(4, 10))],
        );
        expect(result.questions, isEmpty, reason: '$day Jan');
        expect(titled(result, 'OS record').due, jan(day));
      }
    });

    test('asks when it may be news about later work', () {
      final record = say('OS record due 11 Jan', at(4, 10));
      for (final text in [
        'Yes moved to Friday',
        'Yes extended to Friday',
        'that also moved to Friday',
        'Both moved to Friday',
        'All moved to Friday',
        'aama Friday ku maathitanga',
      ]) {
        for (final others in [
          [record],
          [
            record,
            say('Is OS record also moved?', at(4, 12, 30), by: 'Chitra'),
          ],
        ]) {
          final result = after(text, others: others);
          expect(listed(result), [
            'DBMS assignment 2: 8',
            'OS record: 11',
          ], reason: text);
          expect(titled(result, 'OS record').reminderDates, [
            jan(8),
            jan(11),
          ], reason: text);
          expect(result.questions, hasLength(1), reason: text);
        }
      }
    });

    test('names its work and so means no other', () {
      final result = after(
        'DBMS assignment 2 also moved to Friday',
        others: [say('OS record due 11 Jan', at(4, 10))],
      );
      expect(result.questions, isEmpty);
      expect(titled(result, 'OS record').due, jan(11));
    });

    test('asks when two just moved there', () {
      final result = after(
        'Yes extended to Friday',
        others: [
          say('OS record due 7 Jan', at(4, 10)),
          say('OS record extended to Friday', at(4, 11)),
        ],
      );
      expect(kinds(result), [QuestionKind.whichDeadline]);
    });

    test('asks when it says something else', () {
      for (final text in [
        'Yes extended to Monday',
        'Yes extended to 9 Jan',
        'Yes extended to Friday 5 pm',
        'Yes preponed to Friday',
      ]) {
        expect(kinds(after(text)), [QuestionKind.whichDeadline], reason: text);
      }
    });

    test('asks when the move is no longer recent', () {
      expect(kinds(after('Extended to Friday', day: 6)), [
        QuestionKind.whichDeadline,
      ]);
    });

    test('settles no dispute', () {
      final result = run([
        a2,
        moved,
        say('No extension for DBMS assignment 2', at(4, 13), by: 'Bala'),
        say('Yes extended to Friday', at(4, 14), by: 'Chitra'),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
    });

    test('leaves its sender free to deny the move', () {
      final result = run([
        a2,
        moved,
        say('Yes extended to Friday', at(4, 13), by: 'Bala'),
        say('DBMS assignment 2 not extended', at(4, 14), by: 'Bala'),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
    });
  });

  final a2 = say('DBMS assignment 2 due 6 Jan', at(4));

  group('one message that changes and announces', () {
    test('postponed and a new date', () {
      final result = run([
        a2,
        say(
          'DBMS assignment 2 is postponed. Submit DBMS assignment 2 by 15 Jan',
          at(5),
        ),
      ]);
      expect(listed(result), ['DBMS assignment 2: 15']);
      expect(result.deadlines.single.flags, isEmpty);
      expect(result.questions, isEmpty);
    });

    test('no extension and an earlier date', () {
      final result = run([
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say(
          'DBMS assignment 2 no extension. Submit DBMS assignment 2 by 6 Jan',
          at(5),
        ),
      ]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.questions, isEmpty);
    });
  });

  group('the same extension again', () {
    ChatMessage extended(DateTime when, String by) =>
        say('DBMS assignment 2 again extended by 2 days', when, by: by);
    final first = extended(at(5, 9), 'Priya');

    test('from another sender within a day asks', () {
      final result = run([a2, first, extended(at(6, 9), 'Bala')]);
      expect(result.deadlines.single.due, jan(8));
      expect(result.deadlines.single.reminderDates, [jan(8), jan(10)]);
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('from another sender after a day applies', () {
      final result = run([a2, first, extended(at(6, 9, 1), 'Bala')]);
      expect(result.deadlines.single.due, jan(10));
      expect(result.questions, isEmpty);
    });

    test('copied twice still asks', () {
      for (final (time, sender) in [
        (at(5, 12, 10), 'Bala'),
        (at(5, 19), 'Chitra'),
        (at(6, 12), 'Chitra'),
      ]) {
        final result = run([
          a2,
          first,
          extended(at(5, 12), 'Bala'),
          extended(time, sender),
        ]);
        expect(listed(result), ['DBMS assignment 2: 8']);
        expect(result.deadlines.single.reminderDates, [jan(8), jan(10)]);
        expect(kinds(result), [QuestionKind.whichDate]);
      }
    });

    test('copied without the number asks the same question', () {
      final result = run([
        a2,
        first,
        extended(at(5, 12), 'Bala'),
        say('DBMS assignment extended by 2 days', at(5, 13), by: 'Chitra'),
      ]);
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('from the first sender still asks after a copy', () {
      final result = run([
        a2,
        first,
        extended(at(5, 12), 'Bala'),
        extended(at(5, 19), 'Priya'),
      ]);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(10)]);
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('from the same sender within an hour is a repeat', () {
      final result = run([a2, first, extended(at(5, 10), 'Priya')]);
      final d = result.deadlines.single;
      expect(d.due, jan(8));
      expect(d.reminderDates, [jan(8)]);
      expect(d.history, hasLength(3));
      expect(d.history.last.from, jan(8));
      expect(d.history.last.to, jan(8));
      expect(d.revision, 2);
      expect(result.questions, isEmpty);
    });

    test('from the same sender three times, each within an hour', () {
      final result = run([
        a2,
        first,
        extended(at(5, 9, 50), 'Priya'),
        extended(at(5, 10, 40), 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(8));
      expect(result.questions, isEmpty);
    });

    test('from the same sender after an hour applies', () {
      for (final when in [at(5, 10, 1), at(7, 9)]) {
        final result = run([a2, first, extended(when, 'Priya')]);
        expect(result.deadlines.single.due, jan(10));
        expect(result.questions, isEmpty);
      }
    });

    test('by other days within an hour applies', () {
      final result = run([
        a2,
        first,
        say('DBMS assignment 2 extended by 3 days', at(5, 9, 10), by: 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(11));
    });
  });

  group('a number that comes later', () {
    test('on the same date belongs to the known deadline', () {
      final result = run([
        say('DBMS assignment due 8 Jan', at(4), id: 'first'),
        say('DBMS assignment 2 due 8 Jan', at(5)),
      ]);
      final d = result.deadlines.single;
      expect(d.id, 'first#0');
      expect(d.title, 'DBMS assignment 2');
      expect(d.topic.number, 2);
      expect(result.questions, isEmpty);
    });

    test('is used by the next change', () {
      final result = run([
        say('DBMS assignment due 8 Jan', at(4)),
        say('DBMS assignment 2 due 8 Jan', at(5)),
        say('DBMS assignment 3 due 8 Jan', at(5, 19)),
        say('DBMS assignment 2 moved to 12 Jan', at(6)),
      ]);
      expect(listed(result), ['DBMS assignment 3: 8', 'DBMS assignment 2: 12']);
    });

    test('on another date is another deadline', () {
      final result = run([
        say('DBMS assignment due 8 Jan', at(4)),
        say('DBMS assignment 2 due 12 Jan', at(5)),
      ]);
      expect(listed(result), ['DBMS assignment: 8', 'DBMS assignment 2: 12']);
    });

    test('changes its own deadline when that is known', () {
      final result = run([
        say('DBMS assignment 2 due 12 Jan', at(4)),
        say('DBMS record due 8 Jan', at(4)),
        say('DBMS assignment 2 due 8 Jan', at(5)),
      ]);
      expect(result.deadlines, hasLength(2));
      expect(titled(result, 'DBMS assignment 2').due, jan(8));
    });
  });

  group('a repeat without the subject', () {
    final repeat = say('assignment 2 due Friday dont forget', at(5));

    test('is the only deadline it can mean', () {
      final result = run([
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say('OS assignment 1 due 8 Jan', at(4)),
        repeat,
      ]);
      expect(result.deadlines, hasLength(2));
      expect(titled(result, 'DBMS assignment 2').history, hasLength(2));
    });

    test('is new when it can mean two', () {
      final result = run([
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say('OS assignment 2 due 12 Jan', at(4)),
        repeat,
      ]);
      expect(result.deadlines, hasLength(3));
    });

    test('is new on another date', () {
      final result = run([say('DBMS assignment 2 due 12 Jan', at(4)), repeat]);
      expect(listed(result), ['assignment 2: 8', 'DBMS assignment 2: 12']);
    });
  });

  test('a repeat of two deadlines asks one question about both', () {
    final result = run([
      say('DBMS assignment 2 due 8 Jan', at(4)),
      say('DBMS assignment 3 due 8 Jan', at(4)),
      say('DBMS assignment due next Friday', at(5)),
    ]);
    final q = result.questions.single;
    expect(q.kind, QuestionKind.newOrChange);
    expect(q.deadlineIds, hasLength(2));
    expect(q.proposed, jan(15));
    for (final d in result.deadlines) {
      expect(d.history, hasLength(2));
      expect(d.reminderDates, [jan(8), jan(15)]);
    }
  });

  test('a clear repeat of two unsure deadlines settles both', () {
    final result = run([
      say('DBMS assignment 1 and 2 due next Friday', at(4)),
      say('DBMS assignment due 8 Jan', at(5)),
    ]);
    expect(result.deadlines, hasLength(2));
    expect(result.questions, isEmpty);
    for (final d in result.deadlines) {
      expect(d.flags, isEmpty);
    }
  });

  group('the date it was just moved away from', () {
    final late = say('DBMS assignment 2 due 12 Jan', at(4));
    final earlier = say(
      'DBMS assignment 2 moved to 8 Jan',
      at(5, 9),
      by: 'Priya',
    );

    test('announced again within a day asks and keeps the earlier', () {
      for (final hour in [10, 20]) {
        final result = run([late, earlier, say(late.text, at(5, hour))]);
        expect(listed(result), ['DBMS assignment 2: 8']);
        expect(result.deadlines.single.reminderDates, [jan(8), jan(12)]);
        expect(kinds(result), [QuestionKind.conflict]);
      }
    });

    test('announced twice again still asks', () {
      final result = run([
        late,
        earlier,
        say(late.text, at(5, 20)),
        say(late.text, at(5, 21), by: 'Bala'),
      ]);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('is remembered after a correction', () {
      final result = run([
        late,
        earlier,
        say('DBMS assignment 2 moved to 7 Jan', at(5, 9, 30), by: 'Priya'),
        say(late.text, at(5, 20)),
      ]);
      expect(listed(result), ['DBMS assignment 2: 7']);
      expect(result.deadlines.single.reminderDates, [jan(7), jan(12)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('announced after a day applies', () {
      final result = run([late, earlier, say(late.text, at(6, 9, 1))]);
      expect(listed(result), ['DBMS assignment 2: 12']);
      expect(result.questions, isEmpty);
    });
  });
}
