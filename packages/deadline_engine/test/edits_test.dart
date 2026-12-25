import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// The student's own changes to the list, made on what an earlier import
/// showed and kept through later ones.
void main() {
  final a2 = say('DBMS assignment 2 due 6 Jan', at(4), id: 'a2');
  final moved = say(
    'DBMS assignment 2 moved to 8 Jan',
    at(5),
    by: 'Priya',
    id: 'moved',
  );
  final quiz = say('DBMS quiz on 14 Jan', at(4), id: 'quiz');
  final cancelled = say(
    'DBMS quiz cancelled',
    at(5),
    by: 'Priya',
    id: 'cancelled',
  );

  Tick tick(String id, {DateTime? when, bool ticked = true}) =>
      Tick(madeAt: when ?? at(5, 20), deadlineId: id, ticked: ticked);
  SetDate setDate(String id, DueDate due, {DateTime? when}) =>
      SetDate(madeAt: when ?? at(5, 20), deadlineId: id, due: due);
  Dismiss dismiss(String id, {DateTime? when}) =>
      Dismiss(madeAt: when ?? at(5, 20), deadlineId: id);
  UndoChange undo(String id, String message, {DateTime? when}) =>
      UndoChange(madeAt: when ?? at(5, 20), deadlineId: id, messageId: message);
  AnswerDeadline choose(
    String question, {
    String? deadline,
    bool isNew = false,
    DateTime? when,
  }) => AnswerDeadline(
    madeAt: when ?? at(5, 20),
    questionId: question,
    deadlineId: deadline,
    isNew: isNew,
  );
  AnswerDate answer(String question, DueDate due, {DateTime? when}) =>
      AnswerDate(madeAt: when ?? at(5, 20), questionId: question, due: due);

  group('undo', () {
    test('undo restores the old date and survives re-import', () {
      final before = run([a2, moved]);
      expect(listed(before), ['DBMS assignment 2: 8']);
      final edits = [undo(before.deadlines.single.id, 'moved')];
      final after = run([a2, moved], edits);
      expect(listed(after), ['DBMS assignment 2: 6']);
      expect(after.deadlines.single.reminderDates, [jan(6)]);
      expect(after.questions, isEmpty);

      final whole = [
        say('Good morning all', at(3), by: 'Bala'),
        a2,
        say('OS record due 7 Jan', at(4, 20)),
        moved,
        moved,
      ];
      expect(titled(run(whole, edits), 'DBMS assignment 2').due, jan(6));
    });

    test('newer message can change the date after undo', () {
      final edits = [undo('a2#0', 'moved')];
      final newer = say('DBMS assignment 2 moved to 9 Jan', at(6, 9));
      final result = run([a2, moved, newer], edits);
      expect(listed(result), ['DBMS assignment 2: 9']);
      expect(result.questions, isEmpty);

      final same = say('DBMS assignment 2 moved to 8 Jan', at(6, 9));
      expect(listed(run([a2, moved, same], edits)), ['DBMS assignment 2: 8']);
    });

    test('revision is higher after undo than before it', () {
      final chats = [
        [a2, moved],
        [a2, moved, say('DBMS assignment 2 due 6 Jan', at(5, 19), by: 'Bala')],
        [
          a2,
          moved,
          say('DBMS assignment 2 moved to 6 Jan', at(5, 19), by: 'Priya'),
        ],
      ];
      for (final chat in chats) {
        final before = run(chat).deadlines.single;
        final after = run(chat, [undo('a2#0', 'moved')]).deadlines.single;
        expect(after.revision, greaterThan(before.revision));
      }
    });

    test('of a cancellation also undoes those who repeat it', () {
      final repeat = say(
        'DBMS quiz cancelled',
        at(5, 19),
        by: 'Bala',
        id: 'repeat',
      );
      final chat = [quiz, cancelled, repeat];
      expect(listed(run(chat)), ['DBMS quiz: 14 cancelled']);
      for (final message in ['cancelled', 'repeat']) {
        final result = run(chat, [undo('quiz#0', message)]);
        expect(listed(result), ['DBMS quiz: 14'], reason: message);
        expect(result.questions, isEmpty);
      }
      final newer = say('DBMS quiz cancelled', at(6), by: 'Chitra');
      expect(listed(run([...chat, newer], [undo('quiz#0', 'cancelled')])), [
        'DBMS quiz: 14 cancelled',
      ]);
    });

    test('of a move also undoes those who pass it on', () {
      for (final text in [
        'DBMS assignment 2 moved to 8 Jan',
        'DBMS assignment 2 due 8 Jan, dont forget',
      ]) {
        final chat = [
          a2,
          moved,
          say(text, at(5, 19), by: 'Bala', id: 'repeat'),
        ];
        for (final message in ['moved', 'repeat']) {
          final result = run(chat, [undo('a2#0', message)]);
          expect(listed(result), ['DBMS assignment 2: 6'], reason: message);
          expect(result.questions, isEmpty);
        }
      }
    });

    test('of an extension also undoes those who pass it on', () {
      final chat = [
        a2,
        say('DBMS assignment 2 extended by 2 days', at(5), id: 'ext'),
        say('DBMS assignment 2 extended by 2 days', at(5, 19), by: 'Priya'),
      ];
      expect(kinds(run(chat)), [QuestionKind.whichDate]);
      final result = run(chat, [undo('a2#0', 'ext')]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.questions, isEmpty);
    });

    test('holds when an older copy of the change is imported later', () {
      final older = say('DBMS quiz cancelled', at(4, 20), by: 'Bala');
      expect(
        listed(run([quiz, older, cancelled], [undo('quiz#0', 'cancelled')])),
        ['DBMS quiz: 14'],
      );
      final olderMove = say('DBMS assignment 2 moved to 8 Jan', at(4, 20));
      expect(listed(run([a2, olderMove, moved], [undo('a2#0', 'moved')])), [
        'DBMS assignment 2: 6',
      ]);
    });

    test('of one side of a conflict does not apply the other later date', () {
      final other = say(
        'DBMS assignment 2 moved to 9 Jan',
        at(5, 19),
        by: 'Bala',
        id: 'other',
      );
      final result = run([a2, moved, other], [undo('a2#0', 'moved')]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(9)]);
      expect(kinds(result), [QuestionKind.conflict]);
    });

    test('of an earlier date does not carry an extension further', () {
      final chat = [
        a2,
        say('DBMS assignment 2 moved to 5 Jan', at(4, 20), id: 'earlier'),
        say('DBMS assignment 2 extended by 2 days', at(5), by: 'Priya'),
      ];
      expect(listed(run(chat)), ['DBMS assignment 2: 7']);
      final result = run(chat, [undo('a2#0', 'earlier')]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
    });

    test('of a repeat does not let the next line move the date', () {
      const lines = 'OS assignment 2 due 12 Jan\nOS assignment 2 due 13 Jan';
      final chat = [
        say(lines, at(4), id: 'one'),
        say(lines, at(5), by: 'Bala', id: 'two'),
        say(lines, at(5, 19), by: 'Priya', id: 'three'),
      ];
      final result = run(chat, [undo('one#0', 'two')]);
      expect(listed(result), ['OS assignment 2: 12']);
      expect(result.deadlines.single.reminderDates, [jan(12), jan(13)]);
    });

    test('is followed by an edit of the one entry that is left', () {
      final chat = [
        quiz,
        cancelled,
        say('DBMS quiz on 14 Jan', at(5, 19), by: 'Bala', id: 'again'),
      ];
      final undone = undo('quiz#0', 'cancelled');
      expect(run(chat, [undone]).deadlines, hasLength(1));
      List<Deadline> after(StudentEdit edit) =>
          run(chat, [undone, edit]).deadlines;
      final when = at(5, 21);
      expect(after(tick('quiz#0', when: when)).single.ticked, isTrue);
      expect(after(setDate('quiz#0', jan(16), when: when)), hasLength(1));
      expect(after(dismiss('quiz#0', when: when)), isEmpty);
    });

    test('of a cancellation also undoes a repeat that names less', () {
      final off = say('assignment 2 cancelled', at(4, 19), id: 'off');
      final again = say('assignment 2 cancelled', at(5), by: 'Bala', id: 're');
      final chat = [a2, off, again];
      expect(run(chat).deadlines.single.status, DeadlineStatus.cancelled);
      final last = undo('a2#0', 'off');
      expect(listed(run(chat, [last])), ['DBMS assignment 2: 6']);
      // News after the undo still counts.
      final later = say('DBMS assignment 2 cancelled', at(5, 22), by: 'Priya');
      expect(listed(run([...chat, later], [last])), [
        'DBMS assignment 2: 6 cancelled',
      ]);
    });

    test('does not carry an edit to work announced meanwhile', () {
      final chat = [
        quiz,
        cancelled,
        say('DBMS quiz on 14 Jan', at(5, 19), by: 'Bala', id: 'again'),
      ];
      expect(run(chat).deadlines, hasLength(2));
      final last = undo('quiz#0', 'cancelled', when: at(5, 21));
      expect(run(chat, [last]).deadlines, hasLength(1));

      final ticked = run(chat, [tick('quiz#0', when: at(4, 20)), last]);
      expect(
        {for (final d in ticked.deadlines) d.id: d.ticked},
        {'quiz#0': true, 'again#0': false},
      );
      final dated = run(chat, [setDate('quiz#0', jan(16)), last]);
      expect(
        {for (final d in dated.deadlines) d.id: d.due},
        {'quiz#0': jan(16), 'again#0': jan(14)},
      );
    });

    test('asks about work announced while it was cancelled', () {
      final numbered = [
        a2,
        say('DBMS assignment 2 cancelled', at(4, 20), id: 'off'),
        say('DBMS assignment 2 due 12 Jan', at(5), id: 'again'),
      ];
      expect(listed(run(numbered)), [
        'DBMS assignment 2: 6 cancelled',
        'DBMS assignment 2: 12',
      ]);
      final result = run(numbered, [undo('a2#0', 'off')]);
      expect(listed(result), ['DBMS assignment 2: 6']);
      expect(result.deadlines.single.reminderDates, [jan(6), jan(12)]);
    });

    test('of a postponement does not undo the move before it', () {
      final result = run(
        [
          a2,
          moved,
          say('DBMS assignment 2 postponed, date later', at(5, 19), id: 'post'),
        ],
        [undo('a2#0', 'post')],
      );
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(result.deadlines.single.flags, isEmpty);
    });

    test('leaves the other work in the same message changed', () {
      final result = run(
        [
          a2,
          say('OS record due 7 Jan', at(4)),
          say(
            'DBMS assignment 2 moved to 8 Jan\nOS record moved to 9 Jan',
            at(5),
            id: 'both',
          ),
        ],
        [undo('a2#0', 'both')],
      );
      expect(listed(result), ['DBMS assignment 2: 6', 'OS record: 9']);
    });

    test('of the first announcement keeps the deadline', () {
      expect(listed(run([a2], [undo('a2#0', 'a2')])), ['DBMS assignment 2: 6']);
    });
  });

  group('a tick', () {
    test('tick survives re-import and a date change', () {
      final edits = [
        tick(run([a2]).deadlines.single.id, when: at(4, 20)),
      ];
      expect(run([a2], edits).deadlines.single.ticked, isTrue);
      final result = run([say('hi', at(3)), a2, a2, moved], edits);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(result.deadlines.single.ticked, isTrue);
    });

    test('can be taken back, and the last one counts in any order', () {
      final edits = [
        tick('a2#0'),
        tick('a2#0', when: at(5, 21), ticked: false),
      ];
      for (final order in [edits, edits.reversed.toList()]) {
        expect(run([a2], order).deadlines.single.ticked, isFalse);
      }
    });

    test('raises the revision once, also when stored twice', () {
      expect(run([a2], [tick('a2#0')]).deadlines.single.revision, 1);
      expect(
        run([a2], [tick('a2#0'), tick('a2#0')]).deadlines.single.revision,
        1,
      );
    });

    test('made in the minute of the announcement counts', () {
      final edits = [tick('a2#0', when: at(4).add(const Duration(seconds: 9)))];
      expect(run([a2], edits).deadlines.single.ticked, isTrue);
    });

    test('does not swallow other work that names nothing', () {
      final chat = [
        say('Submit the thing by Friday', at(4), id: 'one'),
        say('Submit it at the office by Friday', at(6), by: 'Priya'),
      ];
      expect(run(chat, [tick('one#0')]).deadlines, hasLength(2));
    });
  });

  group('a date of the student', () {
    test('own date stays when a newer message differs, and asks', () {
      final edits = [setDate('a2#0', jan(5), when: at(4, 20))];
      expect(listed(run([a2], edits)), ['DBMS assignment 2: 5']);
      final result = run([a2, moved], edits);
      expect(listed(result), ['DBMS assignment 2: 5']);
      expect(kinds(result), [QuestionKind.ownDateChanged]);
      expect(result.questions.single.proposed, jan(8));
      expect(result.deadlines.single.reminderDates, [jan(5), jan(8)]);
    });

    test('is not in conflict with older statements', () {
      final result = run([a2, moved], [setDate('a2#0', jan(7))]);
      expect(listed(result), ['DBMS assignment 2: 7']);
      expect(result.questions, isEmpty);
    });

    test('stays when the work is cancelled later, and asks', () {
      final edits = [setDate('quiz#0', jan(13), when: at(4, 20))];
      final result = run([quiz, cancelled], edits);
      expect(listed(result), ['DBMS quiz: 13']);
      expect(kinds(result), [QuestionKind.ownDateChanged]);
      expect(result.questions.single.proposed, isNull);

      final id = result.questions.single.id;
      final agreed = run(
        [quiz, cancelled],
        [...edits, choose(id, deadline: 'quiz#0')],
      );
      expect(listed(agreed), ['DBMS quiz: 13 cancelled']);
      expect(agreed.questions, isEmpty);
      final kept = run([quiz, cancelled], [...edits, choose(id)]);
      expect(listed(kept), ['DBMS quiz: 13']);
      expect(kept.questions, isEmpty);
    });

    test('brings a cancelled deadline back', () {
      final result = run([quiz, cancelled], [setDate('quiz#0', jan(13))]);
      expect(listed(result), ['DBMS quiz: 13']);
    });

    test('answers which date was meant', () {
      final chat = [say('OS record due next Friday', at(4), id: 'r')];
      expect(kinds(run(chat)), [QuestionKind.whichDate]);
      final result = run(chat, [setDate('r#0', jan(14))]);
      expect(listed(result), ['OS record: 14']);
      expect(result.deadlines.single.flags, isEmpty);
      expect(result.questions, isEmpty);
    });

    test('knows which message came first when it has seconds', () {
      final seen = say(
        moved.text,
        at(5).add(const Duration(seconds: 10)),
        by: 'Priya',
      );
      final edit = setDate(
        'a2#0',
        jan(7),
        when: at(5).add(const Duration(seconds: 30)),
      );
      expect(run([a2, seen], [edit]).questions, isEmpty);
      // An export gives only the minute, so this one can be newer.
      expect(kinds(run([a2, moved], [edit])), [QuestionKind.ownDateChanged]);
    });

    test('counts a repeated extension once when it is accepted', () {
      final extended = [
        a2,
        say('DBMS assignment 2 extended by 2 days', at(5), id: 'ext'),
        say('DBMS assignment 2 extended by 2 days', at(5, 19), by: 'Bala'),
      ];
      final edits = [setDate('a2#0', jan(5), when: at(4, 20))];
      final asked = run(extended, edits).questions.single;
      expect(asked.proposed, jan(7));
      final result = run(extended, [...edits, answer(asked.id, jan(7))]);
      expect(listed(result), ['DBMS assignment 2: 7']);
      expect(result.questions, isEmpty);
    });

    test('is asked about again until answered, with every new date', () {
      final edits = [setDate('a2#0', jan(5), when: at(4, 20))];
      final chat = [
        a2,
        moved,
        say('DBMS assignment 2 moved to 9 Jan', at(5, 19), by: 'Bala'),
      ];
      final result = run(chat, edits);
      expect(result.deadlines.single.reminderDates, [jan(5), jan(8), jan(9)]);
      final id = result.questions.single.id;

      final accepted = run(chat, [...edits, answer(id, jan(8))]);
      expect(listed(accepted), ['DBMS assignment 2: 8']);
      expect(accepted.questions, isEmpty);
      final kept = run(chat, [...edits, answer(id, jan(5))]);
      expect(listed(kept), ['DBMS assignment 2: 5']);
      expect(kept.questions, isEmpty);
    });
  });

  group('not a deadline', () {
    final edits = [dismiss('a2#0', when: at(4, 20))];

    test('dismissed deadline does not return on re-import', () {
      expect(run([a2], edits).deadlines, isEmpty);
      for (final text in [
        'DBMS assignment 2 due 6 Jan',
        'DBMS assignment due 6 Jan',
        'DBMS assignment 2 due 7 Jan',
        'DBMS assignment 2 moved to 8 Jan',
        'DBMS assignment 2 cancelled',
        'DBMS assignment 2 extended by 2 days',
      ]) {
        final result = run([
          say('hello', at(3)),
          a2,
          a2,
          say(text, at(5), by: 'Priya'),
        ], edits);
        expect(result.deadlines, isEmpty, reason: text);
        expect(result.questions, isEmpty, reason: text);
      }
    });

    test('hides nothing else', () {
      for (final (text, day) in [
        ('DBMS assignment 3 due 6 Jan', at(5)),
        ('DBMS assignment due 14 Jan', at(5)),
        ('DBMS assignment 2 due 14 Jan', at(8)),
        ('OS assignment 2 due 6 Jan', at(5)),
      ]) {
        final result = run([a2, say(text, day)], edits);
        expect(result.deadlines, hasLength(1), reason: text);
      }
    });

    test('does not hide other work that names nothing', () {
      final chat = [
        say('Submit the thing by Friday', at(4), id: 'one'),
        say('Submit it at the office by Friday', at(6), by: 'Priya'),
      ];
      expect(
        run(chat, [dismiss('one#0')]).deadlines.single.title,
        'Submit it at the office by Friday',
      );
    });

    test('never hides work that the student said is new', () {
      final change = say('OS quiz moved to 12 Jan', at(5), id: 'change');
      expect(kinds(run([change])), [QuestionKind.newOrChange]);
      final edits = [
        dismiss('quiz#0', when: at(4, 20)),
        choose('change#0?', isNew: true),
        setDate('change#0', jan(11), when: at(5, 21)),
      ];
      final older = say('OS quiz due 14 Jan', at(4), id: 'quiz');
      expect(listed(run([older, change], edits)), ['OS quiz: 11']);
    });

    test('never hides a deadline that the student edited', () {
      final own = say('OS quiz due 14 Jan', at(5), id: 'own');
      final older = say('OS quiz due 14 Jan', at(4), id: 'older');
      final edits = [
        dismiss('older#0', when: at(4, 20)),
        setDate('own#0', jan(12)),
      ];
      expect(listed(run([older, own], edits)), ['OS quiz: 12']);
    });

    test('never hides what was still edited afterwards', () {
      // Two deadlines until an older message shows them to be the same work.
      final first = say('DBMS assignment due 14 Jan', at(4), id: 'first');
      final second = say('DBMS assignment 1 due 13 Jan', at(5), id: 'second');
      expect(run([first, second]).deadlines, hasLength(2));
      final older = say('DBMS assignment 1 due 14 Jan', at(3), id: 'older');
      final edits = [dismiss('second#0'), tick('first#0', when: at(5, 21))];
      final result = run([older, first, second], edits);
      expect(titled(result, 'DBMS assignment').ticked, isTrue);
      // Never edited, so it stays, now under the name of the older one.
      expect(listed(run([older, first, second], [edits.first])), [
        'DBMS assignment 1: 14',
      ]);
    });

    test('takes the questions about it away', () {
      final chat = [say('OS record due next Friday', at(4), id: 'r')];
      final result = run(chat, [dismiss('r#0')]);
      expect(result.deadlines, isEmpty);
      expect(result.questions, isEmpty);
    });

    test('is no reason to move other work', () {
      final open = say('DBMS assignment due 7 Jan', at(4, 21), id: 'open');
      final result = run([
        a2,
        open,
        say('DBMS assignment 2 moved to 12 Jan', at(5)),
      ], edits);
      expect(listed(result), ['DBMS assignment: 7']);
    });
  });

  group('an answer', () {
    final a1 = say('DBMS assignment 1 due 7 Jan', at(4), id: 'a1');
    final vague = say(
      'DBMS assignment moved to 8 Jan',
      at(5),
      by: 'Priya',
      id: 'vague',
    );
    final chat = [a1, a2, vague];
    final question = run(chat).questions.single.id;

    test('answer picks the deadline and removes the question', () {
      expect(kinds(run(chat)), [QuestionKind.whichDeadline]);
      final result = run(chat, [choose(question, deadline: 'a2#0')]);
      expect(listed(result), ['DBMS assignment 1: 7', 'DBMS assignment 2: 8']);
      expect(result.questions, isEmpty);
      expect(titled(result, 'DBMS assignment 1').reminderDates, [jan(7)]);
    });

    test('answer as new creates one', () {
      final result = run(chat, [choose(question, isNew: true)]);
      expect(listed(result), [
        'DBMS assignment 2: 6',
        'DBMS assignment 1: 7',
        'DBMS assignment: 8',
      ]);
      expect(result.questions, isEmpty);
    });

    test('answer ignore changes nothing', () {
      final result = run(chat, [choose(question)]);
      expect(result, run([a1, a2]));
    });

    test('stays when the question is repeated or was asked before', () {
      final copy = say(vague.text, at(5, 19), by: 'Bala', id: 'copy');
      final older = say(vague.text, at(4, 20), by: 'Bala', id: 'older');
      for (final more in [copy, older]) {
        for (final edit in [
          choose(question, deadline: 'a2#0'),
          choose(question, isNew: true),
          choose(question),
        ]) {
          final result = run([...chat, more], [edit]);
          expect(result.questions, isEmpty, reason: '${more.id} $edit');
          expect(
            listed(result),
            listed(run(chat, [edit])),
            reason: '${more.id} $edit',
          );
        }
      }
    });

    test('does not count a repeated extension twice', () {
      final extended = [
        a1,
        a2,
        say('DBMS assignment extended by 2 days', at(5), id: 'ext'),
        say('DBMS assignment extended by 2 days', at(5, 19), by: 'Priya'),
      ];
      final id = run(extended).questions.single.id;
      final result = run(extended, [choose(id, deadline: 'a2#0')]);
      expect(titled(result, 'DBMS assignment 2').due, jan(8));
      expect(result.questions, isEmpty);
    });

    test('covers another question that was merged with it', () {
      final merged = [
        a1,
        a2,
        say('DBMS assignment postponed', at(5), id: 'one'),
        say('DBMS assignment extended by 3 days', at(5, 19), id: 'two'),
      ];
      final before = run(merged);
      expect(before.questions, hasLength(1));
      final result = run(merged, [choose(before.questions.single.id)]);
      expect(result.questions, isEmpty);
      expect(result.deadlines.map((d) => d.reminderDates), [
        [jan(6)],
        [jan(7)],
      ]);
    });

    test('as new needs a date in the message itself', () {
      // The two days are counted from the only other work.
      final extended = [
        a2,
        say('DBMS quiz extended by 2 days', at(5), id: 'ext'),
      ];
      final id = run(extended).questions.single.id;
      expect(run(extended, [choose(id, isNew: true)]), run(extended));
    });

    test('as new brings back what was dismissed before', () {
      final asked = say('DBMS quiz moved to 10 Jan', at(4), id: 'asked');
      final chat = [asked, say('DBMS quiz due 12 Jan', at(5), id: 'later')];
      final edits = [
        dismiss('later#0'),
        choose('asked#0?', isNew: true, when: at(5, 21)),
      ];
      expect(run(chat, edits).deadlines, hasLength(1));
    });

    test('raises the revision of what it changes', () {
      final before = run(chat).deadlines.firstWhere((d) => d.id == 'a2#0');
      final after = run(chat, [choose(question, deadline: 'a2#0')]);
      expect(
        titled(after, 'DBMS assignment 2').revision,
        greaterThan(before.revision),
      );
    });

    test('keeps the question when nothing fits it', () {
      final result = run(chat, [choose(question, deadline: 'gone#0')]);
      expect(result, run(chat));
    });

    test('wins over a match that a later import makes clear', () {
      // The older cancellation leaves only assignment 2 to match.
      final result = run(
        [a1, a2, say('DBMS assignment 1 cancelled', at(4, 20)), vague],
        [choose(question, deadline: 'a1#0')],
      );
      expect(titled(result, 'DBMS assignment 2').due, jan(6));
      expect(listed(result), contains('DBMS assignment 1: 8'));
    });

    group('given after the student set a date', () {
      final due10 = say('DBMS assignment 2 due 10 Jan', at(4), id: 'a2');

      test('wins when it is earlier', () {
        final result = run(
          [a1, due10, vague],
          [
            setDate('a2#0', jan(9), when: at(5, 19)),
            choose(question, deadline: 'a2#0', when: at(5, 21)),
          ],
        );
        expect(titled(result, 'DBMS assignment 2').due, jan(8));
        expect(result.questions, isEmpty);
      });

      test('wins over dates set before and after its message', () {
        final result = run(
          [a1, due10, vague],
          [
            setDate('a2#0', jan(9), when: at(4, 20)),
            setDate('a2#0', jan(12), when: at(5, 19)),
            choose(question, deadline: 'a2#0', when: at(5, 21)),
          ],
        );
        expect(titled(result, 'DBMS assignment 2').due, jan(8));
        expect(result.questions, isEmpty);
      });

      test('cancels', () {
        final off = say('DBMS assignment cancelled', at(5), id: 'off');
        for (final setAt in [at(4, 20), at(5, 19)]) {
          final edits = [setDate('a2#0', jan(9), when: setAt)];
          final asked = run([a1, due10, off], edits);
          expect(kinds(asked), [QuestionKind.whichDeadline]);
          final result = run(
            [a1, due10, off],
            [...edits, choose('off#0?', deadline: 'a2#0', when: at(5, 21))],
          );
          expect(
            titled(result, 'DBMS assignment 2').status,
            DeadlineStatus.cancelled,
            reason: '$setAt',
          );
          expect(result.questions, isEmpty, reason: '$setAt');
        }
      });

      test('asks which date is right, once', () {
        final edits = [
          setDate('a2#0', jan(5), when: at(4, 20)),
          choose(question, deadline: 'a2#0'),
        ];
        final asked = run(chat, edits);
        expect(kinds(asked), [QuestionKind.ownDateChanged]);
        final result = run(chat, [
          ...edits,
          answer(asked.questions.single.id, jan(8), when: at(5, 21)),
        ]);
        expect(titled(result, 'DBMS assignment 2').due, jan(8));
        expect(result.questions, isEmpty);
      });
    });

    test('as new holds when an older message changes the question', () {
      final first = say('DBMS quiz due 8 Jan', at(4), id: 'first');
      final edits = [
        choose('second#0?', isNew: true),
        dismiss('first#0', when: at(5, 21)),
      ];
      for (final (text, due) in [
        ('DBMS quiz due next Friday', jan(15)),
        ('DBMS quiz due 15 Jan', jan(15)),
      ]) {
        final second = say(text, at(5), by: 'Bala', id: 'second');
        final part = [first, second];
        expect(kinds(run(part)), [QuestionKind.newOrChange], reason: text);
        expect(run(part, edits).deadlines.single.due, due, reason: text);
        for (final moved in ['extended by 2 days', 'moved to 15 Jan']) {
          final late = say('DBMS quiz $moved', at(4, 20), by: 'Priya');
          final result = run([...part, late], edits);
          expect(
            result.deadlines.single.id,
            'second#0',
            reason: '$text $moved',
          );
          expect(
            result.deadlines.single.reminderDates,
            contains(due),
            reason: '$text $moved',
          );
          final both = run([...part, late], [edits.first]);
          expect(both.deadlines, hasLength(2), reason: '$text $moved');
          expect(
            both.questions.expand((q) => q.deadlineIds),
            isNot(contains('first#0')),
            reason: '$text $moved',
          );
        }
      }
    });

    test('as new keeps its date when it is dismissed later', () {
      // In the same minute the earlier date counts, and the later one is new.
      final chat = [
        say('OS record due next Friday', at(4), id: 'one'),
        say('OS record due 6 Jan', at(4), by: 'Bala', id: 'two'),
      ];
      final asNew = choose('two#0?', isNew: true);
      final before = run(chat, [asNew]);
      expect(
        {for (final d in before.deadlines) d.id: d.due},
        {'one#0': jan(6), 'two#0': jan(8)},
      );
      final result = run(chat, [asNew, dismiss('two#0', when: at(5, 21))]);
      expect(listed(result), ['OS record: 6']);
    });

    test('as new never silences what is no announcement', () {
      final chat = [
        say('DBMS quiz 1 on 14 Jan', at(3), id: 'one'),
        say('DBMS quiz 2 on 14 Jan', at(3, 20), id: 'two'),
        say('No extension for DBMS quiz, 9 Jan only', at(5), id: 'only'),
      ];
      final missed = say('DBMS quiz 2 cancelled', at(4), by: 'Bala');
      for (final messages in [
        chat,
        [...chat, missed],
      ]) {
        final result = run(messages, [choose('only#0?', isNew: true)]);
        expect(
          result.deadlines.expand((d) => d.reminderDates),
          contains(jan(9)),
        );
      }
    });

    test('as new leaves what else was listed', () {
      for (final other in ['OS assignment', 'OS assignment 2']) {
        final chat = [
          say('OS assignment 2 moved to 15 Jan', at(4), id: 'new'),
          say('$other due next Friday', at(4, 19), by: 'Bala', id: 'kept'),
          say('$other due next Friday', at(4, 20), by: 'Priya'),
        ];
        expect(run(chat).deadlines.single.reminderDates, [jan(8), jan(15)]);
        final result = run(chat, [choose('new#0?', isNew: true)]);
        expect(
          {for (final d in result.deadlines) d.id: d.due},
          {'new#0': jan(15), 'kept#0': jan(8)},
          reason: other,
        );
      }
    });

    test('settles whether an announcement is new', () {
      final asked = [
        a2,
        say('DBMS assignment due 14 Jan', at(5), by: 'Priya', id: 'b'),
      ];
      final id = run(asked).questions.single.id;
      expect(kinds(run(asked)), [QuestionKind.newOrChange]);
      expect(listed(run(asked, [choose(id, isNew: true)])), [
        'DBMS assignment 2: 6',
        'DBMS assignment: 14',
      ]);
      expect(listed(run(asked, [choose(id, deadline: 'a2#0')])), [
        'DBMS assignment 2: 14',
      ]);
      expect(listed(run(asked, [choose(id)])), ['DBMS assignment 2: 6']);
    });

    test('settles a late extension', () {
      final late = [a2, say('DBMS assignment 2 moved to 9 Jan', at(7))];
      final id = run(late).questions.single.id;
      expect(kinds(run(late)), [QuestionKind.lateExtension]);
      for (final edit in [
        choose(id, deadline: 'a2#0', when: at(7, 20)),
        answer(id, jan(9), when: at(7, 20)),
      ]) {
        final result = run(late, [edit]);
        expect(listed(result), ['DBMS assignment 2: 9']);
        expect(result.questions, isEmpty);
      }
    });
  });

  group('an answer with a date', () {
    final other = say(
      'DBMS assignment 2 moved to 9 Jan',
      at(5, 19),
      by: 'Bala',
      id: 'other',
    );
    final chat = [a2, moved, other];
    final question = run(chat).questions.single.id;

    test('ends a conflict', () {
      expect(kinds(run(chat)), [QuestionKind.conflict]);
      final result = run(chat, [answer(question, jan(8))]);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(result.questions, isEmpty);
    });

    test('stays when more messages turn out to be in the conflict', () {
      for (final (text, time) in [
        ('DBMS assignment 2 moved to 9 Jan', at(5, 19, 30)),
        ('DBMS assignment 2 moved to 9 Jan', at(5, 18, 30)),
        ('DBMS assignment 2 moved to 8 Jan', at(5, 19, 30)),
        ('DBMS assignment 2 due 6 Jan', at(3)),
      ]) {
        final more = say(text, time, by: 'Chitra');
        final result = run([...chat, more], [answer(question, jan(8))]);
        expect(listed(result), ['DBMS assignment 2: 8'], reason: '$more');
        expect(result.questions, isEmpty, reason: '$more');
      }
    });

    test('still counts after a third date changed the question', () {
      final third = say(
        'DBMS assignment 2 moved to 10 Jan',
        at(5, 21),
        by: 'Chitra',
      );
      expect(run([...chat, third]).questions.single.id, isNot(question));
      final result = run([...chat, third], [answer(question, jan(8))]);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(result.questions.single.proposed, jan(10));
    });

    test('raises the revision above that of the messages it settles', () {
      final record = [
        say('OS record due next Friday', at(4), id: 'r'),
        say('OS record postponed, date later', at(4, 19)),
        say('OS record moved to next Friday', at(4, 20), by: 'Priya'),
      ];
      final before = run(record);
      final result = run(record, [answer('r#0?', jan(15))]);
      expect(listed(result), ['OS record: 15']);
      expect(
        result.deadlines.single.revision,
        greaterThan(before.deadlines.single.revision),
      );
    });

    test('keeps an earlier date when an older message ends the question', () {
      final record = say('OS record due next Friday', at(4), id: 'r');
      final older = say('OS record due 15 Jan', at(3), by: 'Bala');
      expect(run([older, record]).questions, isEmpty);
      final result = run([older, record], [answer('r#0?', jan(8))]);
      expect(listed(result), ['OS record: 8']);
    });

    test('lets a later change through', () {
      final later = say('DBMS assignment 2 moved to 12 Jan', at(7, 9));
      final result = run([...chat, later], [answer(question, jan(8))]);
      expect(listed(result), ['DBMS assignment 2: 12']);
    });

    test('moves the deadline although the message named less', () {
      final chat = [
        say('DBMS assignment 2 due 9 Jan', at(4), id: 'two'),
        say('DBMS assignment due next Friday', at(5), by: 'Bala', id: 'next'),
      ];
      expect(run(chat).questions.single.deadlineIds, ['two#0']);
      final result = run(chat, [answer('next#0?', jan(15))]);
      expect(listed(result), ['DBMS assignment 2: 15']);
      expect(result.questions, isEmpty);
    });

    test('of one entry leaves another that an older message joins', () {
      final chat = [
        say('DBMS assignment due 9 Jan', at(4), id: 'kept'),
        say('DBMS assignment 2 due next Friday', at(5), by: 'Bala', id: 'two'),
      ];
      final older = say('DBMS assignment 2 due 9 Jan', at(3), id: 'older');
      expect(run(chat).deadlines, hasLength(2));
      final result = run([older, ...chat], [answer('two#0?', jan(15))]);
      expect(
        {for (final d in result.deadlines) d.id: d.due},
        {'older#0': jan(9), 'two#0': jan(15)},
      );
      expect(result.questions, isEmpty);
    });

    test('says which Friday was meant', () {
      final record = [say('OS record due next Friday', at(4), id: 'r')];
      final id = run(record).questions.single.id;
      final edits = [answer(id, jan(15), when: at(4, 20))];
      for (final messages in [
        record,
        [...record, say('OS record due next Friday', at(4, 19), by: 'Bala')],
        [...record, say('OS record due next Friday', at(4, 17), by: 'Bala')],
      ]) {
        final result = run(messages, edits);
        expect(listed(result), ['OS record: 15']);
        expect(result.deadlines.single.flags, isEmpty);
        expect(result.questions, isEmpty);
      }
      // Sent in the same minute, so it may be older or newer.
      final other = say('OS record due 7 Jan', at(4), by: 'Bala', id: 's');
      final kept = run([...record, other], edits);
      expect(listed(kept), ['OS record: 15']);
      expect(kept.deadlines.single.reminderDates, [jan(7), jan(15)]);

      final early = [answer(id, jan(8), when: at(4, 20))];
      final repeated = [
        ...record,
        say('OS record due next Friday', at(4, 19), by: 'Bala'),
      ];
      expect(listed(run(repeated, early)), ['OS record: 8']);
      expect(run(repeated, early).questions, isEmpty);
    });

    test('brings back what was called cancelled by mistake', () {
      final denied = [
        quiz,
        cancelled,
        say('DBMS quiz is not cancelled', at(5, 19), by: 'Bala'),
      ];
      final id = run(denied).questions.single.id;
      final result = run(denied, [answer(id, jan(14))]);
      expect(listed(result), ['DBMS quiz: 14']);
      expect(result.questions, isEmpty);

      final repeat = say(cancelled.text, at(5, 19, 30), by: 'Chitra');
      final again = run([...denied, repeat], [answer(id, jan(14))]);
      expect(listed(again), ['DBMS quiz: 14']);
      expect(again.questions, isEmpty);

      final still = run(denied, [choose(id)]);
      expect(listed(still), ['DBMS quiz: 14 cancelled']);
      expect(still.questions, isEmpty);
    });
  });

  group('re-import', () {
    test('edits stay attached when an older founding message is imported '
        'later', () {
      final part = [say(a2.text, at(4, 20), by: 'Bala', id: 'late'), moved];
      final id = run(part).deadlines.single.id;
      expect(id, 'late#0');
      for (final older in [
        a2,
        say('DBMS assignment 2 due 5 Jan', at(4), id: 'a2'),
      ]) {
        final whole = [older, ...part];
        expect(run(whole, [tick(id)]).deadlines.single.ticked, isTrue);
        expect(listed(run(whole, [setDate(id, jan(7))])), [
          'DBMS assignment 2: 7',
        ]);
        expect(run(whole, [dismiss(id)]).deadlines, isEmpty);
        expect(listed(run(whole, [undo(id, 'moved')])), [
          'DBMS assignment 2: 6',
        ]);
      }
    });

    test('an edit follows its own line of a message', () {
      final list = say(
        'DBMS assignment 2 due 6 Jan\nOS record due 7 Jan',
        at(4, 20),
        id: 'list',
      );
      expect(titled(run([list]), 'OS record').id, 'list#1');
      final older = say('OS record due 7 Jan', at(4), id: 'older');
      final result = run([older, list], [tick('list#1')]);
      expect(titled(result, 'OS record').ticked, isTrue);
      expect(titled(result, 'DBMS assignment 2').ticked, isFalse);
    });

    test('an edit of a line that is gone never hides another line', () {
      final left = [say('OS record due 7 Jan', at(4), id: 'list')];
      expect(run(left, [tick('list#1')]), run(left));
      expect(run(left, [dismiss('list#1')]), run(left));
      // Which line it was cannot be told, so only an earlier date counts.
      expect(run(left, [setDate('list#1', jan(9))]), run(left));
      expect(listed(run(left, [setDate('list#1', jan(5))])), ['OS record: 5']);
    });

    test('an edited deadline stays when an older one makes it doubtful', () {
      final later = say('DBMS assignment due 14 Jan', at(5), id: 'later');
      expect(kinds(run([a2, later])), [QuestionKind.newOrChange]);
      final result = run([a2, later], [setDate('later#0', jan(12))]);
      expect(listed(result), ['DBMS assignment 2: 6', 'DBMS assignment: 12']);

      final older = say(later.text, at(4, 20), by: 'Bala');
      final again = run([a2, older, later], [setDate('later#0', jan(12))]);
      expect(listed(again), listed(result));
    });
  });

  group('an older message that joins two entries', () {
    for (final (short, full) in [
      ('Quiz on 9 Jan', 'DBMS quiz on 9 Jan'),
      ('Assignment 2 due 9 Jan', 'DBMS assignment 2 due 9 Jan'),
    ]) {
      final chat = [
        say(short, at(4), id: 'n'),
        say(full, at(5), by: 'Priya', id: 'd'),
      ];
      final all = [say(full, at(3), by: 'Bala', id: 'o'), ...chat];
      final title = full.split(RegExp(' (on|due) ')).first;

      test('leaves the one that the student kept: $full', () {
        expect(run(chat).deadlines, hasLength(2));
        for (final id in ['n#0', 'd#0']) {
          final result = run(all, [dismiss(id)]);
          expect(listed(result), ['$title: 9'], reason: id);

          final moved = say('$title moved to 8 Jan', at(6), by: 'Chitra');
          // Taken over, or asked about.
          final later = run([...all, moved], [dismiss(id)]);
          expect(
            later.deadlines.single.reminderDates,
            contains(jan(8)),
            reason: id,
          );
        }
        expect(run(all, [dismiss('n#0'), dismiss('d#0')]).deadlines, isEmpty);
      });

      test('ticks and dates only the edited one: $full', () {
        for (final id in ['n#0', 'd#0']) {
          final ticked = run(all, [tick(id)]).deadlines;
          expect(ticked.where((d) => d.ticked), hasLength(1), reason: id);
          expect(ticked.where((d) => !d.ticked), hasLength(1), reason: id);

          final dated = run(all, [setDate(id, jan(12))]);
          expect(
            [for (final d in dated.deadlines) d.due],
            unorderedEquals([jan(9), jan(12)]),
            reason: id,
          );
        }
      });

      test('an edit after the import is about both: $full', () {
        expect(run(all).deadlines.single.id, 'o#0');
        expect(run(all, [dismiss('o#0')]).deadlines, isEmpty);
        expect(run(all, [tick('o#0')]).deadlines.single.ticked, isTrue);
        expect(listed(run(all, [setDate('o#0', jan(12))])), ['$title: 12']);
      });
    }

    test('does not take a kept one along that it makes a question', () {
      final chat = [
        say('OS assignment due 11 Jan', at(4), id: 'kept'),
        say('OS assignment 2 due 14 Jan', at(5), by: 'Bala', id: 'two'),
      ];
      expect(run(chat).deadlines, hasLength(2));
      final older = say('OS assignment 2 due 9 Jan', at(3), id: 'older');
      final result = run([older, ...chat], [dismiss('two#0')]);
      expect(listed(result), ['OS assignment 2: 9']);
      expect(result.deadlines.single.reminderDates, [jan(9), jan(11)]);
    });

    test('is itself not hidden with work that names nothing', () {
      final fee = say('Submit the form by 9 Jan', at(4), id: 'fee');
      final older = say('Submit the photo by 9 Jan', at(3), id: 'photo');
      expect(listed(run([older, fee], [dismiss('fee#0')])), [
        'Submit the photo by 9 Jan: 9',
      ]);
    });
  });

  group('a missed message that joins a kept entry to an edited one', () {
    /// The edited entry is `u`, the kept one `k` and the missed message `m`.
    void check(
      String name,
      List<(String, String, DateTime)> chat, {
      required int keptDay,
    }) {
      test(name, () {
        final all = [
          for (final (id, text, sentAt) in chat)
            say(
              text,
              sentAt,
              by: switch (id) {
                'k' => 'Priya',
                'm' => 'Bala',
                _ => 'Arun',
              },
              id: id,
            ),
        ];
        final part = [
          for (final m in all)
            if (m.id != 'm') m,
        ];
        final kept = run(part).deadlines.singleWhere((d) => d.id == 'k#0');
        expect(kept.due, jan(keptDay));
        final when = at(7, 20);
        for (final edit in [
          dismiss('u#0', when: when),
          tick('u#0', when: when),
          setDate('u#0', jan(20), when: when),
        ]) {
          for (final messages in [part, all]) {
            final result = run(messages, [edit]);
            final still = result.deadlines.where(
              (d) =>
                  d.status == DeadlineStatus.open &&
                  !d.ticked &&
                  d.reminderDates.contains(jan(keptDay)),
            );
            expect(still, isNotEmpty, reason: '$edit');
            if (edit is SetDate) {
              expect(
                result.deadlines.map((d) => d.due),
                contains(jan(20)),
                reason: '$edit',
              );
            }
          }
        }
      });
    }

    check('a move, before the number was named', [
      ('u', 'DBMS assignment due 12 Jan', at(4)),
      ('m', 'DBMS assignment moved to 14 Jan', at(5)),
      ('k', 'DBMS assignment 2 due 14 Jan', at(6)),
    ], keptDay: 14);

    check('a move, and the subject left out later', [
      ('u', 'DBMS assignment 2 due 12 Jan', at(4)),
      ('m', 'DBMS assignment 2 moved to 14 Jan', at(5)),
      ('k', 'Assignment 2 due 14 Jan', at(6)),
    ], keptDay: 14);

    check('an extension, before the subject was named', [
      ('u', 'Quiz on 12 Jan', at(4)),
      ('m', 'Quiz extended by 2 days', at(5)),
      ('k', 'DBMS quiz on 14 Jan', at(6)),
    ], keptDay: 14);

    check('a move of the one that has passed', [
      ('u', 'DBMS quiz on 5 Jan', at(3)),
      ('m', 'DBMS quiz moved to 12 Jan', at(4)),
      ('k', 'DBMS quiz on 12 Jan', at(7)),
    ], keptDay: 12);

    check('a move of the numbered one that has passed', [
      ('u', 'DBMS quiz 2 on 5 Jan', at(3)),
      ('m', 'DBMS quiz 2 moved to 12 Jan', at(4)),
      ('k', 'DBMS quiz 2 on 12 Jan', at(7)),
    ], keptDay: 12);

    check('a move away from a date that has passed', [
      ('u', 'DBMS assignment 2 due 12 Jan', at(4)),
      ('early', 'DBMS assignment 2 moved to 5 Jan', at(4, 19)),
      ('m', 'DBMS assignment 2 moved to 12 Jan', at(5)),
      ('k', 'DBMS assignment 2 due 12 Jan', at(6)),
    ], keptDay: 12);

    check('a change that can also be about the older one', [
      ('m', 'DBMS assignment due 12 Jan', at(3)),
      ('u', 'DBMS assignment due 15 Jan', at(4)),
      ('change', 'DBMS assignment 2 moved to 19 Jan', at(5)),
      ('k', 'DBMS assignment 2 due 15 Jan', at(6)),
    ], keptDay: 15);

    check('other work that the cancellation can be about', [
      ('m', 'OS quiz on 12 Jan', at(3)),
      ('u', 'DBMS quiz on 14 Jan', at(4)),
      ('c', 'Quiz cancelled', at(5)),
      ('k', 'DBMS quiz on 14 Jan', at(6)),
    ], keptDay: 14);

    check('numbered work that the cancellation was about', [
      ('m', 'DBMS assignment 2 due 10 Jan', at(3)),
      ('u', 'DBMS assignment due 14 Jan', at(4)),
      ('c', 'DBMS assignment 2 cancelled', at(5)),
      ('k', 'DBMS assignment due 11 Jan', at(6)),
    ], keptDay: 11);

    check('a cancellation that names more', [
      ('m', 'DBMS quiz on 9 Jan', at(3)),
      ('u', 'Quiz on 12 Jan', at(4)),
      ('c', 'DBMS quiz cancelled', at(5)),
      ('k', 'Quiz on 12 Jan', at(6)),
    ], keptDay: 12);

    check('a passed date that is now in doubt', [
      ('u', 'DBMS quiz on 12 Jan', at(4)),
      ('m', 'DBMS quiz moved to 14 Jan', at(4, 19)),
      ('early', 'DBMS quiz moved to 5 Jan', at(4, 20)),
      ('k', 'DBMS quiz on 12 Jan', at(6)),
    ], keptDay: 12);

    test('leaves the kept one also when the later one is edited', () {
      final chat = [
        say('DBMS assignment 2 due 12 Jan', at(3), id: 'k'),
        say('DBMS assignment 2 due 5 Jan', at(4)),
        say('DBMS assignment extended by 2 days', at(5), id: 'm'),
        say('DBMS assignment 2 due 5 Jan', at(6), by: 'Priya', id: 'u'),
      ];
      final when = at(6, 20);
      for (final edit in [
        dismiss('u#0', when: when),
        tick('u#0', when: when),
      ]) {
        final kept = run(chat, [edit]).deadlines.where((d) => !d.ticked);
        expect(kept.map((d) => d.id), contains('k#0'), reason: '$edit');
      }
    });

    test('leaves the kept one also when it has passed', () {
      final chat = [
        say('DBMS assignment 2 due 5 Jan', at(4), id: 'k'),
        say('DBMS assignment 2 due 12 Jan', at(5), id: 'm'),
        say('DBMS assignment 2 due 14 Jan', at(6), by: 'Priya', id: 'u'),
      ];
      final when = at(6, 20);
      for (final edit in [
        dismiss('u#0', when: when),
        tick('u#0', when: when),
      ]) {
        final kept = run(chat, [edit]).deadlines.where((d) => !d.ticked);
        expect(kept.map((d) => d.id), contains('k#0'), reason: '$edit');
      }
    });

    test('leaves the kept one also when another one settled its question', () {
      final chat = [
        say('DBMS assignment 1 due next Friday', at(3), by: 'Priya', id: 'm'),
        say('DBMS assignment due 9 Jan', at(4), by: 'Priya', id: 'k'),
        say('DBMS assignment 1 moved to 9 Jan', at(5), by: 'Bala'),
        say('DBMS assignment 1 due 12 Jan', at(6), by: 'Bala', id: 'u'),
      ];
      final when = at(6, 20);
      for (final edit in [
        dismiss('u#0', when: when),
        tick('u#0', when: when),
      ]) {
        final kept = run(chat, [edit]).deadlines.where((d) => !d.ticked);
        expect(kept, isNotEmpty, reason: '$edit');
      }
    });

    test('leaves the kept one also when its question was settled', () {
      final chat = [
        say('DBMS assignment 2 due 14 Jan', at(3), by: 'Bala', id: 'm'),
        say('DBMS assignment due next Friday', at(4), by: 'Priya', id: 'k'),
        say('DBMS assignment 2 moved to 12 Jan', at(5), by: 'Priya'),
        say('DBMS assignment 2 due 12 Jan', at(6), id: 'u'),
      ];
      final part = chat.sublist(1);
      expect(run(part).deadlines.map((d) => d.id), contains('k#0'));
      final when = at(6, 20);
      for (final edit in [
        dismiss('u#0', when: when),
        tick('u#0', when: when),
      ]) {
        final kept = run(chat, [edit]).deadlines.where((d) => !d.ticked);
        expect(kept, isNotEmpty, reason: '$edit');
      }
    });

    test('leaves the next one also when that was sent after the edit', () {
      final chat = [
        say('DBMS quiz on 5 Jan', at(3), id: 'u'),
        say('DBMS quiz moved to 12 Jan', at(4), by: 'Bala', id: 'm'),
        say('DBMS quiz on 12 Jan', at(7), by: 'Priya', id: 'k'),
      ];
      final when = at(6, 20);
      for (final edit in [
        dismiss('u#0', when: when),
        tick('u#0', when: when),
      ]) {
        for (final messages in [
          [chat.first, chat.last],
          chat,
        ]) {
          final kept = run(messages, [edit]).deadlines.where((d) => !d.ticked);
          expect(kept.map((d) => d.id), ['k#0'], reason: '$edit');
        }
      }
    });

    test('leaves the kept one open to later changes', () {
      final chat = [
        say('DBMS assignment due 12 Jan', at(4), id: 'u'),
        say('DBMS assignment moved to 14 Jan', at(5), by: 'Bala'),
        say('DBMS assignment 2 due 14 Jan', at(6), by: 'Priya', id: 'k'),
        say('DBMS assignment 2 moved to 13 Jan', at(8), by: 'Priya'),
      ];
      final result = run(chat, [dismiss('u#0', when: at(6, 20))]);
      expect(result.deadlines.single.id, 'k#0');
      expect(result.deadlines.single.reminderDates, contains(jan(13)));
    });

    test('also when the edited one was announced again after the edit', () {
      final chat = [
        say('OS quiz on 12 Jan', at(3)),
        say('DBMS quiz on 14 Jan', at(4), id: 'u'),
        say('Quiz cancelled', at(5), by: 'Bala'),
        say('DBMS quiz on 14 Jan', at(6), by: 'Priya', id: 'k'),
      ];
      for (final edit in [
        dismiss('u#0', when: at(5, 20)),
        tick('u#0', when: at(5, 20)),
      ]) {
        for (final messages in [chat.sublist(1), chat]) {
          final kept = run(messages, [edit]).deadlines.where((d) => !d.ticked);
          expect(kept.map((d) => d.id), contains('k#0'), reason: '$edit');
        }
      }
    });

    test('is not a reason to split what is surely one', () {
      final chat = [
        say('Assignment 2 due 12 Jan', at(4), id: 'u'),
        say('Assignment 2 moved to 14 Jan', at(5), by: 'Bala'),
        say('Assignment 2 due 14 Jan, reminder', at(6), by: 'Priya'),
      ];
      expect(run(chat, [dismiss('u#0', when: at(6, 20))]).deadlines, isEmpty);
      for (final edit in [
        tick('u#0', when: at(6, 20)),
        setDate('u#0', jan(20), when: at(6, 20)),
      ]) {
        expect(run(chat, [edit]).deadlines, hasLength(1), reason: '$edit');
      }
    });

    test('does not bring back what is announced after the dismissal', () {
      final chat = [
        say('DBMS quiz on 12 Jan', at(4), id: 'u'),
        say('DBMS quiz moved to 14 Jan', at(5), by: 'Bala'),
        say('DBMS quiz on 14 Jan', at(6), by: 'Priya'),
      ];
      expect(run(chat, [dismiss('u#0', when: at(5, 20))]).deadlines, isEmpty);
    });
  });

  group('an edit of work with a changed date', () {
    for (final work in ['DBMS record', 'DBMS assignment 2']) {
      for (final (change, day) in [
        ('$work moved to 14 Jan', 14),
        ('$work extended by 2 days', 14),
        ('$work moved to 10 Jan', 10),
        ('$work due 10 Jan', 10),
      ]) {
        test('leaves no copy: $change', () {
          final chat = [
            say('$work due 12 Jan', at(4), id: 'work'),
            say(change, at(5)),
            say('$work due $day Jan, dont forget', at(6), by: 'Priya'),
          ];
          expect(run(chat).deadlines.single.due, jan(day));
          final when = at(6, 20);
          List<Deadline> after(StudentEdit edit) => run(chat, [edit]).deadlines;
          expect(after(tick('work#0', when: when)).single.ticked, isTrue);
          expect(after(dismiss('work#0', when: when)), isEmpty);
          final dated = after(setDate('work#0', jan(13), when: when));
          expect(dated.single.due, jan(13));
        });
      }
    }

    /// The old date is over when the new one is announced again.
    List<Deadline> passed(StudentEdit edit, {required int newDay}) => run(
      [
        say('DBMS quiz on 5 Jan', at(3), id: 'quiz'),
        say('DBMS quiz moved to $newDay Jan', at(4), by: 'Bala'),
        say('DBMS quiz on $newDay Jan', at(6), by: 'Priya', id: 'again'),
      ],
      [edit],
    ).deadlines;

    test('ticks it also when the old date has passed', () {
      for (final when in [at(5, 20), at(6, 20)]) {
        final edit = tick('quiz#0', when: when);
        expect(passed(edit, newDay: 10).single.ticked, isTrue);
      }
    });

    test('does not tick what can be the quiz of the next week', () {
      for (final when in [at(5, 20), at(6, 20)]) {
        final edit = tick('quiz#0', when: when);
        final left = passed(edit, newDay: 11).where((d) => !d.ticked);
        expect(left.single.id, 'again#0');
      }
    });

    test('dismisses nothing announced after the old date has passed', () {
      for (final when in [at(5, 20), at(6, 20)]) {
        final edit = dismiss('quiz#0', when: when);
        expect(passed(edit, newDay: 10).single.id, 'again#0');
      }
    });

    test('keeps weekly quizzes apart', () {
      final chat = [
        say('DBMS quiz on 5 Jan', at(3), id: 'one'),
        say('DBMS quiz on 12 Jan', at(7), id: 'two'),
        say('DBMS quiz on 19 Jan', at(14), id: 'three'),
      ];
      for (final id in ['one#0', 'two#0', 'three#0']) {
        for (final edit in [
          tick(id, when: at(14, 20)),
          dismiss(id, when: at(14, 20)),
        ]) {
          final left = run(chat, [edit]).deadlines.where((d) => !d.ticked);
          expect(left, hasLength(2), reason: '$edit');
          expect(left.map((d) => d.id), isNot(contains(id)));
        }
      }
    });
  });

  group('an older message that makes an edited one a question', () {
    final next = say('DBMS quiz due next Friday', at(5), id: 'w');

    test('is not edited itself', () {
      for (final older in ['DBMS quiz due 12 Jan', 'DBMS quiz 1 due 12 Jan']) {
        final all = [say(older, at(3), id: 'o'), next];
        final hidden = run(all, [dismiss('w#0')]);
        expect(hidden.deadlines.single.id, 'o#0', reason: older);
        expect(hidden.deadlines.single.due, jan(12), reason: older);

        final ticked = run(all, [tick('w#0')]).deadlines;
        expect(
          {for (final d in ticked) d.id: d.ticked},
          {'o#0': false, 'w#0': true},
          reason: older,
        );

        final dated = run(all, [setDate('w#0', jan(7))]).deadlines;
        expect(
          {for (final d in dated) d.id: d.due},
          {'o#0': jan(12), 'w#0': jan(7)},
          reason: older,
        );
      }
    });

    test('can be edited after the import', () {
      final all = [say('DBMS quiz due 12 Jan', at(3), id: 'o'), next];
      expect(run(all, [dismiss('o#0')]).deadlines, isEmpty);
      expect(listed(run(all, [setDate('o#0', jan(11))])), ['DBMS quiz: 11']);
    });

    test('is not hidden when both dates were just given', () {
      final all = [
        say('DBMS quiz due 12 Jan', at(4), id: 'o'),
        say('DBMS quiz due 10 Jan', at(4, 20), by: 'Priya', id: 'w'),
      ];
      expect(listed(run(all, [dismiss('w#0')])), ['DBMS quiz: 12']);
    });
  });

  group('an older message that joins an answered question', () {
    test('does not ask again which Friday was meant', () {
      final record = say('OS record due next Friday', at(5), id: 'r');
      final older = say('OS record due 8 Jan', at(4), id: 'old');
      for (final chat in [
        [record],
        [older, record],
      ]) {
        final result = run(chat, [answer('r#0?', jan(8))]);
        expect(listed(result), ['OS record: 8']);
        expect(result.questions, isEmpty);
        expect(result.deadlines.single.reminderDates, [jan(8)]);
      }
      // The later one may be other work.
      final later = run([older, record], [answer('r#0?', jan(15))]);
      expect(listed(later), ['OS record: 8']);
      expect(later.deadlines.single.reminderDates, [jan(8), jan(15)]);
      // Asked with both imported already.
      expect(kinds(run([older, record])), [QuestionKind.newOrChange]);
      final whole = run([older, record], [choose('r#0?')]);
      expect(whole.questions, isEmpty);
    });

    final works = [
      say('DBMS assignment 1 due 12 Jan', at(3), id: 'a1'),
      say('DBMS assignment 2 due 13 Jan', at(3), id: 'a2'),
    ];

    test('keeps the picked cancellation', () {
      final off = say('Assignment cancelled', at(5), id: 'off');
      final older = say('Assignment postponed', at(4), by: 'Bala', id: 'old');
      final edits = [choose('off#0?', deadline: 'a2#0')];
      for (final chat in [
        [...works, off],
        [...works, older, off],
      ]) {
        final result = run(chat, edits);
        expect(
          titled(result, 'DBMS assignment 2').status,
          DeadlineStatus.cancelled,
        );
        expect(titled(result, 'DBMS assignment 1').status, DeadlineStatus.open);
        expect(result.questions, isEmpty);
      }
      // Asked with both imported already: one question, one answer.
      final whole = [...works, older, off];
      expect(run(whole).questions.single.id, 'old#0?');
      final result = run(whole, [choose('old#0?', deadline: 'a2#0')]);
      expect(result.questions, isEmpty);
    });

    test('keeps the picked extension', () {
      final two = say('Assignment extended by 2 days', at(5), id: 'two');
      final one = say(
        'Assignment extended by 1 day',
        at(4),
        by: 'Bala',
        id: 'one',
      );
      final edits = [choose('two#0?', deadline: 'a2#0')];
      for (final chat in [
        [...works, two],
        [...works, one, two],
      ]) {
        final result = run(chat, edits);
        expect(titled(result, 'DBMS assignment 2').due, jan(15));
        expect(titled(result, 'DBMS assignment 1').due, jan(12));
        expect(result.questions, isEmpty);
      }
    });

    test('settles a late extension with another date', () {
      final late = say('DBMS assignment 2 moved to 15 Jan', at(14), id: 'late');
      final older = say('DBMS assignment 2 due 13 Jan', at(2), id: 'old');
      expect(kinds(run([works.last, late])), [QuestionKind.lateExtension]);
      for (final (chat, id) in [
        ([works.last, late], 'a2#0'),
        ([older, works.last, late], 'a2#0'),
        ([older, works.last, late], 'old#0'),
      ]) {
        for (final edit in [
          answer('late#0?', jan(16), when: at(14, 20)),
          setDate(id, jan(16), when: at(14, 20)),
        ]) {
          final result = run(chat, [edit]);
          expect(listed(result), ['DBMS assignment 2: 16'], reason: '$edit');
          expect(result.questions, isEmpty, reason: '$edit');
          expect(result.deadlines.single.reminderDates, [jan(16)]);
        }
      }
      // A date that had passed already says nothing about the extension.
      final old = run(
        [works.last, late],
        [setDate('a2#0', jan(12), when: at(14, 20))],
      );
      expect(kinds(old), [QuestionKind.lateExtension]);
    });
  });

  test('an edit that is ignored counts for no other deadline', () {
    final record = say('OS record due next Friday', at(4), id: 'r');
    final edits = [answer('r#0?', jan(15), when: at(5, 21))];
    for (final ignored in [
      tick('gone#0'),
      setDate('gone#0', jan(9)),
      dismiss('gone#0'),
      undo('gone#0', 'gone'),
      choose('gone#0?'),
      answer('gone#0?', jan(9)),
    ]) {
      expect(
        run([record], [ignored, ...edits]),
        run([record], edits),
        reason: '$ignored',
      );
    }
  });

  group('a deadline added by hand', () {
    final byHand = AddByHand(
      madeAt: at(4),
      id: 'mine',
      groupId: 'class',
      title: 'DBMS assignment 3',
      due: jan(12),
    );

    test('hand-added deadline appears and can be changed by a message', () {
      expect(listed(run(const [], [byHand])), ['DBMS assignment 3: 12']);
      expect(run(const [], [byHand]).deadlines.single.id, 'mine');
      final change = say(
        'DBMS assignment 3 moved to 13 Jan',
        at(5),
        id: 'change',
      );
      final result = run([change], [byHand]);
      expect(listed(result), ['DBMS assignment 3: 13']);
      expect(result.questions, isEmpty);
      final back = run([change], [byHand, undo('mine', 'change')]);
      expect(listed(back), ['DBMS assignment 3: 12']);
    });

    test('takes the other edits and stays in its group', () {
      final result = run(
        [say('DBMS assignment 3 moved to 13 Jan', at(5), group: 'other')],
        [byHand, tick('mine'), setDate('mine', jan(11))],
      );
      expect(listed(result), ['DBMS assignment 3: 11']);
      expect(result.deadlines.single.ticked, isTrue);
      expect(run([a2], [byHand, dismiss('mine')]).deadlines, hasLength(1));
    });

    test('keeps the title it was given', () {
      final own = AddByHand(
        madeAt: at(4),
        id: 'mine',
        groupId: 'class',
        title: 'Buy a lab coat',
        due: jan(8),
      );
      final result = run([say('Submit by Friday', at(5))], [own]);
      expect(
        result.deadlines.map((d) => d.title),
        unorderedEquals(['Buy a lab coat', 'Submit by Friday']),
      );
    });
  });

  test('edit for an unknown deadline is ignored without error', () {
    final edits = [
      tick('gone#0'),
      tick(''),
      setDate('gone#0', jan(5)),
      dismiss('gone#0'),
      undo('gone#0', 'moved'),
      undo('a2#0', 'gone'),
      choose('gone#0?', deadline: 'a2#0'),
      choose('a2#0?', isNew: true),
      answer('gone#0?', jan(5)),
      answer('a2#0?', jan(20)),
    ];
    expect(run([a2, moved], edits), run([a2, moved]));
    expect(run(const [], edits), run(const []));
  });

  test('edits with the same content are equal', () {
    expect(tick('a2#0'), tick('a2#0'));
    expect({tick('a2#0'), tick('a2#0')}, hasLength(1));
    expect(tick('a2#0'), isNot(tick('a2#0', ticked: false)));
    expect(dismiss('a2#0'), isNot(undo('a2#0', 'moved')));
  });

  group('a day said of another task', () {
    final os = say('OS assignment 2 due tomorrow', at(4, 9), id: 'os');
    final borrowed = say(
      'DBMS quiz friday, dont forget OS assignment 2',
      at(4, 18),
      by: 'Priya',
      id: 'borrowed',
    );
    ReplayResult after(StudentEdit edit, [List<ChatMessage> more = const []]) =>
        run([os, borrowed, ...more], [edit]);

    test('leaves the own date, earlier or later, and asks', () {
      for (final day in [7, 12]) {
        for (final hour in [12, 20]) {
          final result = after(setDate('os#0', jan(day), when: at(4, hour)));
          final record = titled(result, 'OS assignment 2');
          expect(record.due, jan(day));
          expect(record.reminderDates, contains(jan(8)));
          expect(kinds(result), [QuestionKind.newOrChange]);
        }
      }
    });

    test('gives a dismissed deadline no later date when it comes back', () {
      final gone = dismiss('os#0', when: at(4, 12));
      expect(listed(after(gone)), ['DBMS quiz: 8']);
      final back = tick('os#0', when: at(4, 20), ticked: false);
      expect(listed(run([os, borrowed], [gone, back])), [
        'OS assignment 2: 5',
        'DBMS quiz: 8',
      ]);
    });

    test('is asked about once the student answered', () {
      final again = say(borrowed.text, at(4, 19), by: 'Bala', id: 'again');
      AnswerDeadline said({String? it, bool isNew = false}) =>
          choose('borrowed#1?', deadline: it, isNew: isNew, when: at(4, 20));
      final results = {
        said(it: 'os#0'): ['OS assignment 2: 8', 'DBMS quiz: 8'],
        said(isNew: true): [
          'OS assignment 2: 5',
          'DBMS quiz: 8',
          'OS assignment 2: 8',
        ],
        said(): ['OS assignment 2: 5', 'DBMS quiz: 8'],
      };
      for (final MapEntry(key: answer, value: dates) in results.entries) {
        final result = after(answer, [again]);
        expect(listed(result), unorderedEquals(dates));
        expect(result.questions, isEmpty);
      }
    });
  });

  group('a message that calls a date wrong', () {
    final first = say('DBMS assignment 2 due 6 Jan', at(4, 9), id: 'a2');
    final extended = say(
      'DBMS assignment 2 extended to Friday',
      at(4, 12),
      by: 'Priya',
      id: 'extended',
    );
    final wrong = say(
      '8 Jan is wrong for DBMS assignment 2',
      at(4, 18),
      by: 'Bala',
      id: 'wrong',
    );

    test('never changes the own date', () {
      ReplayResult own(int day, int hour) => run(
        [first, extended, wrong],
        [setDate('a2#0', jan(day), when: at(4, hour))],
      );
      expect(listed(own(7, 14)), ['DBMS assignment 2: 7']);
      expect(own(7, 14).questions, isEmpty);
      expect(listed(own(8, 14)), ['DBMS assignment 2: 8']);
      expect(kinds(own(8, 14)), [QuestionKind.conflict]);
      // The student had read it.
      expect(own(8, 20).questions, isEmpty);
    });

    test('or refuses it asks after the word of the student', () {
      final asked = say(
        'DBMS assignment 2 is not extended',
        at(4, 14),
        by: 'Bala',
        id: 'asked',
      );
      for (final edit in [
        answer('asked#0?', jan(8), when: at(4, 15)),
        setDate('a2#0', jan(8), when: at(4, 15)),
      ]) {
        for (final text in [
          'DBMS assignment 2 is not extended to 8 Jan',
          'DBMS assignment 2 is not moved to Friday',
          '8 Jan is wrong for DBMS assignment 2',
        ]) {
          for (final (hour, isNews) in [(14, false), (18, true)]) {
            final result = run(
              [
                first,
                extended,
                asked,
                say(text, at(4, hour, 30), by: 'Chitra', id: 'refusal'),
              ],
              [edit],
            );
            final reason = '$text after $edit';
            expect(listed(result), ['DBMS assignment 2: 8'], reason: reason);
            expect(
              kinds(result),
              isNews ? [QuestionKind.conflict] : isEmpty,
              reason: reason,
            );
          }
        }
      }
    });

    test('says nothing about a dismissed deadline or an undone move', () {
      for (final edit in [
        dismiss('a2#0', when: at(4, 14)),
        dismiss('a2#0', when: at(4, 20)),
      ]) {
        final result = run([first, extended, wrong], [edit]);
        expect(result.deadlines, isEmpty);
        expect(result.questions, isEmpty);
      }
      final undone = run(
        [first, extended, wrong],
        [undo('a2#0', 'extended', when: at(4, 14))],
      );
      expect(listed(undone), ['DBMS assignment 2: 6']);
      expect(undone.questions, isEmpty);
    });

    test('asks nothing that the student answered', () {
      final again = say(
        'DBMS assignment 2 due 8 Jan is fake',
        at(4, 19),
        by: 'Chitra',
        id: 'again',
      );
      for (final day in [6, 8]) {
        final result = run(
          [first, extended, wrong, again],
          [answer('wrong#0?', jan(day), when: at(4, 20))],
        );
        expect(listed(result), ['DBMS assignment 2: $day']);
        expect(result.questions, isEmpty);
      }
    });

    test('still asks for the date of the deadline the student chose', () {
      final record = say('DBMS record due 8 Jan', at(4, 10), id: 'record');
      final either = say(
        '8 Jan is wrong for DBMS',
        at(4, 18),
        by: 'Bala',
        id: 'wrong',
      );
      ReplayResult chosen(List<ChatMessage> chat, String id) =>
          run(chat, [choose('wrong#0?', deadline: id, when: at(4, 20))]);

      final moved = chosen([first, record, extended, either], 'a2#0');
      expect(kinds(moved), [QuestionKind.conflict]);
      expect(titled(moved, 'DBMS assignment 2').reminderDates, [
        jan(6),
        jan(8),
      ]);
      expect(titled(moved, 'DBMS record').reminderDates, [jan(8)]);

      // The date it is due on is the wrong one, and no other is known.
      final never = chosen([first, record, extended, either], 'record#0');
      expect(kinds(never), [QuestionKind.conflict]);
      expect(titled(never, 'DBMS record').reminderDates, [jan(8)]);
      final neither = say('DBMS assignment 1 due 8 Jan', at(4, 9), id: 'a1');
      final fixed = chosen([neither, record, either], 'record#0');
      expect(kinds(fixed), [QuestionKind.conflict]);
      expect(listed(fixed), hasLength(2));
    });
  });

  test('a repeated move goes where the student said it belongs', () {
    final result = run(
      [
        say('DBMS assignment 2 due 6 Jan', at(4, 9), id: 'a2'),
        say('OS record due 7 Jan', at(4, 10), id: 'record'),
        say(
          'DBMS assignment 2 extended to Friday',
          at(4, 12),
          by: 'Priya',
          id: 'extended',
        ),
        say('Yes extended to Friday', at(4, 18), by: 'Bala', id: 'yes'),
      ],
      [choose('yes#0?', deadline: 'record#0', when: at(4, 20))],
    );
    expect(listed(result), ['DBMS assignment 2: 8', 'OS record: 8']);
    expect(result.questions, isEmpty);
  });
}
