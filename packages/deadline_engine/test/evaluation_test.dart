import 'package:deadline_engine/src/evaluation.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

DueDate on(int day, [int? minuteOfDay]) =>
    DueDate(day: DateTime(2027, 1, day), minuteOfDay: minuteOfDay);

Topic about(
  String? subject, {
  TaskKind? kind = TaskKind.assignment,
  int? number,
  String? unknownSubject,
}) => Topic(
  subject: subject,
  kind: kind,
  number: number,
  unknownSubject: unknownSubject,
);

Deadline deadline(
  String id,
  DueDate due, {
  Topic? topic,
  DeadlineStatus status = DeadlineStatus.open,
  bool ticked = false,
}) => Deadline(
  id: id,
  groupId: 'g',
  topic: topic ?? about('DBMS'),
  title: id,
  due: due,
  status: status,
  ticked: ticked,
  flags: const {},
  reminderDates: [due],
  history: const [],
  messageIds: const {},
  revision: 0,
);

Expected label(DueDate due, {Topic? topic}) =>
    Expected(topic: topic ?? about('DBMS'), due: due);

Question question(String id, List<String> deadlineIds) => Question(
  id: id,
  kind: QuestionKind.whichDate,
  messageId: 'm',
  deadlineIds: deadlineIds,
  proposed: null,
  alternative: null,
  subjectWord: null,
  canBeNew: false,
);

Score score(
  List<Deadline> deadlines,
  List<Expected> expected, [
  List<Question> questions = const [],
]) => evaluate(
  ReplayResult(deadlines: deadlines, questions: questions),
  expected,
);

/// The counts in the order correct, missed, false, wrong, later, questions.
List<int> counts(Score s) => [
  s.correct,
  s.missed,
  s.falseDeadlines,
  s.wrongDates,
  s.wrongLaterDates,
  s.questions,
];

