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

    test('is silent when something else is not to change', () {
      for (final text in [
        'DBMS assignment 2 dont change the format',
        'DBMS assignment 2 no changes in the format',
        'DBMS assignment 2 not changed from last year format',
        'not changed from last year format',
        'dont shift to other batch for DBMS assignment 2',
        'dont move to another group for DBMS assignment 2',
        'dont ask for extension for DBMS assignment 2',
        "Don't ask extension for DBMS assignment 2",
      ]) {
        for (final by in ['Bala', 'Priya']) {
          for (final time in [at(5, 10), at(6, 21)]) {
            final result = denying(text, by: by, time: time);
            expect(result.questions, isEmpty, reason: '$text by $by');
            expect(result.deadlines.single.reminderDates, [jan(8)]);
          }
        }
      }
    });

    test('asks when the date or the work itself is not changed', () {
      for (final text in [
        'DBMS assignment 2 date is not changed',
        'No change in DBMS assignment 2 deadline',
        'DBMS assignment 2 is not moved da',
        'DBMS assignment 2 not shifted',
        'DBMS assignment 2 change aagala',
        'DBMS assignment 2 not postponed',
        'DBMS assignment 2 not extended, dont change the format',
        'dont ask, DBMS assignment 2 is not extended',
      ]) {
        final result = denying(text, time: at(6, 21));
        expect(kinds(result), [QuestionKind.conflict], reason: text);
        expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      }
    });

    test('takes the move back when the mover says it', () {
      for (final text in [
        'DBMS assignment 2 is not extended',
        'DBMS assignment 2 not extended da',
        'DBMS assignment 2 extended illa',
        'Sir didnt extend DBMS assignment 2',
      ]) {
        for (final time in [at(5, 10), at(7, 10)]) {
          final result = denying(text, by: 'Priya', time: time);
          expect(kinds(result), [QuestionKind.conflict], reason: text);
          final d = result.deadlines.single;
          expect(d.due, jan(8), reason: text);
          expect(d.reminderDates, [jan(6), jan(8)], reason: text);
        }
      }
    });

    test('from the mover is silent when it only refuses more', () {
      for (final text in [
        'No extension',
        'No extension for DBMS assignment 2',
        'DBMS assignment 2 will not be extended again',
        'DBMS assignment 2 due 8 Jan. No extension',
        'No extension for DBMS assignment 2. Submit by 8 Jan',
        'DBMS assignment 2 is not extended. Submit by 8 Jan only',
        'DBMS assignment 2 is not cancelled',
      ]) {
        final result = denying(text, by: 'Priya');
        expect(result.questions, isEmpty, reason: text);
        expect(listed(result), ['DBMS assignment 2: 8'], reason: text);
      }
    });

    test('asks at any time after the move when it names the work', () {
      for (final text in [
        'DBMS assignment 2 is not extended',
        'No extension for DBMS assignment 2',
        'Sir didnt extend DBMS assignment 2',
      ]) {
        for (final time in [at(6, 9), at(6, 9, 1), at(8, 10)]) {
          final result = denying(text, time: time);
          expect(kinds(result), [QuestionKind.conflict], reason: text);
          expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
        }
      }
    });

    test('is silent more than a day after the move without a name', () {
      for (final text in ['No extension', 'It is not extended']) {
        expect(kinds(denying(text, time: at(6, 9))), [QuestionKind.conflict]);
        expect(denying(text, time: at(6, 9, 1)).questions, isEmpty);
      }
    });

    test('is silent days later when it only refuses more', () {
      for (final text in [
        'No further extension for DBMS assignment 2',
        'DBMS assignment 2 innum extension illa',
        'DBMS assignment 2 is not cancelled',
        'No extension for DBMS assignment 2, submit by 8 Jan',
        'DBMS assignment 2 due 8 Jan. No extension',
      ]) {
        final result = denying(text, time: at(7, 10));
        expect(result.questions, isEmpty, reason: text);
        expect(listed(result), ['DBMS assignment 2: 8'], reason: text);
      }
    });

    test('goes back over the last move only, days later', () {
      final result = run([
        a2,
        moved,
        say('DBMS assignment 2 extended to 12 Jan', at(7, 9), by: 'Priya'),
        say('No extension for DBMS assignment 2', at(8, 15), by: 'Bala'),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(12)]);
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

  group('who gave the new date too', () {
    ReplayResult after(List<ChatMessage> others) => run([a2, moved, ...others]);
    final confirmed = say('DBMS assignment 2 due 8 Jan', at(5, 10));

    void expectAsked(List<ChatMessage> others, List<DueDate> dates) {
      final result = after(others);
      final reason = others.map((m) => m.text).join(' / ');
      expect(kinds(result), [QuestionKind.conflict], reason: reason);
      expect(result.deadlines.single.reminderDates, dates, reason: reason);
    }

    for (final text in [
      'DBMS assignment 2 due 8 Jan. No extension',
      'Final date for DBMS assignment 2 is 8 Jan, no extension',
      'DBMS assignment 2 extended to 8 Jan. No extension',
    ]) {
      test('does not deny it: $text', () {
        final result = after([say(text, at(5, 10))]);
        expect(result.questions, isEmpty);
        expect(result.deadlines.single.reminderDates, [jan(8)]);
      });
    }

    test('does not deny it two hours later', () {
      final result = after([confirmed, say('No extension', at(5, 12))]);
      expect(result.questions, isEmpty);
      expect(result.deadlines.single.reminderDates, [jan(8)]);
    });

    test('denies it by taking it back', () {
      for (final text in [
        'DBMS assignment 2 is not extended to 8 Jan',
        'DBMS assignment 2 not extended da',
      ]) {
        expectAsked([confirmed, say(text, at(5, 12))], [jan(6), jan(8)]);
      }
    });

    test('is not someone who gave no date', () {
      expectAsked([say('No extension guys', at(5, 10))], [jan(6), jan(8)]);
      expectAsked(
        [confirmed, say('No extension guys', at(5, 12), by: 'Bala')],
        [jan(6), jan(8)],
      );
    });

    test('is not someone who refused it', () {
      for (final refusal in [
        'DBMS assignment 2 is not moved to 8 Jan',
        "Sir won't extend DBMS assignment 2 to 8 Jan",
        'DBMS assignment 2 is not cancelled',
        'No further extension for DBMS assignment 2',
      ]) {
        final dates = [jan(6), jan(8)];
        expectAsked([say('$refusal. No extension', at(5, 10))], dates);
        expectAsked([
          say(refusal, at(5, 10)),
          say('No extension', at(5, 12)),
        ], dates);
      }
    });

    test('can still deny a later move', () {
      expectAsked(
        [
          confirmed,
          say('DBMS assignment 2 moved to 11 Jan', at(5, 11), by: 'Priya'),
          say('No extension', at(5, 12)),
        ],
        [jan(6), jan(11)],
      );
    });

    test('can still deny it with the old date', () {
      expectAsked(
        [
          confirmed,
          say('DBMS assignment 2 is not moved, Wednesday only', at(5, 12)),
        ],
        [jan(6), jan(8)],
      );
    });
  });

  group('a retraction', () {
    final confirmed = say('DBMS assignment 2 due 8 Jan', at(5, 10));
    final senders = {
      'Arun': [a2, moved, confirmed],
      'Priya': [a2, moved],
    };

    for (final MapEntry(key: by, value: before) in senders.entries) {
      for (final text in [
        'Sorry guys, DBMS assignment 2 is not extended',
        'That was wrong, DBMS assignment 2 is not extended',
        'Sent by mistake. DBMS assignment 2 is not extended',
      ]) {
        test('by $by asks: $text', () {
          final result = run([...before, say(text, at(5, 12), by: by)]);
          expect(kinds(result), [QuestionKind.conflict]);
          final d = result.deadlines.single;
          expect(d.due, jan(8));
          expect(d.reminderDates, [jan(6), jan(8)]);
        });
      }

      test('by $by is not one that names the date', () {
        for (final text in [
          'Sorry for the spam, assignment 2 due 8 Jan. No extension',
          'DBMS assignment 2 due 8 Jan. No extension, sorry',
          'Sorry, DBMS assignment 2 extended to 8 Jan. No extension',
          'Sorry, no further extension for DBMS assignment 2',
        ]) {
          final result = run([...before, say(text, at(5, 12), by: by)]);
          expect(result.questions, isEmpty, reason: text);
        }
      });
    }

    test('is not an apology in the message that moves the date', () {
      final result = run([
        a2,
        say('Sorry guys, ${moved.text}. No extension', at(5, 9), by: 'Priya'),
      ]);
      expect(result.questions, isEmpty);
    });
  });

  for (final text in [
    'DBMS assignment 2 extended by 2 days. No extension',
    'Sorry guys, DBMS assignment 2 extended by 2 days. No extension',
  ]) {
    test('asks one question when passed on: $text', () {
      final result = run([
        a2,
        say('DBMS assignment 2 extended by 2 days', at(5, 9), by: 'Priya'),
        say(text, at(5, 10), by: 'Bala'),
      ]);
      expect(kinds(result), [QuestionKind.whichDate]);
      final q = result.questions.single;
      expect((q.proposed, q.alternative), (jan(8), jan(10)));
    });
  }

  for (final text in [
    'No extension after this',
    'No extension after that',
    'No extension from now on',
  ]) {
    test('refuses only more: $text', () {
      final result = run([a2, moved, say(text, at(5, 10))]);
      expect(result.questions, isEmpty);
      expect(result.deadlines.single.reminderDates, [jan(8)]);
    });
  }

  group('after "DBMS quiz cancelled"', () {
    final quiz = say('DBMS quiz on 6 Jan', at(4));
    ReplayResult after(String text) => run([
      quiz,
      say('DBMS quiz cancelled', at(5, 9), by: 'Priya'),
      say(text, at(5, 10)),
    ]);

    for (final text in [
      'Class is not cancelled, come on time',
      'Lab is not cancelled',
      'Class is not cancelled tomorrow',
      'In class sir said lab is not cancelled',
      'At 9 am class is not cancelled',
      'DBMS class is not cancelled',
      'DBMS lab is not cancelled tomorrow',
      'DBMS lab is not cancelled',
    ]) {
      test('a message about a class is silent: $text', () {
        final result = after(text);
        expect(result.questions, isEmpty);
        expect(listed(result), ['DBMS quiz: 6 cancelled']);
      });
    }

    for (final text in [
      'Sir told in class it is not cancelled',
      'Sir said in class that it is not cancelled',
      'sir told in lab not cancelled',
      'After class sir said it is not cancelled',
      'The one in class is not cancelled',
      'The one in our class is not cancelled',
      'sir told in 2nd hour not cancelled',
      'sir told in DBMS class not cancelled',
      'Lab sir told it is not cancelled',
      'Class teacher said not cancelled',
      'Asked in lab session not cancelled',
    ]) {
      test('a denial given in class asks: $text', () {
        expect(kinds(after(text)), [QuestionKind.conflict]);
      });
    }

    for (final text in [
      'DBMS quiz is cancelled, not postponed',
      'Yes DBMS quiz is cancelled. Class is not cancelled',
    ]) {
      test('the same news from someone else is silent: $text', () {
        final result = after(text);
        expect(result.questions, isEmpty);
        expect(listed(result), ['DBMS quiz: 6 cancelled']);
        final history = result.deadlines.single.history;
        expect([for (final h in history) h.to], [jan(6), null, null]);
      });
    }

    test('someone else can still take it back', () {
      expect(
        kinds(after('DBMS quiz is cancelled. Sorry, it is not cancelled')),
        [QuestionKind.conflict],
      );
    });

    test('one that only mentions a class asks', () {
      for (final text in [
        'It is not cancelled',
        'It is not cancelled, come to class',
        'Not cancelled guys, it is in the lab',
        'It is not cancelled, come in 1 hour',
        'No change, Wednesday class only',
        'Class test is not cancelled',
        'DBMS lab test is not cancelled',
        'DBMS is not cancelled',
      ]) {
        expect(kinds(after(text)), [QuestionKind.conflict], reason: text);
      }
    });
  });

  for (final work in [
    'DBMS lab exam',
    'DBMS lab record',
    'DBMS practical',
    'DBMS viva',
  ]) {
    group('after "$work cancelled"', () {
      List<QuestionKind> after(String text, {int day = 5}) => kinds(
        run([
          say('$work on 8 Jan', at(4)),
          say('$work cancelled', at(5, 9), by: 'Priya'),
          say(text, at(day, 10), by: 'Bala'),
        ]),
      );

      test('"DBMS lab is not cancelled" asks', () {
        expect(after('DBMS lab is not cancelled'), [QuestionKind.conflict]);
      });

      test('a message about another class is silent', () {
        expect(after('DBMS class is not cancelled'), isEmpty);
        expect(after('OS lab is not cancelled'), isEmpty);
      });

      test('"DBMS lab is not cancelled" is silent a day later', () {
        expect(after('DBMS lab is not cancelled', day: 6), isEmpty);
      });
    });
  }

  group('a refusal with the date of the move', () {
    ReplayResult after(String text, {String by = 'Bala'}) => run([
      a2,
      say('DBMS assignment 2 extended to Friday', at(5, 9), by: 'Priya'),
      say(text, at(5, 10), by: by),
    ]);

    for (final text in [
      "Sir won't extend DBMS assignment 2 to Friday",
      'DBMS assignment 2 is not moved to 8 Jan',
      "Sir won't extend to Friday",
      'DBMS assignment 2 will not be postponed to this Friday',
      'No extension to 8 Jan for DBMS assignment 2',
      'DBMS assignment 2 extended to 8 Jan illa',
      'DBMS assignment 2 extended to Friday illa',
      'Extended to 8 Jan illa',
      'DBMS assignment 2 moved to 8/1 kidaiyathu',
      'DBMS assignment 2 is not extended till 8 Jan',
      'DBMS assignment 2 is not extended until 8 Jan',
      'DBMS assignment 2 is not extended upto this Friday',
      'DBMS assignment 2 is not extended up to 8 Jan',
      'No extension till 8 Jan for DBMS assignment 2',
      'DBMS assignment 2 extended till 8 Jan illa',
      'DBMS assignment 2 extended until 8 Jan illa',
      'DBMS assignment 2 8 Jan ku extension illa',
      'DBMS assignment 2 ku Friday ku extension kidaiyathu',
      '8 Jan ku extend aagala',
    ]) {
      test('denies it: $text', () {
        final result = after(text);
        expect(kinds(result), [QuestionKind.conflict]);
        final d = result.deadlines.single;
        expect(d.due, jan(8));
        expect(d.reminderDates, [jan(6), jan(8)]);
      });
    }

    test('confirms it when something else is refused', () {
      for (final text in [
        'No extension, 8 Jan only',
        'DBMS assignment 2 is not moved, 8 Jan only',
        'DBMS assignment 2 is not moved to 11 Jan, 8 Jan only',
        'DBMS assignment 2 not cancelled just moved to 8 Jan',
        'DBMS assignment 2 is moved to 8 Jan not cancelled',
        'No extension, submit DBMS assignment 2 till 8 Jan',
        'DBMS assignment 2 till 8 Jan only, no extension',
        'DBMS assignment 2 8 Jan only, extension illa',
        'DBMS assignment 2 8 Jan ku mela extension illa',
        'No extension for DBMS assignment 2 after it was extended to 8 Jan',
        'No change: DBMS assignment 2 extended to 8 Jan only',
        'DBMS assignment 2 will not be extended again to 8 Jan',
      ]) {
        expect(after(text).questions, isEmpty, reason: text);
      }
    });

    test('denies it more than a day later too', () {
      for (final text in [
        'DBMS assignment 2 extended to 8 Jan illa',
        'DBMS assignment 2 is not moved to 8 Jan',
      ]) {
        final result = run([
          a2,
          say('DBMS assignment 2 extended to Friday', at(4, 20), by: 'Priya'),
          say(text, at(6, 10), by: 'Bala'),
        ]);
        expect(kinds(result), [QuestionKind.conflict], reason: text);
        expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      }
    });

    test('denies it more than a day later without a name too', () {
      for (final (day, text, time) in [
        (7, 'Extended to 7 Jan illa', at(5, 14)),
        (8, 'Not extended to 8 Jan', at(5, 12)),
        (8, "Sir won't extend to Friday", at(6, 10)),
        (8, '8 Jan is wrong', at(5, 12)),
      ]) {
        final result = run([
          say('DBMS assignment 2 due 6 Jan', at(4, 9)),
          say('OS record due 5 Jan', at(4, 9)),
          say('DBMS assignment 2 extended to $day Jan', at(4, 10), by: 'Priya'),
          say(text, time, by: 'Bala'),
        ]);
        expect(kinds(result), [QuestionKind.conflict], reason: text);
        final d = titled(result, 'DBMS assignment 2');
        expect(d.due, jan(day), reason: text);
        expect(d.reminderDates, [jan(6), jan(day)], reason: text);
      }
    });

    test('is silent without a name when nothing moved to that date', () {
      for (final text in ['8 Jan is wrong', 'Not extended to 8 Jan']) {
        for (final others in [
          [say('DBMS assignment 2 due 8 Jan', at(4, 9))],
          [
            say('DBMS assignment 2 due 6 Jan', at(4, 9)),
            say('DBMS assignment 2 moved to 7 Jan', at(4, 10)),
          ],
        ]) {
          final result = run([...others, say(text, at(5, 14), by: 'Bala')]);
          expect(result.questions, isEmpty, reason: text);
        }
      }
    });

    test('asks for the right date when no earlier one is known', () {
      const text = 'DBMS assignment 2 is not moved to 8 Jan';
      final result = run([
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say(text, at(5), by: 'Bala'),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.questions.single.proposed, jan(8));
      expect(listed(result), ['DBMS assignment 2: 8']);

      final either = run([
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say('DBMS quiz on 8 Jan', at(4)),
        say('DBMS is not moved to 8 Jan', at(5), by: 'Bala'),
      ]);
      expect(kinds(either), [QuestionKind.whichDeadline]);
    });

    test('keeps the dates already in question', () {
      for (final text in [
        'DBMS assignment 2 is not extended to 8 Jan',
        '8 Jan is wrong for DBMS assignment 2',
      ]) {
        for (final by in ['Bala', 'Chitra']) {
          final result = run([
            say('DBMS assignment 2 due 8 Jan', at(4)),
            say(
              'DBMS assignment 2 is not extended, 6 Jan only',
              at(5, 9),
              by: 'Bala',
            ),
            say(text, at(5, 10), by: by),
          ]);
          expect(kinds(result), [QuestionKind.conflict], reason: text);
          expect(result.deadlines.single.reminderDates, [
            jan(6),
            jan(8),
          ], reason: '$text by $by');
        }
      }
    });

    test('a bare "no extension" days later is about a new request', () {
      final result = run([
        a2,
        say('DBMS assignment 2 extended to Friday', at(4, 20), by: 'Priya'),
        say('No extension', at(6, 10), by: 'Bala'),
      ]);
      expect(result.questions, isEmpty);
    });

    test('takes it back when the mover says it', () {
      for (final text in [
        'DBMS assignment 2 is not extended to 8 Jan',
        'Sorry, DBMS assignment 2 is not moved to 8 Jan',
        'Extended to 8 Jan illa',
      ]) {
        final result = after(text, by: 'Priya');
        expect(kinds(result), [QuestionKind.conflict], reason: text);
        expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      }
      expect(after('No extension, 8 Jan only', by: 'Priya').questions, isEmpty);
    });
  });

  group('a message that calls the date wrong', () {
    ReplayResult after(
      String text, {
      List<ChatMessage> others = const [],
      DateTime? sentAt,
      String by = 'Bala',
    }) => run([
      a2,
      ...others,
      say('DBMS assignment 2 extended to Friday', at(4, 21), by: 'Priya'),
      say(text, sentAt ?? at(5, 13), by: by),
    ]);

    void asks6or8(ReplayResult result, {String? reason}) {
      expect(kinds(result), [QuestionKind.conflict], reason: reason);
      final d = titled(result, 'DBMS assignment 2');
      expect(d.due, jan(8), reason: reason);
      expect(d.reminderDates, [jan(6), jan(8)], reason: reason);
    }

    for (final text in [
      '8 Jan is wrong for DBMS assignment 2. No extension',
      '8 Jan is wrong for DBMS assignment 2',
      'DBMS assignment 2 due 8 Jan is fake',
      'No extension for DBMS assignment 2, 8 Jan is wrong',
      'Fake news: DBMS assignment 2 extended to 8 Jan',
      'Friday is wrong',
    ]) {
      test('asks: $text', () => asks6or8(after(text)));
    }

    test('asks more than a day after the move too', () {
      for (final text in [
        '8 Jan is wrong for DBMS assignment 2. No extension',
        'DBMS assignment 2 due 8 Jan is fake',
      ]) {
        asks6or8(after(text, sentAt: at(6, 13)), reason: text);
      }
    });

    test('goes back over the last move only', () {
      for (final text in [
        '12 Jan is wrong for DBMS assignment 2',
        'DBMS assignment 2 is not moved to 12 Jan',
      ]) {
        for (final sentAt in [at(7, 14), at(8, 15)]) {
          final result = run([
            a2,
            say('DBMS assignment 2 extended to 8 Jan', at(5, 9), by: 'Priya'),
            say('DBMS assignment 2 extended to 12 Jan', at(7, 9), by: 'Priya'),
            say(text, sentAt, by: 'Bala'),
          ]);
          final reason = '$text at $sentAt';
          expect(kinds(result), [QuestionKind.conflict], reason: reason);
          expect(result.deadlines.single.reminderDates, [
            jan(8),
            jan(12),
          ], reason: reason);
        }
      }
    });

    test('asks in the minute of the move', () {
      asks6or8(
        run([
          a2,
          say(
            'DBMS assignment 2 extended to Friday',
            at(5),
            by: 'Priya',
            id: 'z',
          ),
          say(
            'DBMS assignment 2 due 8 Jan is fake',
            at(5),
            by: 'Bala',
            id: 'a',
          ),
        ]),
      );
    });

    test('asks when the mover says so', () {
      asks6or8(after('DBMS assignment 2 due 8 Jan is fake', by: 'Priya'));
    });

    test('asks about a date that never moved', () {
      final result = run([
        a2,
        say('DBMS assignment 2 due 6 Jan is fake', at(5)),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.questions.single.proposed, jan(6));
      expect(listed(result), ['DBMS assignment 2: 6']);
    });

    test('asks which when two have the date', () {
      final result = after(
        '8 Jan is wrong for DBMS',
        others: [say('DBMS record due 8 Jan', at(4))],
      );
      expect(kinds(result), [QuestionKind.whichDeadline]);
      expect(titled(result, 'DBMS assignment 2').reminderDates, [
        jan(6),
        jan(8),
      ]);
    });

    test('is silent about another date', () {
      for (final text in [
        '6 Jan is wrong for DBMS assignment 2',
        '9 Jan is wrong for DBMS assignment 2',
        '8 Jan is wrong for OS assignment 2',
      ]) {
        final result = after(text);
        expect(result.questions, isEmpty, reason: text);
        expect(listed(result), ['DBMS assignment 2: 8'], reason: text);
      }
    });

    test('is not ordinary hearsay or a question', () {
      for (final text in [
        'I heard DBMS assignment 2 is on 8 Jan',
        'I heard DBMS assignment 2 is on 9 Jan',
        'Is 8 Jan wrong for DBMS assignment 2?',
      ]) {
        final result = after(text);
        expect(result.questions, isEmpty, reason: text);
        expect(listed(result), ['DBMS assignment 2: 8'], reason: text);
      }
    });

    test('takes the right date that comes with it', () {
      final result = after(
        '8 Jan is wrong for DBMS assignment 2, submit on 6 Jan',
      );
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.questions, isEmpty);
    });
  });

  group('a cancellation and a denial in one message', () {
    ReplayResult saying(String text, [List<ChatMessage> others = const []]) =>
        run([
          say('DBMS quiz on 6 Jan', at(4)),
          ...others,
          say(text, at(5, 9), by: 'Priya'),
        ]);

    for (final text in [
      'DBMS quiz is cancelled, not postponed',
      'DBMS quiz cancelled. Class is not cancelled',
    ]) {
      test('is silent: $text', () {
        final result = saying(text);
        expect(result.questions, isEmpty);
        expect(titled(result, 'DBMS quiz').status, DeadlineStatus.cancelled);
      });
    }

    test('asks when the message takes the cancellation back', () {
      for (final text in [
        'DBMS quiz cancelled. Sorry, it is not cancelled',
        'DBMS quiz is cancelled. DBMS quiz is not cancelled, it is on 6 Jan',
        'DBMS quiz cancelled is fake, it is not cancelled',
        'DBMS quiz cancelled. Class test is not cancelled',
      ]) {
        final result = saying(text);
        expect(kinds(result), [QuestionKind.conflict], reason: text);
        expect(result.questions.single.deadlineIds, [
          titled(result, 'DBMS quiz').id,
        ]);
      }
    });

    test('asks about other cancelled work', () {
      final result = saying('DBMS quiz cancelled. OS quiz is not cancelled', [
        say('OS quiz on 7 Jan', at(4)),
        say('OS quiz cancelled', at(5, 8), by: 'Priya'),
      ]);
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.questions.single.deadlineIds, [
        titled(result, 'OS quiz').id,
      ]);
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

  group('a refusal in the minute of what it refuses', () {
    /// The result of both messages, which must not depend on their ids.
    ReplayResult together(
      String one,
      String two, {
      List<ChatMessage> before = const [],
    }) {
      ReplayResult ids(String a, String b) => run([
        ...before,
        say(one, at(5), by: 'Priya', id: a),
        say(two, at(5), by: 'Bala', id: b),
      ]);
      final result = ids('a', 'z');
      expect(listed(ids('z', 'a')), listed(result), reason: two);
      expect(kinds(ids('z', 'a')), kinds(result), reason: two);
      return result;
    }

    test('is heard whatever else its message says', () {
      for (final move in [
        'DBMS assignment 2 moved to 8 Jan',
        'DBMS assignment 2 is not cancelled, moved to 8 Jan',
        'DBMS assignment 2 due 8 Jan. No further extension',
      ]) {
        for (final refusal in [
          '8 Jan is wrong for DBMS assignment 2, OS record due 7 Jan',
          'DBMS assignment 2 is not moved to 8 Jan. OS record due 7 Jan',
          '8 Jan is wrong for DBMS assignment 2, OS record moved to 7 Jan',
        ]) {
          final result = together(move, refusal, before: [a2]);
          final reason = '$move / $refusal';
          final d = titled(result, 'DBMS assignment 2');
          expect(d.reminderDates, [jan(6), jan(8)], reason: reason);
          expect(
            kinds(result),
            contains(QuestionKind.conflict),
            reason: reason,
          );
        }
      }
    });

    test('is heard with the old date', () {
      for (final refusal in [
        'DBMS assignment 2 due 6 Jan. No extension',
        'DBMS assignment 2 is not extended. Submit by 6 Jan',
      ]) {
        final result = together(
          'DBMS assignment 2 moved to 8 Jan',
          refusal,
          before: [a2],
        );
        expect(kinds(result), [QuestionKind.conflict], reason: refusal);
        expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      }
    });

    test('a first announcement still comes before a change to it', () {
      final result = together(
        'OS record due 11 Jan. No extension',
        'OS record preponed to 8 Jan',
      );
      expect(listed(result), ['OS record: 8']);
      expect(result.questions, isEmpty);
    });

    test('waits only for a move of the work it refuses', () {
      final work = say('OS assignment 2 due 7 Jan', at(4), id: 'work');
      final result = together(
        'OS assignment 2 is not moved to Friday. DBMS quiz due 8 Jan',
        'DBMS quiz moved to 6 Jan',
        before: [work],
      );
      expect(titled(result, 'DBMS quiz').reminderDates.first, jan(6));
      expect(titled(result, 'DBMS quiz').due, jan(6));
    });

    test('waits for a move that names nothing too', () {
      final result = together(
        'Moved to 8 Jan',
        '8 Jan is wrong for DBMS assignment 2, OS record due 5 Jan',
        before: [say('DBMS assignment 2 due 6 Jan', at(5, 17, 50), id: 'a2')],
      );
      expect(titled(result, 'DBMS assignment 2').reminderDates, [
        jan(6),
        jan(8),
      ]);
      expect(result.questions, hasLength(1));
    });

    test('a cancellation with it never hits work of that minute', () {
      final result = together(
        'DBMS quiz due 14 Jan',
        'DBMS quiz cancelled. 8 Jan is wrong for DBMS assignment 2',
      );
      expect(listed(result), ['DBMS quiz: 14']);
    });
  });
}
