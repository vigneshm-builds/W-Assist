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

    test('when it was announced again before the denial', () {
      for (final day in [7, 12]) {
        final result = run([
          say('DBMS quiz on 7 Jan', at(4)),
          say('DBMS quiz cancelled', at(5, 9)),
          say('DBMS quiz on $day Jan', at(5, 10)),
          say('DBMS quiz is not cancelled', at(5, 11), by: 'Bala'),
          say('DBMS quiz on $day Jan', at(6, 11)),
        ]);
        expect(result.questions, isEmpty, reason: '$day');
      }
    });

    test('also when the new date itself is asked about', () {
      final result = run([
        say('DBMS quiz on 7 Jan', at(4)),
        say('DBMS quiz cancelled', at(5, 9)),
        say('DBMS quiz on 7 Jan', at(5, 10)),
        say('DBMS quiz is not cancelled', at(5, 11), by: 'Bala'),
        say('DBMS quiz on 12 Jan', at(6, 11)),
      ]);
      expect(kinds(result), [QuestionKind.newOrChange]);
    });

    test('without the number on the old date', () {
      final result = run([
        say('DBMS assignment 2 due 7 Jan', at(4)),
        say('DBMS assignment 2 cancelled', at(5, 9)),
        say('DBMS assignment 2 is not cancelled', at(5, 10), by: 'Bala'),
        say('DBMS assignment due 7 Jan', at(5, 18)),
      ]);
      expect(result.deadlines, hasLength(2));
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

  group('a denied cancellation confirmed', () {
    ReplayResult confirmedAt(DateTime when) => run([
      say('DBMS quiz on 8 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9)),
      say('DBMS quiz is not cancelled', at(5, 10), by: 'Bala'),
      say('DBMS quiz is cancelled', when),
    ]);

    test('the next day closes the question', () {
      final result = confirmedAt(at(6, 11));
      expect(listed(result), ['DBMS quiz: 8 cancelled']);
      expect(result.questions, isEmpty);
    });

    test('within six hours does not', () {
      expect(kinds(confirmedAt(at(5, 16))), [QuestionKind.conflict]);
      expect(kinds(confirmedAt(at(5, 16, 1))), isEmpty);
    });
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

  group('a denial of the last move', () {
    final a1 = say('DBMS assignment 1 due 6 Jan', at(4, 17), id: 'a1');

    test('needs no subject', () {
      for (final others in [
        const <ChatMessage>[],
        [say('OS record due 14 Jan', at(4))],
      ]) {
        final result = run([
          a2,
          ...others,
          moved,
          say('No extension, Wednesday only', at(5, 9, 10), by: 'Bala'),
        ]);
        final d = titled(result, 'DBMS assignment 2');
        expect(d.due, jan(8));
        expect(d.reminderDates, [jan(6), jan(8)]);
        expect(d.history.last.sender, 'Bala');
        final q = result.questions.single;
        expect(q.kind, QuestionKind.conflict);
        expect(q.deadlineIds, [d.id]);
        expect((q.proposed, q.alternative), (jan(6), jan(8)));
      }
    });

    test('is not hidden by other work due that day', () {
      final result = run([
        a1,
        a2,
        moved,
        say(
          'No, DBMS assignment is not moved, Wednesday only',
          at(5, 10),
          by: 'Bala',
        ),
      ]);
      final d = titled(result, 'DBMS assignment 2');
      expect(d.reminderDates, [jan(6), jan(8)]);
      expect(result.questions.single.kind, QuestionKind.conflict);
      expect(result.questions.single.deadlineIds, [d.id]);
    });

    test('asks which when two were moved from that day', () {
      final result = run([
        a1,
        a2,
        moved,
        say('DBMS assignment 1 moved to 9 Jan', at(5, 9), by: 'Priya'),
        say('No extension, Wednesday only', at(5, 10), by: 'Bala'),
      ]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.whichDeadline);
      expect(q.deadlineIds, hasLength(2));
      for (final d in result.deadlines) {
        expect(d.reminderDates, [jan(6), d.due]);
      }
    });

    test('is not hidden by cancelled work of that day', () {
      final result = run([
        a1,
        a2,
        moved,
        say('DBMS assignment 1 cancelled', at(5, 9, 30), by: 'Priya'),
        say(
          'No, DBMS assignment is not moved, Wednesday only',
          at(5, 10),
          by: 'Bala',
        ),
      ]);
      expect(result.questions.single.deadlineIds, hasLength(2));
      expect(titled(result, 'DBMS assignment 2').reminderDates, [
        jan(6),
        jan(8),
      ]);
    });

    test('knows which Monday was meant', () {
      final result = run([
        say('DBMS assignment 2 due 11 Jan', at(4, 8)),
        say('DBMS assignment 2 moved to 13 Jan', at(4, 9), by: 'Priya'),
        say('No extension, Monday only', at(4, 10), by: 'Bala'),
      ]);
      expect(result.deadlines.single.reminderDates, [jan(11), jan(13)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });
  });

  group('a denied cancellation without a subject', () {
    final cancelled = [
      say('DBMS quiz on 6 Jan', at(4)),
      say('DBMS quiz cancelled', at(5, 9), by: 'Priya'),
    ];

    test('asks', () {
      for (final (text, dates) in [
        ('Not cancelled guys, Wednesday only', [jan(6)]),
        ('Not cancelled guys, it is on 6 Jan', [jan(6)]),
        ('Not cancelled guys, it is on 7 Jan', [jan(6), jan(7)]),
        ('It is not cancelled', [jan(6)]),
        ('No change, Wednesday only', [jan(6)]),
      ]) {
        final result = run([...cancelled, say(text, at(5, 10), by: 'Bala')]);
        final d = result.deadlines.single;
        expect(kinds(result), [QuestionKind.conflict], reason: text);
        expect(result.questions.single.deadlineIds, [d.id]);
        expect(d.reminderDates, dates, reason: text);
      }
    });

    test('asks also when other work is due on the new date', () {
      final result = run([
        ...cancelled,
        say('OS record due 7 Jan', at(4)),
        say('Not cancelled guys, it is on 7 Jan', at(5, 10), by: 'Bala'),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
      expect(titled(result, 'DBMS quiz').reminderDates, [jan(6), jan(7)]);
    });

    test('stays silent a day after the cancellation', () {
      final result = run([
        say('DBMS quiz on 8 Jan', at(4)),
        say('DBMS quiz cancelled', at(5, 9), by: 'Priya'),
        say('Not cancelled guys, Friday only', at(6, 9, 1), by: 'Bala'),
      ]);
      expect(result.questions, isEmpty);
    });

    test('is not read into a refusal about open work of that day', () {
      final result = run([
        ...cancelled,
        a2,
        say('No extension, Wednesday only', at(5, 10), by: 'Bala'),
      ]);
      expect(result.questions, isEmpty);
    });

    test('is not read into a refusal with another date', () {
      final result = run([
        ...cancelled,
        say("Sir won't extend to Friday", at(5, 10), by: 'Bala'),
      ]);
      expect(result.questions, isEmpty);
    });
  });

  group('a denial without a date', () {
    ReplayResult denying(String text, {String by = 'Bala', DateTime? time}) =>
        run([a2, moved, say(text, time ?? at(5, 10), by: by)]);

    test('asks between the date before the move and the current one', () {
      for (final text in [
        'DBMS assignment 2 is not extended',
        'DBMS assignment 2 is not moved',
        'No extension for DBMS assignment 2',
        'It is not extended',
      ]) {
        final result = denying(text);
        final d = result.deadlines.single;
        expect(d.due, jan(8), reason: text);
        expect(d.reminderDates, [jan(6), jan(8)], reason: text);
        final q = result.questions.single;
        expect(q.kind, QuestionKind.conflict);
        expect((q.proposed, q.alternative), (jan(6), jan(8)));
      }
    });

    test('is silent when it only refuses more', () {
      for (final text in [
        'No further extension for DBMS assignment 2',
        'DBMS assignment 2 no more extension',
        'DBMS assignment 2 will not be extended again',
        'DBMS assignment 2 innum extension illa',
      ]) {
        final result = denying(text);
        expect(result.questions, isEmpty, reason: text);
        expect(result.deadlines.single.reminderDates, [jan(8)]);
      }
    });

    test('is silent from the one who moved it', () {
      final result = denying('DBMS assignment 2 is not extended', by: 'Priya');
      expect(result.questions, isEmpty);
    });

    test('is silent more than a day after the move', () {
      const text = 'DBMS assignment 2 is not extended';
      expect(kinds(denying(text, time: at(6, 9))), [QuestionKind.conflict]);
      expect(denying(text, time: at(6, 9, 1)).questions, isEmpty);
    });

    test('is silent when nothing moved to a later date', () {
      for (final others in [
        const <ChatMessage>[],
        [say('DBMS assignment 2 preponed to 5 Jan', at(4, 20), by: 'Priya')],
      ]) {
        final result = run([
          a2,
          ...others,
          say('DBMS assignment 2 is not extended', at(4, 21), by: 'Bala'),
        ]);
        expect(result.questions, isEmpty);
      }
    });

    test('says nothing about a move when it denies a cancellation', () {
      final result = denying('DBMS assignment 2 is not cancelled');
      expect(result.questions, isEmpty);
    });

    test('goes back past a correction by the mover', () {
      final result = run([
        a2,
        moved,
        say('DBMS assignment 2 moved to 9 Jan', at(5, 9, 30), by: 'Priya'),
        say('DBMS assignment 2 is not extended', at(5, 10), by: 'Bala'),
      ]);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(9)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('asks which of two moved deadlines', () {
      final result = run([
        a2,
        say('DBMS assignment 1 due 7 Jan', at(4)),
        moved,
        say('DBMS assignment 1 moved to 9 Jan', at(5, 9), by: 'Priya'),
        say('DBMS assignment is not extended', at(5, 10), by: 'Bala'),
      ]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.whichDeadline);
      expect(q.deadlineIds, hasLength(2));
      expect((q.proposed, q.alternative), (jan(6), jan(7)));
    });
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
