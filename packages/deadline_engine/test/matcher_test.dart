import 'dart:io';

import 'package:deadline_engine/src/clause.dart';
import 'package:deadline_engine/src/clause_reader.dart';
import 'package:deadline_engine/src/date_reader.dart';
import 'package:deadline_engine/src/lexicon.dart';
import 'package:deadline_engine/src/matcher.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

// 2026-03-02 is a Monday.
DueDate on(int day, [int? minute]) =>
    DueDate(day: DateTime(2026, 3, day), minuteOfDay: minute);

final now = DateTime(2026, 3, 2, 18);
const monday = 2, wednesday = 4, thursday = 5, friday = 6;

Topic topic([String? subject, TaskKind? kind, int? number, String? unknown]) =>
    Topic(
      subject: subject,
      kind: kind,
      number: number,
      unknownSubject: unknown,
    );

/// A change sent [now], by default moving the date to Friday.
Clause clause(
  Topic about, {
  DueDate? to,
  DueDate? old,
  int? extendBy,
  MessageClass type = MessageClass.change,
  bool dated = true,
}) => Clause(
  type: type,
  topic: about,
  date: dated
      ? DateReading(due: to ?? on(friday), alternative: null, start: 0, end: 0)
      : null,
  oldDate: old,
  extendByDays: extendBy,
  text: 'moved',
);

ChatMessage message({String sender = 'Zed', DateTime? at}) => ChatMessage(
  id: 'change',
  groupId: 'class',
  sender: sender,
  text: 'moved',
  sentAt: at ?? now,
  source: MessageSource.export,
  edited: false,
  deleted: false,
);

HistoryEntry entry(String sender, DateTime at) => HistoryEntry(
  messageId: 'm',
  sender: sender,
  at: at,
  from: null,
  to: null,
  reasons: const [],
);

Deadline deadline(
  String id,
  Topic about, {
  DueDate? due,
  DeadlineStatus status = DeadlineStatus.open,
  bool ticked = false,
  List<HistoryEntry> history = const [],
}) => Deadline(
  id: id,
  groupId: 'class',
  topic: about,
  title: id,
  due: due ?? on(thursday),
  status: status,
  ticked: ticked,
  flags: const {},
  reminderDates: const [],
  history: history,
  messageIds: const {},
  revision: 0,
);

/// Deadlines are last mentioned far back unless [since] says otherwise.
MatchOutcome match(
  Clause change,
  List<Deadline> deadlines, {
  ChatMessage? from,
  int since = 100,
}) => matchChange(
  change,
  from ?? message(),
  deadlines,
  messagesSince: (_) => since,
);

String winner(MatchOutcome outcome) {
  expect(outcome, isA<Winner>());
  return (outcome as Winner).candidate.deadline.id;
}

List<String> asked(MatchOutcome outcome) {
  expect(outcome, isA<Ask>());
  return [for (final c in (outcome as Ask).candidates) c.deadline.id];
}

final dbms = topic('DBMS');
final assignment = topic('DBMS', TaskKind.assignment);
final record = topic('DBMS', TaskKind.record);

