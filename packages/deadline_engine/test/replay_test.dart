import 'package:deadline_engine/src/merge.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

void main() {
  group('a day said of another task', () {
    final os2 = say('OS assignment 2 due tomorrow', at(4, 9));
    const reminder = 'DBMS quiz friday, dont forget OS assignment 2';
    ReplayResult after(List<ChatMessage> before, {int day = 4}) =>
        run([os2, ...before, say(reminder, at(day, 12), by: 'Priya')]);

    void asksAbout8(ReplayResult result, {String? reason}) {
      final d = titled(result, 'OS assignment 2');
      expect(d.due, jan(5), reason: reason);
      expect(d.reminderDates, containsAll([jan(5), jan(8)]), reason: reason);
      final asked = result.questions.where(
        (q) => q.kind == QuestionKind.newOrChange,
      );
      expect(asked.single.deadlineIds, [d.id], reason: reason);
      expect(asked.single.proposed, jan(8), reason: reason);
    }

    test('asks and does not replace the date', () {
      final result = after(const []);
      asksAbout8(result);
      expect(kinds(result), [QuestionKind.newOrChange]);
      expect(titled(result, 'DBMS quiz').due, jan(8));
    });

    test('asks after "postponed" too', () {
      asksAbout8(after([say('OS assignment 2 postponed', at(4, 10))]));
    });

    test('asks when an open question has the date', () {
      asksAbout8(
        after([
          say('OS assignment 2 extended to 8 Jan', at(4, 10), by: 'Priya'),
          say('OS assignment 2 extended to 9 Jan', at(4, 11), by: 'Bala'),
        ]),
      );
    });

    test('asks in the minute of the announcement', () {
      asksAbout8(run([os2, say(reminder, at(4, 9), by: 'Priya', id: 'later')]));
    });

    test('asks once for the same reminder', () {
      final result = after([say(reminder, at(4, 11), by: 'Bala')]);
      asksAbout8(result);
      expect(kinds(result), [QuestionKind.newOrChange]);
    });

    test('is silent when the date is the stored one', () {
      final result = run([
        say('OS assignment 2 due 8 Jan', at(4, 9)),
        say(reminder, at(4, 12), by: 'Priya'),
      ]);
      expect(result.questions, isEmpty);
      expect(listed(result), ['OS assignment 2: 8', 'DBMS quiz: 8']);
    });

    test('makes a new deadline when nothing is stored', () {
      final result = run([say(reminder, at(4))]);
      expect(result.questions, isEmpty);
      expect(listed(result), ['DBMS quiz: 8', 'OS assignment 2: 8']);
    });

    test('settles no dispute about the stored date', () {
      final result = after([
        say('OS assignment 2 extended to 8 Jan', at(4, 10), by: 'Priya'),
        say('No extension for OS assignment 2', at(4, 11), by: 'Bala'),
      ], day: 5);
      final d = titled(result, 'OS assignment 2');
      expect(d.reminderDates, [jan(5), jan(8)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('settles no doubt about a cancellation', () {
      final result = after([
        say('OS assignment 2 cancelled', at(4, 10)),
        say('OS assignment 2 is not cancelled', at(4, 11), by: 'Bala'),
      ]);
      expect(kinds(result), contains(QuestionKind.conflict));
    });

    test('is no answer to a late extension', () {
      final result = run([
        say('OS assignment 2 due 5 Jan', at(4)),
        say('OS assignment 2 extended to next Friday', at(6), by: 'Bala'),
        say(reminder, at(7), by: 'Priya'),
      ]);
      expect(kinds(result), contains(QuestionKind.lateExtension));
    });
  });

  // Due Wednesday the 6th.
  final a2 = say('DBMS assignment 2 submit by Wednesday', at(4), id: 'a2');
  final a1 = say('DBMS assignment 1 submit by 7 Jan', at(4, 17), id: 'a1');
  final moved = say(
    'DBMS assignment 2 moved to Friday',
    at(5),
    by: 'Priya',
    id: 'moved',
  );

  group('a change', () {
    test('change moves the date and keeps history', () {
      final result = run([a2, moved]);
      final d = result.deadlines.single;
      expect(d.id, 'a2#0');
      expect(d.title, 'DBMS assignment 2');
      expect(d.due, jan(8));
      expect(d.reminderDates, [jan(8)]);
      expect(d.history, hasLength(2));
      expect(d.history.first.from, isNull);
      expect(d.history.first.to, jan(6));
      expect(d.history.last.sender, 'Priya');
      expect(d.history.last.from, jan(6));
      expect(d.history.last.to, jan(8));
      expect(d.history.last.reasons, contains('same number: 2'));
      expect(d.messageIds, {'a2', 'moved'});
      expect(d.revision, 1);
      expect(result.questions, isEmpty);
    });

    test('question and hearsay leave everything as it was', () {
      final result = run([
        a2,
        say('Is DBMS assignment 2 moved to Friday?', at(5)),
        say('I think they may postpone DBMS assignment 2 to Friday', at(5, 19)),
      ]);
      expect(result, run([a2]));
      expect(result.deadlines, hasLength(1));
    });

    test('ambiguous change keeps both dates and asks', () {
      final result = run([
        a1,
        a2,
        say('DBMS assignment moved to Friday', at(5), by: 'Priya', id: 'm'),
      ]);
      expect(listed(result), ['DBMS assignment 2: 6', 'DBMS assignment 1: 7']);
      expect(result.deadlines.first.reminderDates, [jan(6), jan(8)]);
      expect(result.deadlines.last.reminderDates, [jan(7), jan(8)]);
      final q = result.questions.single;
      expect(q.id, 'm#0?');
      expect(q.messageId, 'm');
      expect(q.kind, QuestionKind.whichDeadline);
      expect(q.deadlineIds, unorderedEquals(['a1#0', 'a2#0']));
      expect(q.proposed, jan(8));
    });

    test('possible earlier date is added to reminders', () {
      final result = run([
        a1,
        a2,
        say('DBMS assignment preponed to Tuesday', at(4, 20), by: 'Priya'),
      ]);
      expect(result.deadlines.first.due, jan(6));
      expect(result.deadlines.first.reminderDates, [jan(5), jan(6)]);
      expect(result.deadlines.last.reminderDates, [jan(5), jan(7)]);
    });

    test('a change with two possible dates is not applied', () {
      final result = run([
        a2,
        say('DBMS assignment 2 moved to next Friday', at(5), by: 'Priya'),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.reminderDates, [jan(6), jan(8), jan(15)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.whichDate);
      expect(q.deadlineIds, ['a2#0']);
      expect((q.proposed, q.alternative), (jan(8), jan(15)));
    });

    test('a confirmation adds history and nothing else', () {
      final result = run([
        a2,
        say(
          'No extension for DBMS assignment 2, Wednesday only',
          at(5),
          by: 'Priya',
        ),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.history.last.sender, 'Priya');
      expect(d.history.last.from, jan(6));
      expect(d.history.last.to, jan(6));
      expect(d.revision, 0);
      expect(result.questions, isEmpty);
    });

    test('a confirmation never applies the date it names', () {
      final result = run([
        a2,
        say('No extension for DBMS assignment 2 to Friday', at(5)),
      ]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.questions, isEmpty);
    });

    test('one that fits nothing asks whether it is new', () {
      final result = run([
        a2,
        say('OS record moved to Friday', at(5), by: 'Priya'),
        say('OS record cancelled', at(5, 19), by: 'Priya'),
      ]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.deadlines.single.reminderDates, [jan(6)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.newOrChange);
      expect(q.deadlineIds, isEmpty);
      expect(q.proposed, jan(8));
    });

    test('two unmatched changes to the same day are two questions', () {
      final result = run([
        say('OS record moved to Friday', at(4), id: 'x'),
        say('DBMS quiz moved to Friday', at(4, 19), id: 'y'),
        say('DBMS quiz moved to Friday', at(4, 20), id: 'z'),
      ]);
      expect([for (final q in result.questions) q.id], ['x#0?', 'y#0?']);
    });

    test('an unknown subject word is passed on', () {
      final result = run([
        a2,
        say('DSA assignment moved to Friday', at(5), by: 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(6));
      expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.unknownSubject);
      expect(q.subjectWord, 'DSA');
    });

    test('an unknown subject word asks even with no deadline to offer', () {
      final result = run([say('DSA assignment moved to Friday', at(5))]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.unknownSubject);
      expect(q.deadlineIds, isEmpty);
      expect(q.proposed, jan(8));
    });
  });

  group('an announcement', () {
    test('ambiguous new Friday uses the earlier date with checkDate', () {
      // Sent on Friday the 8th.
      final result = run([say('OS record due Friday', at(8, 9), id: 'n')]);
      final d = result.deadlines.single;
      expect(d.due, jan(8));
      expect(d.flags, {DeadlineFlag.checkDate});
      expect(d.reminderDates, [jan(8), jan(15)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.whichDate);
      expect(q.deadlineIds, ['n#0']);
      expect((q.proposed, q.alternative), (jan(8), jan(15)));
    });

    test('a clear date settles the ambiguous one', () {
      final first = say('OS record due Friday', at(8, 9));
      for (final (text, day) in [
        ('OS record due 8 Jan', 8),
        ('OS record moved to 15 Jan', 15),
      ]) {
        final result = run([first, say(text, at(8, 10))]);
        expect(result.deadlines.single.due, jan(day));
        expect(result.deadlines.single.flags, isEmpty);
        expect(result.deadlines.single.reminderDates, [jan(day)]);
        expect(result.questions, isEmpty);
      }
    });

    test('an ambiguous repeat leaves the check open', () {
      final result = run([
        say('OS record due Friday', at(8, 9)),
        say('OS record due Friday', at(8, 10), by: 'Priya'),
      ]);
      expect(result.deadlines.single.flags, {DeadlineFlag.checkDate});
      expect(result.deadlines.single.history, hasLength(2));
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('a weekly task named again on its own day asks about next week', () {
      final result = run([
        say('OS record due 8 Jan', at(4)),
        say('OS record due Friday', at(8, 9)),
      ]);
      expect(listed(result), ['OS record: 8']);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(15)]);
      expect(result.questions.single.kind, QuestionKind.newOrChange);
      expect(result.questions.single.proposed, jan(15));
    });

    test('repeat announcement does not duplicate', () {
      final result = run([
        a2,
        say('DBMS assignment 2 due 6 Jan', at(5), by: 'Priya'),
        say('DBMS assignment due Wednesday', at(5, 19), by: 'Bala'),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.history, hasLength(3));
      expect(d.history.last.from, d.history.last.to);
      expect(d.revision, 0);
      expect(result.questions, isEmpty);
    });

    test('a repeat without a time keeps the known time', () {
      final result = run([
        say('DBMS assignment 2 due 6 Jan 5 pm', at(4)),
        say('DBMS assignment 2 due 6 Jan', at(5), by: 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(6, 17));
      expect(result.deadlines.single.revision, 0);
    });

    test('a move to another day without a time keeps the time', () {
      final result = run([
        say('DBMS assignment 2 due 6 Jan 5 pm', at(4)),
        say('DBMS assignment 2 moved to 8 Jan', at(5), by: 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(8, 17));
    });

    test('the same number with another date is a change', () {
      final result = run([
        a2,
        say('DBMS assignment 2 due 8 Jan', at(5), by: 'Priya'),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(8));
      expect(d.history.last.from, jan(6));
      expect(d.revision, 1);
      expect(result.questions, isEmpty);
    });

    test('numberless later announcement asks newOrChange', () {
      final result = run([
        a2,
        say('DBMS assignment due 8 Jan', at(5), by: 'Priya'),
      ]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.newOrChange);
      expect(q.deadlineIds, ['a2#0']);
      expect(q.proposed, jan(8));
    });

    test('a repeated question is asked once', () {
      final result = run([
        a2,
        say('DBMS assignment due 8 Jan', at(5), by: 'Priya', id: 'first'),
        say('DBMS assignment due 8 Jan', at(5, 19), by: 'Bala', id: 'second'),
      ]);
      expect(result.questions.single.messageId, 'first');
    });

    test('numberless earlier announcement is applied at once', () {
      final result = run([
        a2,
        say('DBMS assignment due 5 Jan', at(4, 20), by: 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(5));
      expect(result.deadlines.single.history.last.from, jan(6));
      expect(result.questions, isEmpty);
    });

    test('a numberless one that fits two deadlines asks which', () {
      final result = run([a1, a2, say('DBMS assignment due 5 Jan', at(4, 20))]);
      expect(listed(result), ['DBMS assignment 2: 6', 'DBMS assignment 1: 7']);
      expect(kinds(result), [QuestionKind.whichDeadline]);
      expect(result.deadlines.last.reminderDates, [jan(5), jan(7)]);
    });

    test('a numberless one on the date of one of two repeats that one', () {
      final result = run([a1, a2, say('DBMS assignment due 7 Jan', at(5))]);
      expect(result.questions, isEmpty);
      expect(titled(result, 'DBMS assignment 1').history, hasLength(2));
      expect(titled(result, 'DBMS assignment 2').history, hasLength(1));
    });

    test('without a subject another date never replaces the first', () {
      final result = run([
        say('assignment due 8 Jan', at(4)),
        say('assignment due 6 Jan', at(4, 20), by: 'Priya'),
      ]);
      expect(listed(result), ['assignment: 8']);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
      expect(kinds(result), [QuestionKind.newOrChange]);
    });

    test('an unknown subject is recognised when it comes again', () {
      final result = run([
        say('DSA quiz on 14 Jan', at(4)),
        say('DSA quiz on 14 Jan', at(5), by: 'Priya'),
      ]);
      expect(listed(result), ['DSA quiz: 14']);
    });

    test('weekly announcement after the due date is a new deadline', () {
      final result = run([
        say('OS record due 6 Jan', at(4)),
        say('OS record due 13 Jan', at(7), id: 'next'),
      ]);
      expect(listed(result), ['OS record: 6', 'OS record: 13']);
      expect(result.deadlines.last.id, 'next#0');
      expect(result.questions, isEmpty);
    });
  });

  group('an extension', () {
    test('extended by 2 days counts from the current date', () {
      final result = run([
        a2,
        say('DBMS assignment 2 moved to 7 Jan', at(5), by: 'Priya'),
        say('DBMS assignment 2 extended by 2 days', at(6, 10), by: 'Priya'),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(9));
      expect(d.reminderDates, [jan(9)]);
      expect(d.history.last.from, jan(7));
      expect(d.revision, 2);
    });

    test('days that only repeat the last move are not added to it', () {
      final result = run([
        a2,
        moved,
        say('DBMS assignment 2 extended by 2 days', at(6, 10), by: 'Bala'),
      ]);
      expect(result.deadlines.single.due, jan(8));
      expect(result.deadlines.single.reminderDates, [jan(8), jan(10)]);
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('an extension of an unsure date leaves the check open', () {
      final result = run([
        say('OS record due Friday', at(8, 9)),
        say('OS record extended by 2 days', at(8, 10)),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(8));
      expect(d.flags, {DeadlineFlag.checkDate});
      expect(d.reminderDates, [jan(8), jan(10), jan(15)]);
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('late extension asks', () {
      final result = run([
        a2,
        say('DBMS assignment 2 extended to Friday', at(7), by: 'Priya'),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.reminderDates, [jan(6), jan(8)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.lateExtension);
      expect(q.deadlineIds, ['a2#0']);
      expect(q.proposed, jan(8));
    });

    test('a late extension by days proposes the counted date', () {
      final result = run([
        a2,
        say('DBMS assignment 2 extended by 3 days', at(7), by: 'Priya'),
      ]);
      expect(result.questions.single.kind, QuestionKind.lateExtension);
      expect(result.questions.single.proposed, jan(9));
    });

    test('more than two days late asks whether it is new', () {
      final result = run([
        a2,
        say('DBMS assignment 2 extended to 12 Jan', at(9, 9), by: 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(6));
      expect(result.questions.single.kind, QuestionKind.newOrChange);
      expect(result.questions.single.proposed, jan(12));
    });
  });

  group('a postponement', () {
    final postponed = say(
      'DBMS assignment 2 postponed, date later',
      at(5),
      by: 'Priya',
    );

    test('postponed without date keeps reminders and sets the flag', () {
      final result = run([a2, postponed]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.reminderDates, [jan(6)]);
      expect(d.flags, {DeadlineFlag.postponedNoDate});
      expect(d.history.last.sender, 'Priya');
      expect(d.revision, 1);
      expect(result.questions, isEmpty);
    });

    test('a date given later clears the flag', () {
      for (final text in [
        'DBMS assignment 2 moved to 14 Jan',
        'DBMS assignment 2 due 14 Jan',
        'DBMS assignment due 14 Jan',
      ]) {
        final result = run([a2, postponed, say(text, at(9))]);
        expect(listed(result), ['DBMS assignment 2: 14'], reason: text);
        expect(result.deadlines.single.flags, isEmpty);
        expect(result.questions, isEmpty);
      }
    });

    test('the old date said again does not clear the flag', () {
      final result = run([a2, postponed, say(a2.text, at(5, 19), by: 'Bala')]);
      expect(result.deadlines.single.flags, {DeadlineFlag.postponedNoDate});
    });
  });

  group('conflicting changes', () {
    ChatMessage move(String day, DateTime when, String by) =>
        say('DBMS assignment 2 moved to $day', when, by: by);
    final toFriday = move('8 Jan', at(5, 10), 'Priya');
    final toThursday = move('7 Jan', at(5, 12), 'Bala');

    test('conflicting changes restore the old date and ask', () {
      final result = run([a2, toFriday, toThursday]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.reminderDates, [jan(6), jan(7), jan(8)]);
      expect(d.history, hasLength(3));
      expect(d.history.last.sender, 'Bala');
      expect(d.history.last.from, jan(8));
      expect(d.history.last.to, jan(6));
      expect(d.revision, 2);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.conflict);
      expect(q.deadlineIds, ['a2#0']);
      expect((q.proposed, q.alternative), (jan(7), jan(8)));
    });

    test('the old announcement sent again is a conflict too', () {
      final result = run([a2, toFriday, say(a2.text, at(5, 12), by: 'Bala')]);
      expect(result.deadlines.single.due, jan(6));
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('a third date keeps every date in the reminders', () {
      final result = run([
        a2,
        toFriday,
        toThursday,
        move('5 Jan', at(5, 13), 'Chitra'),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.reminderDates, [jan(5), jan(6), jan(7), jan(8)]);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.conflict);
      expect((q.proposed, q.alternative), (jan(5), jan(8)));
    });

    test('a date its sender replaced is no longer asked about', () {
      final result = run([
        a2,
        toFriday,
        toThursday,
        move('9 Jan', at(5, 13), 'Bala'),
      ]);
      final q = result.questions.single;
      expect((q.proposed, q.alternative), (jan(8), jan(9)));
      expect(result.deadlines.single.reminderDates, [jan(6), jan(8), jan(9)]);
    });

    test('it ends when the other sender agrees', () {
      final result = run([
        a2,
        toFriday,
        toThursday,
        move('7 Jan', at(5, 13), 'Priya'),
      ]);
      expect(result.deadlines.single.due, jan(7));
      expect(result.deadlines.single.reminderDates, [jan(7)]);
      expect(result.questions, isEmpty);
    });

    test('the window is six hours', () {
      final inside = run([a2, toFriday, move('7 Jan', at(5, 16), 'Bala')]);
      expect(inside.deadlines.single.due, jan(6));
      final outside = run([a2, toFriday, move('7 Jan', at(5, 16, 1), 'Bala')]);
      expect(outside.deadlines.single.due, jan(7));
      expect(outside.questions, isEmpty);
    });

    test('one sender correcting themselves is not a conflict', () {
      final result = run([a2, toFriday, move('7 Jan', at(5, 12), 'Priya')]);
      expect(result.deadlines.single.due, jan(7));
      expect(result.questions, isEmpty);
    });

    test('one sender in the same minute is, as the order is unknown', () {
      final result = run([a2, toFriday, move('7 Jan', at(5, 10), 'Priya')]);
      expect(result.deadlines.single.due, jan(6));
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('a date its own sender took back is not restored', () {
      final result = run([
        a2,
        toFriday,
        move('9 Jan', at(5, 10, 30), 'Priya'),
        move('7 Jan', at(5, 11), 'Bala'),
      ]);
      expect(result.deadlines.single.due, jan(6));
      expect(result.deadlines.single.reminderDates, [jan(6), jan(7), jan(9)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('two people giving the same date agree', () {
      final result = run([a2, toFriday, move('8 Jan', at(5, 12), 'Bala')]);
      expect(result.deadlines.single.due, jan(8));
      expect(result.deadlines.single.revision, 2);
      expect(result.questions, isEmpty);
    });

    test('a postponed deadline stays postponed', () {
      final result = run([
        a2,
        say('DBMS assignment 2 postponed, date later', at(5, 9)),
        toFriday,
        toThursday,
      ]);
      expect(result.deadlines.single.due, jan(6));
      expect(result.deadlines.single.flags, {DeadlineFlag.postponedNoDate});
    });
  });

  group('a cancellation', () {
    test('cancelled deadline stays in the list as cancelled', () {
      final result = run([
        a2,
        say('DBMS assignment 2 cancelled', at(5), by: 'Priya'),
      ]);
      final d = result.deadlines.single;
      expect(d.status, DeadlineStatus.cancelled);
      expect(d.due, jan(6));
      expect(d.reminderDates, [jan(6)]);
      expect(d.history.last.from, jan(6));
      expect(d.history.last.to, isNull);
      expect(d.history.last.sender, 'Priya');
      expect(d.revision, 1);
      expect(result.questions, isEmpty);
    });

    test('said twice does not ask about the other work', () {
      final result = run([
        say('OS quiz on 14 Jan', at(4)),
        say('OS assignment 1 due 13 Jan', at(4, 19)),
        say('OS quiz cancelled', at(5), by: 'Priya'),
        say('OS quiz cancelled', at(5, 19), by: 'Bala'),
      ]);
      expect(listed(result), ['OS assignment 1: 13', 'OS quiz: 14 cancelled']);
      expect(result.questions, isEmpty);
    });

    test('one that may repeat another cancellation asks', () {
      for (final (first, second, cancelled, echo) in [
        (
          'DBMS assignment 2 due 13 Jan',
          'DBMS assignment 3 due 14 Jan',
          'DBMS assignment 2 cancelled',
          'DBMS assignment cancelled',
        ),
        (
          'DBMS quiz on 13 Jan',
          'OS quiz on 14 Jan',
          'DBMS quiz cancelled',
          'quiz cancelled',
        ),
      ]) {
        final result = run([
          say(first, at(5, 9)),
          say(second, at(5, 9, 5), id: 'other'),
          say(cancelled, at(5, 10)),
          say(echo, at(5, 11)),
        ]);
        expect(
          [for (final d in result.deadlines) d.status],
          [DeadlineStatus.cancelled, DeadlineStatus.open],
          reason: echo,
        );
        expect(kinds(result), [QuestionKind.whichDeadline]);
        expect(result.questions.single.deadlineIds, ['other#0']);
      }
    });

    test('announced again it is a new deadline', () {
      final result = run([
        a2,
        say('DBMS assignment 2 cancelled', at(5), by: 'Priya'),
        say('DBMS assignment 2 due 14 Jan', at(5, 19), by: 'Bala'),
      ]);
      expect(listed(result), [
        'DBMS assignment 2: 6 cancelled',
        'DBMS assignment 2: 14',
      ]);
    });
  });

  group('open questions', () {
    final which = say('DBMS assignment moved to Friday', at(5), by: 'Priya');

    test('the proposed date for the asked deadline drops the question', () {
      final result = run([
        a2,
        say('DBMS assignment due 8 Jan', at(5), by: 'Priya'),
        say('DBMS assignment 2 moved to 8 Jan', at(5, 19), by: 'Priya'),
      ]);
      expect(result.questions, isEmpty);
    });

    test('the proposed date given to one of two settles it', () {
      final result = run([
        a1,
        a2,
        which,
        say('DBMS assignment 1 moved to 8 Jan', at(5, 19), by: 'Priya'),
      ]);
      expect(result.questions, isEmpty);
      expect(titled(result, 'DBMS assignment 2').reminderDates, [jan(6)]);
    });

    test('another date for one of two still asks about the other', () {
      final result = run([
        a1,
        a2,
        which,
        say('DBMS assignment 1 moved to 9 Jan', at(5, 19), by: 'Priya'),
      ]);
      expect(result.questions.single.deadlineIds, ['a2#0']);
      expect(titled(result, 'DBMS assignment 1').reminderDates, [jan(9)]);
      expect(titled(result, 'DBMS assignment 2').reminderDates, [
        jan(6),
        jan(8),
      ]);
    });

    test('the old date said again does not drop a possible earlier one', () {
      final result = run([
        a1,
        a2,
        say('DBMS assignment preponed to Tuesday', at(4, 20), by: 'Priya'),
        say('DBMS assignment 2 due 6 Jan', at(4, 21), by: 'Bala'),
      ]);
      expect(titled(result, 'DBMS assignment 2').reminderDates, [
        jan(5),
        jan(6),
      ]);
    });
  });

  group('deleted messages', () {
    test('a deleted source still counts and is marked', () {
      final d = run([say(a2.text, at(4), deleted: true), moved])
          .deadlines
          .single;
      expect(d.due, jan(8));
      expect(d.flags, {DeadlineFlag.sourceDeleted});
    });

    test('a deleted move to a later date only asks', () {
      final result = run([
        a2,
        say(moved.text, at(5), by: 'Priya', deleted: true),
      ]);
      final d = result.deadlines.single;
      expect(d.due, jan(6));
      expect(d.flags, {DeadlineFlag.sourceDeleted});
      expect(d.reminderDates, [jan(6), jan(8)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('a deleted repeat does not mark the deadline', () {
      final result = run([a2, say(a2.text, at(5), by: 'Bala', deleted: true)]);
      expect(result.deadlines.single.flags, isEmpty);
    });
  });

  group('the messages as a whole', () {
    test('gap filled later gives the same result as full history', () {
      final whole = [
        a1,
        a2,
        moved,
        say('DBMS assignment 1 cancelled', at(5, 20), by: 'Bala'),
        say('OS record due 13 Jan', at(6)),
      ];
      final early = mergeMessages(const [], [whole[0], whole[1], whole[4]]);
      expect(run(early), isNot(run(whole)));
      expect(run(mergeMessages(early, whole.sublist(2, 4))), run(whole));
    });

    test('two groups never affect each other', () {
      final here = [a1, a2];
      final there = [
        say('DBMS assignment 2 due 12 Jan', at(4), group: 'other'),
        say('DBMS assignment 1 cancelled', at(5), group: 'other'),
        say(
          'DBMS assignment 2 moved to 13 Jan',
          at(5, 19),
          group: 'other',
          by: 'Priya',
        ),
      ];
      final both = run([...here, ...there]);
      expect(
        both.deadlines.where((d) => d.groupId == 'class'),
        run(here).deadlines,
      );
      expect(
        both.deadlines.where((d) => d.groupId == 'other'),
        run(there).deadlines,
      );
      expect(both.deadlines, hasLength(3));
    });

    test('a message handled twice changes nothing the second time', () {
      final extended = say('DBMS assignment 2 extended by 2 days', at(5));
      final once = run([a2, extended]);
      expect(run([a2, extended, extended, a2]), once);
      expect(once.deadlines.single.due, jan(8));
    });

    test('of two copies with one id the readable one counts', () {
      final gone = say('This message was deleted', at(4), id: 'a2');
      expect(run([gone, a2]), run([a2]));
      expect(run([a2, gone]).deadlines, hasLength(1));
    });

    test('an announcement comes before a change in the same minute', () {
      final change = say(moved.text, at(4), by: 'Priya', id: 'a');
      final announced = say(a2.text, at(4), id: 'b');
      final result = run([change, announced]);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(run([announced, change]), result);
    });

    test('deadlines and questions come in a fixed order', () {
      final result = run([
        say('OS quiz on 14 Jan', at(4, 9), id: 'z'),
        say('DBMS quiz on 14 Jan', at(4, 10), id: 'c'),
        say('DBMS record moved to 9 Jan', at(4, 12), id: 'y'),
        say('OS record moved to 9 Jan', at(4, 12), id: 'x'),
        say('OS assignment 1 due 13 Jan', at(4, 13), id: 'w'),
      ]);
      expect([for (final d in result.deadlines) d.id], ['w#0', 'c#0', 'z#0']);
      expect([for (final q in result.questions) q.messageId], ['x', 'y']);
    });
  });

  group('preponed to a later date', () {
    final quiz = say('DBMS quiz on 8 Jan', at(4, 9), id: 'quiz');

    void asks8or14(ReplayResult result, {String? reason}) {
      expect(listed(result), ['DBMS quiz: 8'], reason: reason);
      final d = result.deadlines.single;
      expect(d.reminderDates, [jan(8), jan(14)], reason: reason);
      final q = result.questions.single;
      expect(q.kind, QuestionKind.whichDate, reason: reason);
      expect((q.proposed, q.alternative), (jan(8), jan(14)), reason: reason);
    }

    test('never moves it later', () {
      for (final text in [
        'DBMS quiz preponed to 14 Jan',
        'DBMS quiz prepone to 14 Jan',
      ]) {
        final result = run([quiz, say(text, at(5), by: 'Priya')]);
        asks8or14(result, reason: text);
      }
    });

    test('nor without a name', () {
      final result = run([quiz, say('Preponed to 14 Jan', at(5), by: 'Priya')]);
      expect(listed(result), ['DBMS quiz: 8']);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(14)]);
      expect(result.questions, hasLength(1));
    });

    test('nor when the student says which one it is about', () {
      final result = run(
        [
          quiz,
          say('OS quiz on 9 Jan', at(4, 10), id: 'os'),
          say('Quiz preponed to 14 Jan', at(5), by: 'Priya', id: 'preponed'),
        ],
        [
          AnswerDeadline(
            madeAt: at(5, 20),
            questionId: 'preponed#0?',
            deadlineId: 'quiz#0',
            isNew: false,
          ),
        ],
      );
      final d = titled(result, 'DBMS quiz');
      expect(d.due, jan(8));
      expect(d.reminderDates, [jan(8), jan(14)]);
      expect(kinds(result), [QuestionKind.whichDate]);
    });

    test('nor after a move that someone else just gave', () {
      final result = run([
        quiz,
        say('DBMS quiz moved to 11 Jan', at(5, 9), by: 'Priya'),
        say('DBMS quiz preponed to 14 Jan', at(5, 10), by: 'Bala'),
      ]);
      final d = result.deadlines.single;
      expect(d.due.compareTo(jan(11)), lessThanOrEqualTo(0));
      expect(d.reminderDates, containsAll([jan(11), jan(14)]));
      expect(result.questions, hasLength(1));
    });

    test('nor back to a later date that was just moved', () {
      final result = run([
        say('DBMS quiz on 12 Jan', at(4, 9)),
        say('DBMS quiz moved to 8 Jan', at(5, 9), by: 'Priya'),
        say('DBMS quiz preponed to 11 Jan', at(5, 10), by: 'Bala'),
      ]);
      expect(listed(result), ['DBMS quiz: 8']);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(11)]);
    });

    test('is settled by a plain date', () {
      final result = run([
        quiz,
        say('DBMS quiz preponed to 14 Jan', at(5), by: 'Priya'),
        say('DBMS quiz moved to 14 Jan', at(6), by: 'Priya'),
      ]);
      expect(listed(result), ['DBMS quiz: 14']);
      expect(result.questions, isEmpty);
    });

    test('an earlier date applies, also when it is called postponed', () {
      for (final text in [
        'DBMS quiz preponed to 7 Jan',
        'DBMS quiz postponed to 7 Jan',
      ]) {
        final result = run([quiz, say(text, at(5), by: 'Priya')]);
        expect(listed(result), ['DBMS quiz: 7'], reason: text);
        expect(result.questions, isEmpty, reason: text);
      }
    });

    test('leaves the own date', () {
      final result = run(
        [quiz, say('DBMS quiz preponed to 14 Jan', at(5), by: 'Priya')],
        [SetDate(madeAt: at(4, 12), deadlineId: 'quiz#0', due: jan(7))],
      );
      expect(listed(result), ['DBMS quiz: 7']);
      expect(kinds(result), [QuestionKind.ownDateChanged]);
    });
  });

  group('extended by days while the date is in doubt', () {
    final quiz = [
      say('DBMS quiz due 14 Jan', at(4, 9)),
      say('DBMS quiz due next Friday', at(4, 10), by: 'Priya'),
    ];
    final longer = say('DBMS quiz extended by 2 days', at(5), by: 'Bala');

    test('keeps the question and its reminders, and adds the new date', () {
      final result = run([...quiz, longer]);
      expect(listed(result), ['DBMS quiz: 14']);
      expect(kinds(result), [QuestionKind.whichDate]);
      expect(result.deadlines.single.reminderDates, [
        jan(8),
        jan(14),
        jan(15),
        jan(16),
      ]);
    });

    test('leaves a first date that can mean two', () {
      final result = run([quiz.last, longer]);
      expect(listed(result), ['DBMS quiz: 8']);
      expect(kinds(result), [QuestionKind.whichDate]);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(10), jan(15)]);
    });

    test('said again it counts once', () {
      final result = run([
        ...quiz,
        longer,
        say(longer.text, at(5, 20), by: 'Chitra'),
        say(longer.text, at(6, 20), by: 'Bala'),
      ]);
      expect(listed(result), ['DBMS quiz: 14']);
      expect(result.deadlines.single.reminderDates.last, jan(16));
      expect(result.questions, hasLength(1));
    });

    test('keeps a conflict, of two dates or of a move and its denial', () {
      final work = say('DBMS assignment 2 due 6 Jan', at(4, 9));
      final moved = say(
        'DBMS assignment 2 moved to 8 Jan',
        at(4, 10),
        by: 'Priya',
      );
      const text = 'DBMS assignment 2 extended by 3 days';
      for (final (other, due, dates) in [
        ('DBMS assignment 2 moved to 11 Jan', 6, [6, 8, 9, 11]),
        ('DBMS assignment 2 is not extended', 8, [6, 8, 11]),
        ('8 Jan is wrong for DBMS assignment 2', 8, [6, 8, 11]),
      ]) {
        for (final by in ['Priya', 'Chitra']) {
          for (final time in [at(4, 12), at(5, 20)]) {
            final result = run([
              work,
              moved,
              say(other, at(4, 11), by: 'Bala'),
              say(text, time, by: by),
            ]);
            expect(listed(result), ['DBMS assignment 2: $due'], reason: other);
            expect(kinds(result), [QuestionKind.conflict], reason: other);
            expect(
              result.deadlines.single.reminderDates,
              dates.map(jan),
              reason: other,
            );
          }
        }
      }
    });

    group('keeps the question which work moved', () {
      ReplayResult after(int day, String text) => run([
        say('DBMS assignment 2 due 6 Jan', at(4, 9), id: 'a2'),
        say('OS record due $day Jan', at(4, 9), id: 'os'),
        say('DBMS assignment 2 moved to 8 Jan', at(4, 10), by: 'Priya'),
        say('Yes moved to 8 Jan', at(4, 11), by: 'Bala'),
        say(text, at(4, 20), by: 'Chitra'),
      ]);

      test('with its date', () {
        final result = after(11, 'OS record extended by 2 days');
        final record = titled(result, 'OS record');
        expect(record.due, jan(13));
        expect(record.reminderDates, [jan(8), jan(13)]);
        final question = result.questions.single;
        expect(question.kind, QuestionKind.whichDeadline);
        expect(question.deadlineIds, unorderedEquals(['a2#0', 'os#0']));
        expect(question.proposed, jan(8));
      });

      test('unless the counted date is the one it asks about', () {
        final result = run([
          say('DBMS quiz on 6 Jan', at(4, 9)),
          say('OS quiz on 7 Jan', at(4, 9)),
          say('Quiz moved to 8 Jan', at(4, 10), by: 'Priya'),
          say('DBMS quiz extended by 2 days', at(4, 11), by: 'Bala'),
        ]);
        expect(titled(result, 'DBMS quiz').due, jan(8));
        expect(result.questions, isEmpty);
      });

      test('but not after a plain date', () {
        final result = after(11, 'OS record moved to 13 Jan');
        expect(titled(result, 'OS record').reminderDates, [jan(13)]);
      });
    });

    test('someone else can disagree with it', () {
      final result = run([
        ...quiz,
        longer,
        say('DBMS quiz moved to 18 Jan', at(5, 19), by: 'Priya'),
      ]);
      expect(listed(result), ['DBMS quiz: 14']);
      expect(
        kinds(result),
        unorderedEquals([QuestionKind.whichDate, QuestionKind.conflict]),
      );
    });

    test('a plain date still settles it', () {
      final result = run([
        ...quiz,
        longer,
        say('DBMS quiz moved to 16 Jan', at(6), by: 'Priya'),
      ]);
      expect(listed(result), ['DBMS quiz: 16']);
      expect(result.questions, isEmpty);
    });

    test('and so does the student', () {
      final chat = [...quiz, longer];
      final question = run(chat).questions.single;
      for (final day in [8, 16]) {
        final result = run(chat, [
          AnswerDate(madeAt: at(5, 20), questionId: question.id, due: jan(day)),
        ]);
        expect(listed(result), ['DBMS quiz: $day']);
        expect(result.questions, isEmpty);
      }
    });
  });
}
