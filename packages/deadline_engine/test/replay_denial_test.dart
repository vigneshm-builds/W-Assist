import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// "It is not moved", "it is not cancelled".
void main() {
  final a2 = say('DBMS assignment 2 due 6 Jan', at(4));
  final moved = say('DBMS assignment 2 moved to 8 Jan', at(5, 9), by: 'Priya');
  final denied = say(
    'No, DBMS assignment 2 is not moved, Wednesday only',
    at(5, 10),
    by: 'Bala',
  );

  test('a denied move keeps its date and asks about the earlier one', () {
    final result = run([a2, moved, denied]);
    final d = result.deadlines.single;
    expect(d.due, jan(8));
    expect(d.reminderDates, [jan(6), jan(8)]);
    final q = result.questions.single;
    expect(q.kind, QuestionKind.conflict);
    expect((q.proposed, q.alternative), (jan(6), jan(8)));
  });

  test('the move said again does not silence the denial', () {
    final result = run([
      a2,
      moved,
      denied,
      say(moved.text, at(5, 11), by: 'Priya'),
    ]);
    expect(kinds(result), [QuestionKind.conflict]);
    expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
  });

  test('a denied cancellation asks', () {
    final result = run([
      say('DBMS quiz on 7 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9)),
      say('DBMS quiz is not cancelled, it is on 7 Jan', at(5, 10), by: 'Bala'),
    ]);
    final d = result.deadlines.single;
    expect(d.status, DeadlineStatus.cancelled);
    expect(d.reminderDates, [jan(7)]);
    final q = result.questions.single;
    expect(q.kind, QuestionKind.conflict);
    expect(q.deadlineIds, [d.id]);
    expect(q.proposed, jan(7));
  });

  group('cancelled work announced again answers the denial', () {
    final denial = [
      say('DBMS quiz on 7 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9)),
      say('DBMS quiz is not cancelled, it is on 7 Jan', at(5, 10), by: 'Bala'),
    ];

    test('on the date of the denial', () {
      final result = run([...denial, say('DBMS quiz on 7 Jan', at(5, 11))]);
      expect(
        listed(result),
        unorderedEquals(['DBMS quiz: 7 cancelled', 'DBMS quiz: 7']),
      );
      expect(result.questions, isEmpty);
    });

    test('on another date', () {
      final result = run([...denial, say('DBMS quiz on 12 Jan', at(5, 11))]);
      expect(listed(result), ['DBMS quiz: 7 cancelled', 'DBMS quiz: 12']);
      expect(result.questions, isEmpty);
    });

    test('but not other work, nor work that may be other', () {
      for (final other in [
        'OS assignment 2 due 12 Jan',
        'DBMS assignment 3 due 12 Jan',
        'DBMS assignment due 12 Jan',
      ]) {
        final result = run([
          a2,
          say('DBMS assignment 2 cancelled', at(5, 9)),
          say('DBMS assignment 2 is not cancelled', at(5, 10), by: 'Bala'),
          say(other, at(5, 11)),
        ]);
        expect(result.deadlines, hasLength(2), reason: other);
        expect(kinds(result), [QuestionKind.conflict], reason: other);
      }
    });
  });

  test('a denied cancellation with another date adds that date', () {
    final result = run([
      say('DBMS quiz on 8 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9)),
      say('DBMS quiz is not cancelled, it is on 7 Jan', at(5, 10), by: 'Bala'),
    ]);
    expect(result.deadlines.single.reminderDates, [jan(7), jan(8)]);
  });

  test('a cancellation can be denied after the old date', () {
    final result = run([
      say('DBMS quiz on 5 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9)),
      say('DBMS quiz is not cancelled, it is on 7 Jan', at(6, 9), by: 'Bala'),
    ]);
    expect(kinds(result), [QuestionKind.conflict]);
    expect(result.deadlines.single.reminderDates, [jan(5), jan(7)]);
  });

  test('a denied cancellation without a date asks too', () {
    final result = run([
      say('DBMS quiz on 7 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9)),
      say('DBMS quiz is not cancelled', at(5, 10), by: 'Bala'),
    ]);
    expect(kinds(result), [QuestionKind.conflict]);
  });

  test('a denied cancellation is about the cancelled one', () {
    for (final other in [14, 6]) {
      final result = run([
        a2,
        say('DBMS assignment 3 due $other Jan', at(4, 19)),
        say('DBMS assignment 2 cancelled', at(5, 9)),
        say('DBMS assignment is not cancelled, it is on 6 Jan', at(5, 10)),
      ]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.conflict);
      expect(q.deadlineIds, [titled(result, 'DBMS assignment 2').id]);
    }
  });

  test('"Monday only" on a Monday can confirm next Monday', () {
    final result = run([
      say('DBMS assignment 2 due 11 Jan', at(4, 9)),
      say('No extension for DBMS assignment 2, Monday only', at(4, 10)),
    ]);
    expect(result.questions, isEmpty);
  });

  test('but not when it was just moved away from today', () {
    final result = run([
      say('DBMS assignment 2 due 4 Jan', at(4, 8)),
      say('DBMS assignment 2 moved to 11 Jan', at(4, 9)),
      say('No, DBMS assignment 2 is not moved, Monday only', at(4, 10)),
    ]);
    expect(kinds(result), [QuestionKind.conflict]);
    expect(result.deadlines.single.reminderDates, [jan(4), jan(11)]);
  });

  test('a denial that fits two moved deadlines asks which', () {
    final result = run([
      say('DBMS assignment 2 due 8 Jan', at(4)),
      say('DBMS assignment 3 due 9 Jan', at(4)),
      say('No, DBMS assignment is not moved, Wednesday only', at(5)),
    ]);
    expect(kinds(result), [QuestionKind.whichDeadline]);
    for (final d in result.deadlines) {
      expect(d.reminderDates, [jan(6), d.due]);
    }
  });

  test('a refused extension stays silent', () {
    for (final messages in [
      [a2],
      [a2, say('OS record due 14 Jan', at(4))],
    ]) {
      for (final text in [
        "Sir won't extend to Friday",
        "Sir won't extend DBMS assignment 2 to Friday",
      ]) {
        final result = run([...messages, say(text, at(5))]);
        expect(result.questions, isEmpty, reason: text);
        expect(listed(result), listed(run(messages)));
      }
    }
  });
}
