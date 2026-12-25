import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// The student's changes around a message that only puts a date right, only
/// gives a time, or counts days back.
void main() {
  final record = say('OS record due 11 Jan', at(4, 8), id: 'os');
  final a2 = say('DBMS assignment 2 due 8 Jan', at(4, 9), id: 'a2');
  final quiz = say('DBMS quiz due 14 Jan', at(4, 9), id: 'quiz');

  ChatMessage sorry({String by = 'Arun'}) =>
      say('Sorry its 7 Jan', at(4, 12), by: by, id: 'x');
  final time = say('DBMS quiz is at 3 pm', at(4, 12), by: 'Bala', id: 'x');
  final back = say(
    'DBMS quiz preponed by 2 days',
    at(4, 12),
    by: 'Bala',
    id: 'x',
  );
  final submit = say(
    'Submit DBMS record by 5 pm',
    at(4, 12),
    by: 'Bala',
    id: 'x',
  );

  final before = at(4, 10), after = at(4, 21);
  Tick tick(String id, DateTime when, {bool ticked = true}) =>
      Tick(madeAt: when, deadlineId: id, ticked: ticked);
  SetDate setDate(String id, int day, DateTime when) =>
      SetDate(madeAt: when, deadlineId: id, due: jan(day));
  Dismiss dismiss(String id, DateTime when) =>
      Dismiss(madeAt: when, deadlineId: id);
  UndoChange undo(String id) =>
      UndoChange(madeAt: after, deadlineId: id, messageId: 'x');
  AnswerDeadline choose(String? id, {bool isNew = false}) => AnswerDeadline(
    madeAt: after,
    questionId: 'x#0?',
    deadlineId: id,
    isNew: isNew,
  );
  AnswerDate answer(int day) =>
      AnswerDate(madeAt: after, questionId: 'x#0?', due: jan(day));

  /// Each question as "kind: deadlines, first date, last date".
  List<String> asked(ReplayResult result) => [
    for (final q in result.questions)
      [
        '${q.kind.name}: ${q.deadlineIds.join(' ')}',
        for (final date in [q.proposed, q.alternative])
          if (date != null) date.day.day,
      ].join(', '),
  ];

  group('a correction', () {
    test('asks against an own date', () {
      for (final by in ['Arun', 'Bala']) {
        final result = run(
          [record, a2, sorry(by: by)],
          [setDate('a2#0', 9, before)],
        );
        expect(listed(result), ['DBMS assignment 2: 9', 'OS record: 11']);
        expect(asked(result), ['ownDateChanged: a2#0, 7'], reason: by);
      }
      final later = run([record, a2, sorry()], [setDate('a2#0', 9, after)]);
      expect(listed(later), ['DBMS assignment 2: 9', 'OS record: 11']);
      expect(later.questions, isEmpty);
    });

    test('of a dismissed deadline moves no other work', () {
      for (final by in ['Arun', 'Bala']) {
        final result = run(
          [record, a2, sorry(by: by)],
          [dismiss('a2#0', before)],
        );
        expect(listed(result), ['OS record: 11'], reason: by);
        expect(result.questions, isEmpty, reason: by);
      }
      final revived = run(
        [record, a2, sorry()],
        [dismiss('a2#0', before), tick('a2#0', after, ticked: false)],
      );
      expect(listed(revived), ['DBMS assignment 2: 7', 'OS record: 11']);
      expect(listed(run([record, a2, sorry()], [dismiss('a2#0', after)])), [
        'OS record: 11',
      ]);
    });

    test('that fits a listed and a dismissed deadline asks', () {
      final both = say(
        'DBMS quiz 1 due 14 Jan\nOS record due 18 Jan',
        at(4, 9),
        id: 'b',
      );
      final result = run([both, sorry()], [dismiss('b#0', before)]);
      expect(listed(result), ['OS record: 18']);
      expect(asked(result), ['whichDate: b#1, 7, 18']);
      final none = run(
        [both, sorry()],
        [dismiss('b#0', before), dismiss('b#1', before)],
      );
      expect(none.deadlines, isEmpty);
      expect(none.questions, isEmpty);
    });

    test('keeps a tick and can be undone', () {
      for (final when in [before, after]) {
        final result = run([record, a2, sorry()], [tick('a2#0', when)]);
        expect(titled(result, 'DBMS assignment 2').ticked, isTrue);
        expect(titled(result, 'DBMS assignment 2').due, jan(7));
      }
      final undone = run([record, a2, sorry()], [undo('a2#0')]);
      expect(listed(undone), ['DBMS assignment 2: 8', 'OS record: 11']);
      expect(undone.questions, isEmpty);
      final asks = run([record, a2, sorry(by: 'Bala')], [undo('a2#0')]);
      expect(listed(asks), ['DBMS assignment 2: 8', 'OS record: 11']);
      expect(asks.questions, isEmpty);
    });

    test('takes an answer about its date', () {
      for (final day in [7, 8]) {
        final result = run([record, a2, sorry(by: 'Bala')], [answer(day)]);
        expect(listed(result), ['DBMS assignment 2: $day', 'OS record: 11']);
        expect(result.questions, isEmpty);
      }
    });

    test('goes where the student said', () {
      for (final by in ['Arun', 'Bala']) {
        final chat = [record, a2, sorry(by: by)];
        final it = run(chat, [choose('a2#0')]);
        expect(listed(it), ['DBMS assignment 2: 7', 'OS record: 11']);
        final other = run(chat, [choose('os#0')]);
        expect(listed(other), ['OS record: 7', 'DBMS assignment 2: 8']);
        final none = run(chat, [choose(null)]);
        expect(listed(none), ['DBMS assignment 2: 8', 'OS record: 11']);
        for (final result in [it, other, none]) {
          expect(result.questions, isEmpty, reason: by);
        }
      }
    });

    test('with only a time keeps the day of the chosen deadline', () {
      final both = say(
        'DBMS quiz 1 due 14 Jan\nOS record due 18 Jan',
        at(4, 9),
        id: 'b',
      );
      final time = say('Sorry, 3 pm', at(4, 12), id: 'x');
      expect(asked(run([both, time])), ['whichDeadline: b#0 b#1, 14, 18']);
      expect(listed(run([both, time], [choose('b#0')])), [
        'DBMS quiz 1: 14 at 15',
        'OS record: 18',
      ]);
      expect(listed(run([both, time], [choose('b#1')])), [
        'DBMS quiz 1: 14',
        'OS record: 18 at 15',
      ]);
    });
  });

  group('a time without a day', () {
    test('asks against an own date', () {
      final result = run([record, quiz, time], [setDate('quiz#0', 9, before)]);
      expect(listed(result), ['DBMS quiz: 9', 'OS record: 11']);
      expect(asked(result), ['ownDateChanged: quiz#0, 9']);
      final later = run([record, quiz, time], [setDate('quiz#0', 9, after)]);
      expect(listed(later), ['DBMS quiz: 9', 'OS record: 11']);
      expect(later.questions, isEmpty);
    });

    test('asks one question when it may mean today', () {
      final due = say('DBMS record due 8 Jan', at(4, 9), id: 'rec');
      final result = run([due, submit], [setDate('rec#0', 9, before)]);
      expect(listed(result), ['DBMS record: 9']);
      expect(asked(result), ['ownDateChanged: rec#0, 4, 9']);
      expect(asked(run([due, submit])), ['whichDate: rec#0, 4, 8']);
    });

    test('does not bring a dismissed deadline back', () {
      for (final when in [before, after]) {
        final result = run([record, quiz, time], [dismiss('quiz#0', when)]);
        expect(listed(result), ['OS record: 11']);
        expect(result.questions, isEmpty);
      }
      final revived = run(
        [record, quiz, time],
        [dismiss('quiz#0', before), tick('quiz#0', after, ticked: false)],
      );
      expect(listed(revived), ['OS record: 11', 'DBMS quiz: 14 at 15']);
    });

    test('keeps a tick and can be undone', () {
      for (final when in [before, after]) {
        final result = run([record, quiz, time], [tick('quiz#0', when)]);
        expect(titled(result, 'DBMS quiz').ticked, isTrue);
        expect(titled(result, 'DBMS quiz').due, jan(14, 15));
      }
      final undone = run([record, quiz, time], [undo('quiz#0')]);
      expect(listed(undone), ['OS record: 11', 'DBMS quiz: 14']);
      expect(undone.questions, isEmpty);
    });

    test('goes where the student said', () {
      final chat = [record, quiz, time];
      ReplayResult chosen(AnswerDeadline choice) {
        final result = run(chat, [choice]);
        expect(result.questions, isEmpty);
        return result;
      }

      expect(listed(chosen(choose('quiz#0'))), [
        'OS record: 11',
        'DBMS quiz: 14 at 15',
      ]);
      expect(listed(chosen(choose(null))), ['OS record: 11', 'DBMS quiz: 14']);
      expect(listed(chosen(choose(null, isNew: true))), [
        'DBMS quiz: 4 at 15',
        'OS record: 11',
        'DBMS quiz: 14',
      ]);
    });

    test('keeps the day of the one of two that the student chose', () {
      final one = say('DBMS quiz 1 due 14 Jan', at(4, 9), id: 'q1');
      final two = say('DBMS quiz 2 due 18 Jan', at(4, 9, 5), id: 'q2');
      List<String> chosen(AnswerDeadline choice) {
        final result = run([one, two, time], [choice]);
        expect(result.questions, isEmpty);
        return listed(result);
      }

      expect(chosen(choose('q1#0')), [
        'DBMS quiz 1: 14 at 15',
        'DBMS quiz 2: 18',
      ]);
      expect(chosen(choose('q2#0')), [
        'DBMS quiz 1: 14',
        'DBMS quiz 2: 18 at 15',
      ]);
      expect(chosen(choose(null, isNew: true)), [
        'DBMS quiz: 4 at 15',
        'DBMS quiz 1: 14',
        'DBMS quiz 2: 18',
      ]);
    });

    test('stays the deadline that the student saw in it', () {
      // The older half with the quiz on 14 Jan was not imported yet.
      final seen = at(4, 13);
      for (final edit in [tick('x#0', seen), dismiss('x#0', seen)]) {
        final result = run([record, quiz, time], [edit]);
        final other = result.deadlines.singleWhere((d) => d.id == 'quiz#0');
        expect(other.due.day, DateTime(2027, 1, 14));
        expect(other.ticked, isFalse);
      }
      final own = run([record, quiz, time], [setDate('x#0', 6, seen)]);
      expect(own.deadlines.map((d) => d.due), contains(jan(6)));
    });

    test('comes after the announcement of its minute', () {
      for (final (first, second) in [('1', '2'), ('2', '1')]) {
        final result = run([
          say('DBMS quiz due 14 Jan', at(4, 9), id: first),
          say('DBMS quiz is at 3 pm', at(4, 9), id: second),
        ]);
        expect(listed(result), ['DBMS quiz: 14 at 15']);
        expect(result.questions, isEmpty);
      }
    });
  });

  group('days counted back', () {
    test('ask against an own date', () {
      final result = run([record, quiz, back], [setDate('quiz#0', 9, before)]);
      expect(listed(result), ['DBMS quiz: 9', 'OS record: 11']);
      expect(asked(result), ['ownDateChanged: quiz#0, 7']);
      final later = run([record, quiz, back], [setDate('quiz#0', 9, after)]);
      expect(listed(later), ['DBMS quiz: 9', 'OS record: 11']);
      expect(later.questions, isEmpty);
    });

    test('never lead to a day that is over', () {
      final result = run([quiz, back], [setDate('quiz#0', 5, before)]);
      expect(listed(result), ['DBMS quiz: 5']);
      expect(asked(result), ['whichDate: quiz#0, 5']);
    });

    test('do not bring a dismissed deadline back', () {
      for (final when in [before, after]) {
        final result = run([record, quiz, back], [dismiss('quiz#0', when)]);
        expect(listed(result), ['OS record: 11']);
        expect(result.questions, isEmpty);
      }
    });

    test('keep a tick, and can be undone and answered', () {
      final chat = [record, quiz, back];
      expect(
        titled(run(chat, [tick('quiz#0', before)]), 'DBMS quiz').ticked,
        isTrue,
      );
      expect(listed(run(chat)), ['OS record: 11', 'DBMS quiz: 12']);
      expect(listed(run(chat, [undo('quiz#0')])), [
        'OS record: 11',
        'DBMS quiz: 14',
      ]);
      expect(listed(run(chat, [choose('os#0')])), [
        'OS record: 9',
        'DBMS quiz: 14',
      ]);
      expect(listed(run(chat, [choose(null)])), [
        'OS record: 11',
        'DBMS quiz: 14',
      ]);
    });

    test('wait for the older half', () {
      expect(listed(run([record, back])), ['OS record: 11']);
      expect(listed(run([record, quiz, back])), [
        'OS record: 11',
        'DBMS quiz: 12',
      ]);
    });
  });
}
