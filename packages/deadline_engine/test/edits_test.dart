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
      expect(result.deadlines.single.id, 'older#0');
      expect(run([older, first, second], [edits.first]).deadlines, isEmpty);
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

    test('an edit stays when its message loses a line', () {
      final edited = say('OS record due 7 Jan', at(4), id: 'list');
      final result = run([edited], [tick('list#1')]);
      expect(result.deadlines.single.ticked, isTrue);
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
}