void main() {
  group('counts', () {
    test('a perfect result has only correct ones', () {
      final s = score(
        [
          deadline('a', on(8)),
          deadline('b', on(9, 600), topic: about('OS', kind: TaskKind.record)),
        ],
        [
          label(on(9, 600), topic: about('OS', kind: TaskKind.record)),
          label(on(8)),
        ],
      );
      expect(counts(s), [2, 0, 0, 0, 0, 0]);
    });

    test('a label with no deadline is missed', () {
      expect(counts(score([], [label(on(8))])), [0, 1, 0, 0, 0, 0]);
    });

    test('a deadline with no label is false', () {
      expect(counts(score([deadline('a', on(8))], [])), [0, 0, 1, 0, 0, 0]);
    });

    test('an earlier day is wrong but not later', () {
      final s = score([deadline('a', on(7))], [label(on(8))]);
      expect(counts(s), [0, 0, 0, 1, 0, 0]);
    });

    test('a later day is wrong and later', () {
      final s = score([deadline('a', on(9))], [label(on(8))]);
      expect(counts(s), [0, 0, 0, 1, 1, 0]);
    });

    test('a question naming no deadline counts once', () {
      final s = score([], [], [question('q1', []), question('q2', [])]);
      expect(counts(s), [0, 0, 0, 0, 0, 2]);
    });

    test('toString puts one count on each line', () {
      const s = Score(
        correct: 1,
        missed: 2,
        falseDeadlines: 3,
        wrongDates: 4,
        wrongLaterDates: 5,
        questions: 6,
      );
      expect(
        s.toString(),
        'correct: 1\n'
        'missed: 2\n'
        'false deadlines: 3\n'
        'wrong dates: 4\n'
        'wrong dates that are later: 5\n'
        'questions: 6',
      );
    });
  });

  group('times', () {
    test('a label without a time ignores the engine time', () {
      final s = score([deadline('a', on(8, 600))], [label(on(8))]);
      expect(counts(s), [1, 0, 0, 0, 0, 0]);
    });

    test('an earlier time is wrong but not later', () {
      final s = score([deadline('a', on(8, 600))], [label(on(8, 1020))]);
      expect(counts(s), [0, 0, 0, 1, 0, 0]);
    });

    test('a later time is wrong and later', () {
      final s = score([deadline('a', on(8, 1080))], [label(on(8, 1020))]);
      expect(counts(s), [0, 0, 0, 1, 1, 0]);
    });

    test('a missing time on the right day is wrong but not later', () {
      final s = score([deadline('a', on(8))], [label(on(8, 1020))]);
      expect(counts(s), [0, 0, 0, 1, 0, 0]);
    });

    test('a later day is later even without a time', () {
      final s = score([deadline('a', on(9))], [label(on(8, 1020))]);
      expect(counts(s), [0, 0, 0, 1, 1, 0]);
    });
  });

  group('which deadlines are scored', () {
    test('cancelled and dismissed ones are not', () {
      final s = score(
        [
          deadline('a', on(8), status: DeadlineStatus.cancelled),
          deadline('b', on(9), status: DeadlineStatus.dismissed),
        ],
        [label(on(8))],
      );
      expect(counts(s), [0, 1, 0, 0, 0, 0]);
    });

    test('ticked ones are', () {
      final s = score([deadline('a', on(8), ticked: true)], [label(on(8))]);
      expect(counts(s), [1, 0, 0, 0, 0, 0]);
    });
  });

  group('pairing', () {
    test('ignores the case of the subject', () {
      final s = score(
        [deadline('a', on(8), topic: about('dbms'))],
        [label(on(8))],
      );
      expect(counts(s), [1, 0, 0, 0, 0, 0]);
    });

    test('takes an unknown subject as the subject', () {
      final s = score(
        [deadline('a', on(8), topic: about(null, unknownSubject: 'dbms'))],
        [label(on(8))],
      );
      expect(counts(s), [1, 0, 0, 0, 0, 0]);
    });

    test('needs the same subject, kind and number', () {
      for (final other in [
        about('OS'),
        about(null),
        about('DBMS', kind: TaskKind.record),
        about('DBMS', number: 2),
      ]) {
        final s = score([deadline('a', on(8), topic: other)], [label(on(8))]);
        expect(counts(s), [0, 1, 1, 0, 0, 0], reason: '$other');
      }
    });

    test('takes exact dates first, whatever the label order', () {
      final deadlines = [deadline('a', on(10)), deadline('b', on(12))];
      for (final expected in [
        [label(on(9)), label(on(10))],
        [label(on(10)), label(on(9))],
      ]) {
        expect(counts(score(deadlines, expected)), [1, 0, 0, 1, 1, 0]);
      }
    });

    test('then takes the nearest date', () {
      final s = score(
        [deadline('a', on(20)), deadline('b', on(9))],
        [label(on(8))],
      );
      // 'b' pairs as one day late; 'a' is left over.
      expect(counts(s), [0, 0, 1, 1, 1, 0]);
    });

    test('takes the exact time first on the same day', () {
      final s = score(
        [deadline('a', on(8, 600)), deadline('b', on(8, 1020))],
        [label(on(8)), label(on(8, 600))],
      );
      expect(counts(s), [2, 0, 0, 0, 0, 0]);
    });

    test('uses each deadline and label once', () {
      expect(
        counts(score([deadline('a', on(8))], [label(on(8)), label(on(8))])),
        [1, 1, 0, 0, 0, 0],
      );
      expect(
        counts(
          score([deadline('a', on(8)), deadline('b', on(8))], [label(on(8))]),
        ),
        [1, 0, 1, 0, 0, 0],
      );
    });
  });

  group('input order', () {
    List<List<T>> orders<T>(List<T> items) => items.length < 2
        ? [items]
        : [
            for (var i = 0; i < items.length; i++)
              for (final rest in orders([...items]..removeAt(i)))
                [items[i], ...rest],
          ];

    void same(
      String name,
      List<Deadline> deadlines,
      List<Expected> expected,
      List<int> result, [
      List<Question> questions = const [],
    ]) {
      test(name, () {
        for (final d in orders(deadlines)) {
          for (final e in orders(expected)) {
            expect(
              counts(score(d, e, questions)),
              result,
              reason: '$d ${e.map((x) => x.due).toList()}',
            );
          }
        }
      });
    }

    same(
      'the later of two equally near deadlines pairs',
      [deadline('a', on(8)), deadline('b', on(12))],
      [label(on(10))],
      [0, 0, 1, 1, 1, 0],
    );
    same(
      'the label the deadline is late for pairs',
      [deadline('a', on(10))],
      [label(on(8)), label(on(12))],
      [0, 1, 0, 1, 1, 0],
    );
    same(
      'the later of two equally near times pairs',
      [deadline('a', on(8, 960)), deadline('b', on(8, 1080))],
      [label(on(8, 1020))],
      [0, 0, 1, 1, 1, 0],
    );
    same(
      'several ties at once',
      [deadline('a', on(8)), deadline('b', on(12)), deadline('c', on(12))],
      [label(on(10)), label(on(10)), label(on(14))],
      [0, 0, 0, 3, 2, 0],
    );
    same(
      'an untimed and a timed label on one day',
      [deadline('a', on(8, 960)), deadline('b', on(8, 1380))],
      [label(on(8)), label(on(8, 1020))],
      [1, 0, 0, 1, 1, 0],
    );
  });

  group('a label without a time', () {
    test('lets a deadline without a question pair, whatever its time', () {
      for (final asked in [on(8, 1380), on(8)]) {
        final s = score(
          [deadline('a', on(8, 1020)), deadline('b', asked)],
          [label(on(8))],
          [
            question('q', ['b']),
          ],
        );
        expect(counts(s), [1, 0, 0, 0, 0, 1], reason: '$asked');
      }
    });

    test('leaves an exact match to the timed label', () {
      final s = score(
        [deadline('a', on(8, 1020)), deadline('b', on(8, 1380))],
        [label(on(8)), label(on(8, 1020))],
      );
      expect(counts(s), [2, 0, 0, 0, 0, 0]);
    });
  });

  group('open questions', () {
    test('a questioned deadline is only a question, and not missed', () {
      final s = score([deadline('a', on(9))], [label(on(8))], [
        question('q', ['a']),
      ]);
      expect(counts(s), [0, 0, 0, 0, 0, 1]);
    });

    test('a questioned deadline without a label is not false', () {
      final s = score(
        [deadline('a', on(8))],
        [],
        [
          question('q', ['a']),
        ],
      );
      expect(counts(s), [0, 0, 0, 0, 0, 1]);
    });

    test('a deadline named twice counts once', () {
      final s = score([deadline('a', on(8))], [label(on(8))], [
        question('q1', ['a']),
        question('q2', ['a']),
      ]);
      expect(counts(s), [0, 0, 0, 0, 0, 1]);
    });

    test('every deadline a question names counts', () {
      final s = score(
        [deadline('a', on(8)), deadline('b', on(9))],
        [label(on(8))],
        [
          question('q', ['a', 'b']),
        ],
      );
      expect(counts(s), [0, 0, 0, 0, 0, 2]);
    });
  });

  group('questions without an open deadline', () {
    test('each count once', () {
      final s = score(
        [
          deadline('a', on(8), status: DeadlineStatus.cancelled),
          deadline('b', on(9), status: DeadlineStatus.dismissed),
        ],
        [],
        [
          question('q1', ['a', 'b']),
          question('q2', ['gone']),
        ],
      );
      expect(counts(s), [0, 0, 0, 0, 0, 2]);
    });

    test('are not added when one named deadline is open', () {
      final s = score(
        [deadline('a', on(8))],
        [],
        [
          question('q', ['gone', 'a']),
        ],
      );
      expect(counts(s), [0, 0, 0, 0, 0, 1]);
    });
  });

  test(
    'on equal closeness the deadline without a question takes the label',
    () {
      for (final asked in ['a', 'b']) {
        final s = score(
          [deadline('a', on(8)), deadline('b', on(8))],
          [label(on(8))],
          [
            question('q', [asked]),
          ],
        );
        expect(counts(s), [1, 0, 0, 0, 0, 1], reason: asked);
      }
    },
  );

  group('parseLabels', () {
    test('reads subjects and deadlines', () {
      final labels = parseLabels('''
{"subjects": [{"name": "DBMS", "aliases": ["db"]}],
 "deadlines": [
   {"subject": "DBMS", "kind": "assignment", "number": 2, "due": "2027-01-08"},
   {"kind": "fee", "due": "2027-01-09", "time": "17:05"},
   {"subject": "Db", "due": "2027-01-10"}
 ]}''');

      expect(labels.subjects, [
        const Subject(name: 'DBMS', aliases: ['db']),
      ]);
      expect(labels.deadlines.map((d) => d.topic), [
        about('DBMS', number: 2),
        about(null, kind: TaskKind.fee),
        about('DBMS', kind: null),
      ]);
      expect(labels.deadlines.map((d) => d.due), [on(8), on(9, 1025), on(10)]);
    });

    test('a label without a kind pairs only with a deadline without one', () {
      final expected = parseLabels(
        '{"subjects": [], "deadlines": [{"due": "2027-01-08"}]}',
      ).deadlines;
      final none = deadline('a', on(8), topic: about(null, kind: null));
      final some = deadline('b', on(8), topic: about(null));
      expect(counts(score([none], expected)), [1, 0, 0, 0, 0, 0]);
      expect(counts(score([some], expected)), [0, 1, 1, 0, 0, 0]);
    });

    void rejects(String name, String json, String where) {
      test('rejects $name and names it', () {
        expect(
          () => parseLabels(json),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(where),
            ),
          ),
        );
      });
    }

    String withDeadline(String entry) =>
        '{"subjects": [], "deadlines": '
        '[{"kind": "fee", "due": "2027-01-08"}, $entry]}';

    rejects(
      'an unknown key at the top',
      '{"subjects": [], "deadlines": [], "deadline": []}',
      'labels: unknown key "deadline"',
    );
    rejects(
      'an unknown key in a subject',
      '{"subjects": [{"name": "OS", "aliases": [], "alias": []}], '
          '"deadlines": []}',
      'subjects[0]: unknown key "alias"',
    );
    rejects(
      'an unknown key in a deadline',
      withDeadline('{"kind": "fee", "due": "2027-01-08", "tiem": "17:00"}'),
      'deadlines[1]: unknown key "tiem"',
    );
    rejects('text that is not JSON', 'nope', 'labels');
    rejects('a list at the top', '[]', 'labels');
    rejects('missing subjects', '{"deadlines": []}', 'subjects');
    rejects('missing deadlines', '{"subjects": []}', 'deadlines');
    rejects(
      'a subject that is not an object',
      '{"subjects": ["DBMS"], "deadlines": []}',
      'subjects[0]',
    );
    rejects(
      'a subject without a name',
      '{"subjects": [{"aliases": []}], "deadlines": []}',
      'subjects[0].name',
    );
    rejects(
      'an alias that is not text',
      '{"subjects": [{"name": "OS", "aliases": [1]}], "deadlines": []}',
      'subjects[0].aliases',
    );
    rejects(
      'a deadline that is not an object',
      withDeadline('3'),
      'deadlines[1]',
    );
    rejects(
      'a subject that is not listed',
      withDeadline('{"subject": "OS", "due": "2027-01-08"}'),
      'deadlines[1].subject',
    );
    rejects(
      'an unknown kind',
      withDeadline('{"kind": "homework", "due": "2027-01-08"}'),
      'deadlines[1].kind',
    );
    rejects(
      'a number written as text',
      withDeadline('{"kind": "fee", "number": "2", "due": "2027-01-08"}'),
      'deadlines[1].number',
    );
    rejects(
      'a subject that is not text',
      withDeadline('{"kind": "fee", "subject": 2, "due": "2027-01-08"}'),
      'deadlines[1].subject',
    );
    rejects(
      'a missing date',
      withDeadline('{"kind": "fee"}'),
      'deadlines[1].due',
    );
    for (final due in ['8/1/2027', '2027-02-30', '2027-13-01']) {
      rejects(
        'the date $due',
        withDeadline('{"kind": "fee", "due": "$due"}'),
        'deadlines[1].due',
      );
    }
    for (final time in ['5pm', '24:00', '17:60']) {
      rejects(
        'the time $time',
        withDeadline('{"kind": "fee", "due": "2027-01-08", "time": "$time"}'),
        'deadlines[1].time',
      );
    }
  });
}