void main() {
  group('choosing', () {
    test('DBMS moved to Friday, one DBMS deadline', () {
      final outcome = match(clause(dbms), [deadline('a', assignment)]);
      expect(winner(outcome), 'a');
    });

    test('DBMS moved to Friday, DBMS assignment and DBMS record open', () {
      final outcome = match(clause(dbms), [
        deadline('a', assignment),
        deadline('r', record),
      ]);
      expect(asked(outcome), ['a', 'r']);
    });

    test('DBMS assignment moved, assignment and record open', () {
      final outcome = match(clause(assignment), [
        deadline('r', record),
        deadline('a', assignment),
      ]);
      expect(winner(outcome), 'a');
    });

    test('A1 and A2 open, A2 just discussed by same sender', () {
      final outcome = match(clause(assignment), [
        deadline(
          'a1',
          topic('DBMS', TaskKind.assignment, 1),
          history: [entry('Arun', DateTime(2026, 2, 20))],
        ),
        deadline(
          'a2',
          topic('DBMS', TaskKind.assignment, 2),
          history: [entry('Zed', now)],
        ),
      ], since: 0);
      expect(asked(outcome), ['a2', 'a1']);
    });

    test('moved to Friday with no topic, one deadline open', () {
      final outcome = match(clause(topic()), [deadline('a', assignment)]);
      expect(asked(outcome), ['a']);
    });

    test('Wednesday one is now Friday, one of three due Wednesday', () {
      final outcome = match(clause(topic(), old: on(wednesday)), [
        deadline('a', assignment, due: on(wednesday)),
        deadline('b', topic('OS'), due: on(thursday)),
        deadline('c', topic('CN'), due: on(thursday)),
      ]);
      expect(winner(outcome), 'a');
    });

    test('different subject named', () {
      final outcome = match(clause(topic('OS')), [deadline('a', assignment)]);
      expect(outcome, isA<NoMatch>());
    });

    test('different number named', () {
      final outcome = match(clause(topic('DBMS', null, 2)), [
        deadline('a1', topic('DBMS', null, 1)),
      ]);
      expect(outcome, isA<NoMatch>());
    });

    test('cancelled and dismissed deadlines are ruled out', () {
      final outcome = match(clause(dbms), [
        deadline('c', assignment, status: DeadlineStatus.cancelled),
        deadline('d', assignment, status: DeadlineStatus.dismissed),
      ]);
      expect(outcome, isA<NoMatch>());
    });

    test('ticked deadline still matches', () {
      final outcome = match(clause(dbms), [
        deadline('a', assignment, ticked: true),
      ]);
      expect(winner(outcome), 'a');
    });

    test('winner carries readable reasons', () {
      final outcome = match(clause(topic('DBMS', null, 2), old: on(thursday)), [
        deadline('a', topic('DBMS', null, 2)),
      ]);
      expect(
        (outcome as Winner).candidate.reasons,
        containsAll([
          'same subject: DBMS',
          'same number: 2',
          'names the old date',
          'only open deadline that fits',
        ]),
      );
    });

    test('candidates sort by score, then due date, then id', () {
      final outcome = match(clause(dbms), [
        deadline('c', assignment, due: on(friday)),
        deadline('b', assignment),
        deadline('a', assignment),
      ]);
      expect(asked(outcome), ['a', 'b', 'c']);
    });
  });

  group('direction', () {
    // Named by number alone, with a second deadline taking away the "only one"
    // point: 'a' scores exactly 4 with a lead of 4.
    final two = topic(null, null, 2);
    final open = [
      deadline('a', topic('DBMS', TaskKind.assignment, 2)),
      deadline('other', topic(null, TaskKind.record)),
    ];

    test('4 points are enough to move earlier', () {
      expect(winner(match(clause(two, to: on(wednesday)), open)), 'a');
    });

    test('4 points are not enough to move later', () {
      expect(asked(match(clause(two, to: on(friday)), open)), ['a']);
    });

    test('an extension counts as moving later', () {
      final change = clause(two, dated: false, extendBy: 2);
      expect(asked(match(change, open)), ['a']);
    });

    test('a time on the same day is earlier than no time', () {
      final change = clause(two, to: on(thursday, 17 * 60));
      expect(winner(match(change, open)), 'a');
    });

    test('cancellation, confirmation, postponement and equal date need 4', () {
      for (final change in [
        clause(two, type: MessageClass.cancellation, dated: false),
        clause(two, type: MessageClass.postponedNoDate, dated: false),
        clause(two, type: MessageClass.confirmation, to: on(thursday)),
        clause(two, to: on(thursday)),
      ]) {
        expect(winner(match(change, open)), 'a', reason: '$change');
      }
    });

    test('cancellation and postponement naming a later date need only 4', () {
      for (final type in [
        MessageClass.cancellation,
        MessageClass.postponedNoDate,
      ]) {
        final change = clause(two, type: type, to: on(friday));
        expect(winner(match(change, open)), 'a', reason: type.name);
      }
    });
  });

  group('every rival is compared', () {
    final dsa = topic(null, null, null, 'DSA');
    final dsaAssignment = topic(null, TaskKind.assignment, 2, 'DSA');

    test('a higher known subject stops a bare unknown one from winning', () {
      final outcome = match(clause(dsaAssignment), [
        deadline('bare', dsa),
        deadline('ds', topic('Data Structures', TaskKind.assignment, 2)),
      ]);
      expect(asked(outcome), ['ds', 'bare']);
    });

    test('a higher unknown subject stops a bare known one from winning', () {
      final outcome = match(clause(topic('DBMS', TaskKind.assignment, 2)), [
        deadline('bare', dbms),
        deadline('other', topic(null, TaskKind.assignment, 2, 'Database')),
      ]);
      expect(asked(outcome), ['other', 'bare']);
    });

    test('a near unknown subject stops an unnumbered assignment', () {
      final outcome = match(clause(topic('DBMS', TaskKind.assignment, 2)), [
        deadline('bare', assignment),
        deadline('other', topic(null, TaskKind.assignment, 2, 'Database')),
      ]);
      expect(asked(outcome), ['bare', 'other']);
    });

    test('a shared unknown subject beats an unrelated deadline', () {
      final outcome = match(clause(dsa), [
        deadline('d', dsa),
        deadline('a', assignment),
      ]);
      expect(winner(outcome), 'd');
    });

    test('a past-due rival is compared without its penalty', () {
      final outcome = match(clause(assignment), [
        deadline('a1', topic('DBMS', TaskKind.assignment, 1), due: on(1)),
        deadline('a2', topic('DBMS', TaskKind.assignment, 2)),
      ]);
      expect(asked(outcome), ['a2', 'a1']);
    });

    test('a candidate below 1 point is not brought back as a rival', () {
      final outcome = match(clause(topic(null, TaskKind.assignment)), [
        deadline('a', assignment),
        deadline('o', topic('OS')),
      ]);
      expect(asked(outcome), ['a']);
    });

    test('a number without a subject asks beside an unnumbered one', () {
      final os = deadline('os', topic('OS', TaskKind.assignment, 2));
      final change = clause(topic(null, TaskKind.assignment, 2));
      expect(winner(match(change, [os])), 'os');
      expect(asked(match(change, [os, deadline('d', assignment)])), [
        'os',
        'd',
      ]);
      // Said without the kind, the unnumbered one scores nothing but is listed.
      final bare = clause(topic(null, null, 2));
      expect(asked(match(bare, [os, deadline('d', assignment)])), ['os', 'd']);
    });

    test('a postponed deadline takes its new date after the old one', () {
      final postponed = deadline(
        'a',
        assignment,
      ).copyWith(flags: {DeadlineFlag.postponedNoDate});
      final from = message(at: DateTime(2026, 3, 10, 9));
      final outcome = match(clause(assignment, to: on(13)), [
        postponed,
      ], from: from);
      expect(winner(outcome), 'a');
      expect(
        (outcome as Winner).candidate.reasons,
        isNot(contains('already past due')),
      );
    });

    test('a subject picks its only deadline despite unrelated ones', () {
      final outcome = match(clause(dbms), [
        deadline('a', assignment),
        deadline('fee', topic(null, TaskKind.fee)),
      ]);
      expect(winner(outcome), 'a');
    });

    test('a deadline that can never win is not called the only one', () {
      final outcome = match(clause(assignment), [deadline('r', record)]);
      expect(
        (outcome as Ask).candidates.single.reasons,
        isNot(contains('only open deadline that fits')),
      );
    });
  });

  group('a named number the best deadline does not have', () {
    final change = clause(topic('DBMS', TaskKind.assignment, 2));
    final plain = deadline('a', assignment);
    // Mentioned just now by the sender of the change.
    final recent = deadline('a', assignment, history: [entry('Zed', now)]);

    MatchOutcome against(Deadline best, [Deadline? other]) =>
        match(change, [best, ?other], since: 0);

    test('asks beside a subjectless one with the number', () {
      final other = deadline('n', topic(null, TaskKind.assignment, 2));
      expect(asked(against(recent, other)), ['a', 'n']);
    });

    test('asks beside one with only the number', () {
      final other = deadline('n', topic(null, null, 2));
      expect(asked(against(plain, other)), ['a', 'n']);
    });

    test('asks beside an unknown subject with the number', () {
      final other = deadline(
        'n',
        topic(null, TaskKind.assignment, 2, 'Database'),
      );
      expect(asked(against(recent, other)), ['a', 'n']);
    });

    test('ignores another known subject', () {
      final other = deadline('n', topic('OS', TaskKind.assignment, 2));
      expect(winner(against(plain, other)), 'a');
    });

    test('ignores another known kind', () {
      final other = deadline('n', topic(null, TaskKind.record, 2));
      expect(winner(against(recent, other)), 'a');
    });

    test('wins when it is the only one', () {
      expect(winner(against(plain)), 'a');
    });
  });

  group('another kind or date', () {
    test('a deadline of another kind never wins', () {
      final outcome = match(clause(topic('DBMS', TaskKind.assignment, 2)), [
        deadline('r2', topic('DBMS', TaskKind.record, 2)),
      ]);
      expect(asked(outcome), ['r2']);
      expect((outcome as Ask).candidates.single.score, 6);
    });

    test('a named old date that does not fit never wins', () {
      final outcome = match(clause(dbms, old: on(wednesday)), [
        deadline('a', assignment),
      ]);
      expect(asked(outcome), ['a']);
    });

    test('a named old time that does not fit never wins', () {
      final outcome = match(clause(dbms, old: on(thursday, 540)), [
        deadline('a', assignment, due: on(thursday, 600)),
      ]);
      expect(asked(outcome), ['a']);
    });

    test('a blocked candidate within the lead stops a clean one', () {
      // Clean: 4 + 4 = 8. Blocked by its kind: 4 + 4 - 3 + 1 sender = 6.
      final outcome = match(clause(topic('DBMS', TaskKind.assignment, 2)), [
        deadline('clean', topic('DBMS', null, 2)),
        deadline(
          'r2',
          topic('DBMS', TaskKind.record, 2),
          history: [entry('Zed', DateTime(2026, 2, 1))],
        ),
      ]);
      expect(asked(outcome), ['clean', 'r2']);
    });
  });

  group('no topic at all', () {
    final open = [
      deadline('b', record, due: on(friday)),
      deadline('a', assignment),
      deadline('c', topic('OS')),
      deadline('x', assignment, status: DeadlineStatus.cancelled),
    ];

    test('asks with every deadline that is not ruled out, even at 0', () {
      for (final type in [
        MessageClass.change,
        MessageClass.cancellation,
        MessageClass.postponedNoDate,
      ]) {
        final outcome = match(clause(topic(), type: type), open);
        expect(asked(outcome), ['a', 'c', 'b'], reason: type.name);
      }
    });

    test('is no match when every deadline is ruled out', () {
      expect(match(clause(topic()), [open.last]), isA<NoMatch>());
      expect(match(clause(topic()), []), isA<NoMatch>());
    });

    test('does not apply to a confirmation', () {
      final change = clause(topic(), type: MessageClass.confirmation);
      expect(match(change, open), isA<NoMatch>());
    });
  });

  group('old date', () {
    List<Deadline> open(int? minute) => [
      deadline('a', topic(), due: on(wednesday, minute)),
      deadline('b', topic()),
    ];

    test('without a time matches any time that day', () {
      final change = clause(topic(), old: on(wednesday));
      expect(winner(match(change, open(600))), 'a');
    });

    test('with a time must match the time too', () {
      final change = clause(topic(), old: on(wednesday, 540));
      expect(match(change, open(600)), isA<NoMatch>());
      expect(winner(match(change, open(540))), 'a');
    });
  });

  group('past due', () {
    Deadline dueOn(int day, [int? minute]) =>
        deadline('a', assignment, due: on(day, minute));

    test('deadline passed yesterday', () {
      final from = message(at: DateTime(2026, 3, 6, 9));
      final change = clause(dbms, to: on(9));
      expect(asked(match(change, [dueOn(thursday)], from: from)), ['a']);
    });

    test('passed two days ago asks, three days ago does not match', () {
      final from = message(at: DateTime(2026, 3, 7, 9));
      final change = clause(dbms, to: on(9));
      expect(asked(match(change, [dueOn(thursday)], from: from)), ['a']);
      expect(match(change, [dueOn(wednesday)], from: from), isA<NoMatch>());
    });

    test('no time means the end of the day', () {
      final from = message(at: DateTime(2026, 3, 5, 23, 59));
      expect(winner(match(clause(dbms), [dueOn(thursday)], from: from)), 'a');
    });

    test('a time passed earlier today is past due', () {
      final atTime = message(at: DateTime(2026, 3, 5, 17));
      final after = message(at: DateTime(2026, 3, 5, 17, 1));
      final open = [dueOn(thursday, 17 * 60)];
      expect(winner(match(clause(dbms), open, from: atTime)), 'a');
      expect(asked(match(clause(dbms), open, from: after)), ['a']);
    });

    test('kept below 1 point when the subject matches', () {
      final from = message(at: DateTime(2026, 3, 6, 9));
      final outcome = match(clause(assignment), [
        deadline('r', record),
      ], from: from);
      // 4 same subject - 3 different kind + 1 only one - 3 past due.
      expect(asked(outcome), ['r']);
      expect((outcome as Ask).candidates.single.score, -1);
    });
  });

  group('recent mention', () {
    Ask recent({required int since, required Duration ago}) =>
        match(clause(topic()), [
          deadline(
            'a',
            assignment,
            history: [
              entry('Arun', DateTime(2026, 2, 1)),
              entry('Bala', now.subtract(ago)),
            ],
          ),
        ], since: since) as Ask;

    int score({int since = 10, Duration ago = const Duration(hours: 6)}) =>
        recent(since: since, ago: ago).candidates.single.score;

    test('counts within 10 messages and 6 hours of the latest entry', () {
      expect(score(), 2);
    });

    test('does not count after 10 messages or after 6 hours', () {
      expect(score(since: 11), 1);
      expect(score(ago: const Duration(hours: 6, minutes: 1)), 1);
    });

    test('never counts with empty history', () {
      final outcome = match(clause(topic()), [
        deadline('a', assignment),
      ], since: 0);
      expect((outcome as Ask).candidates.single.score, 1);
    });

    test('same sender means the sender of the founding message', () {
      final open = [
        deadline(
          'a',
          assignment,
          history: [
            entry('Arun', DateTime(2026, 2, 1)),
            entry('Bala', DateTime(2026, 2, 2)),
          ],
        ),
      ];
      int scoreFrom(String sender) => (match(
        clause(topic()),
        open,
        from: message(sender: sender),
      ) as Ask).candidates.single.score;
      expect(scoreFrom('Arun'), 2);
      expect(scoreFrom('Bala'), 1);
    });
  });

  group('unknown subject', () {
    final dsa = topic(null, null, null, 'DSA');

    test('unknown subject DSA', () {
      final outcome = match(clause(dsa), [deadline('a', assignment)]);
      expect(asked(outcome), ['a']);
    });

    test('asks even with no deadline to offer', () {
      expect(asked(match(clause(dsa), [])), isEmpty);
      // Another unknown word is offered, but cannot win.
      final other = deadline('o', topic(null, null, null, 'OOPS'));
      expect(asked(match(clause(dsa), [other])), ['o']);
    });

    test('the same unknown subject, in any case, may win', () {
      final outcome = match(clause(dsa), [
        deadline('a', assignment),
        deadline('d', topic(null, null, null, 'dsa')),
      ]);
      expect(winner(outcome), 'd');
    });

    test('an unshared unknown subject lists all that are not ruled out', () {
      final outcome = match(clause(topic(null, TaskKind.quiz, null, 'DSA')), [
        deadline('a', assignment),
        deadline('n', topic(null, TaskKind.quiz)),
        deadline('c', assignment, status: DeadlineStatus.cancelled),
      ]);
      expect(asked(outcome), ['n', 'a']);
    });

    test('a known subject with an unknown word asks', () {
      // "DBMS hackathon moved to friday" must not move the DBMS quiz.
      final hackathon = clause(topic('DBMS', null, null, 'hackathon'));
      final quiz = deadline('q', topic('DBMS', TaskKind.quiz));
      expect(asked(match(hackathon, [quiz])), ['q']);
      final other = deadline('h', topic(null, null, null, 'hackathon'));
      expect(match(hackathon, [quiz, other]), isA<Ask>());
    });

    test('a known subject never wins over an unknown one', () {
      final outcome = match(clause(topic('DBMS', null, 2)), [
        deadline('d', topic(null, null, 2, 'DSA')),
      ]);
      expect(asked(outcome), ['d']);
    });

    test('a subject missing on one side neither scores nor rules out', () {
      final outcome = match(clause(dbms), [deadline('n', topic())]);
      expect((outcome as Ask).candidates.single.score, 1);
    });
  });

  group('a message about other work never wins', () {
    final reader = ClauseReader(
      Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync()),
      const [Subject(name: 'DBMS', aliases: [])],
    );
    Clause said(String text) => reader
        .read(
          ChatMessage(
            id: 'change',
            groupId: 'class',
            sender: 'Zed',
            text: text,
            sentAt: now,
            source: MessageSource.export,
            edited: false,
            deleted: false,
          ),
        )
        .single;

    for (final (text, stored) in [
      ('No practicals tomorrow', TaskKind.exam),
      ('No practical tomorrow', TaskKind.exam),
      ('No presentation tomorrow', TaskKind.exam),
      ('DBMS viva postponed to 11 mar', TaskKind.exam),
      ('DBMS viva cancelled', TaskKind.exam),
      ('DBMS practical moved to friday', TaskKind.exam),
      ('DBMS practical cancelled', TaskKind.viva),
      ('DBMS presentation moved to friday', TaskKind.exam),
      ('DBMS retest cancelled', TaskKind.quiz),
    ]) {
      test('$text, with a ${stored.name}', () {
        for (final due in [on(3), on(thursday), on(friday)]) {
          final outcome = match(said(text), [
            deadline('d', topic('DBMS', stored), due: due),
          ]);
          expect(outcome, anyOf(isA<Ask>(), isA<NoMatch>()));
        }
      });
    }

    test('but it does win over the same work', () {
      for (final (text, kind) in [
        ('DBMS viva postponed to 11 mar', TaskKind.viva),
        ('DBMS retest cancelled', TaskKind.retest),
        ('DBMS practical exam moved to friday', TaskKind.exam),
      ]) {
        final outcome = match(said(text), [
          deadline('d', topic('DBMS', kind), due: on(thursday)),
        ]);
        expect(winner(outcome), 'd', reason: text);
      }
    });
  });
}
