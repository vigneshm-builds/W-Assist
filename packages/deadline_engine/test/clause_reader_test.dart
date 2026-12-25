import 'dart:io';

import 'package:deadline_engine/src/clause.dart';
import 'package:deadline_engine/src/clause_reader.dart';
import 'package:deadline_engine/src/lexicon.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

void main() {
  final lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());
  final reader = ClauseReader(lexicon, const [
    Subject(name: 'DBMS', aliases: ['database']),
    Subject(name: 'OS', aliases: ['operating systems']),
    Subject(name: 'Information Technology', aliases: ['IT']),
  ]);
  // Monday.
  final sent = DateTime(2027, 1, 4, 18, 42);

  List<Clause> read(String text, {bool deleted = false}) => reader.read(
    ChatMessage(
      id: 'm',
      groupId: 'g',
      sender: 'Asha',
      text: text,
      sentAt: sent,
      source: MessageSource.export,
      edited: false,
      deleted: deleted,
    ),
  );
  Clause one(String text) => read(text).single;
  List<MessageClass> types(String text) => [for (final c in read(text)) c.type];

  DueDate jan(int day) =>
      DueDate(day: DateTime(2027, 1, day), minuteOfDay: null);

  Topic topic({
    String? subject,
    TaskKind? kind,
    int? number,
    String? unknown,
  }) => Topic(
    subject: subject,
    kind: kind,
    number: number,
    unknownSubject: unknown,
  );

  final dbmsAssignment = topic(subject: 'DBMS', kind: TaskKind.assignment);

  group('the table in the brief', () {
    test('a new deadline with a numbered assignment', () {
      final c = one('DBMS assignment 2 submit by Wednesday');
      expect(c.type, MessageClass.newDeadline);
      expect(
        c.topic,
        topic(subject: 'DBMS', kind: TaskKind.assignment, number: 2),
      );
      expect(c.date!.due, jan(6));
      expect(c.oldDate, isNull);
    });

    test('a Tanglish change', () {
      final c = one('DBMS assgn Friday ku maathitanga');
      expect(c.type, MessageClass.change);
      expect(c.topic, dbmsAssignment);
      expect(c.date!.due, jan(8));
    });

    test('old date and new date', () {
      final c = one('Wednesday one is now Friday');
      expect(c.type, MessageClass.change);
      expect(c.oldDate, jan(6));
      expect(c.date!.due, jan(8));
    });

    test('cancellations', () {
      for (final text in ['Quiz cancel aagiduchu', 'quiz illa']) {
        final c = one(text);
        expect(c.type, MessageClass.cancellation, reason: text);
        expect(c.topic, topic(kind: TaskKind.quiz), reason: text);
      }
    });

    test('questions', () {
      expect(types('Is it moved to Friday?'), [MessageClass.question]);
      expect(types('Friday ah?'), [MessageClass.question]);
    });

    test('no extension confirms', () {
      final c = one('No extension, Wednesday only');
      expect(c.type, MessageClass.confirmation);
      expect(c.date!.due, jan(6));
      expect(types('extension illa'), [MessageClass.confirmation]);
    });

    test('hearsay', () {
      expect(types('I think they may postpone'), [MessageClass.hearsay]);
    });

    test('hearsay that calls its day wrong says so', () {
      expect(one('DBMS assignment 2 due 8 Jan is fake').disownsDay, isTrue);
      expect(one('I heard DBMS quiz is on 8 Jan').disownsDay, isFalse);
      expect(one('DBMS quiz is on 8 Jan').disownsDay, isFalse);
    });

    test('postponed with no date', () {
      final c = one('OS record postponed, date later');
      expect(c.type, MessageClass.postponedNoDate);
      expect(c.topic, topic(subject: 'OS', kind: TaskKind.record));
    });

    test('extended by days', () {
      final c = one('DBMS assignment extended by 2 days');
      expect(c.type, MessageClass.change);
      expect(c.extendByDays, 2);
      expect(c.date, isNull);
      expect(c.topic, dbmsAssignment);
    });

    test('a tag question is still a deadline', () {
      const text = 'DBMS assignment due Friday, ok?';
      final c = one(text);
      expect(c.type, MessageClass.newDeadline);
      expect(c.date!.due, jan(8));
      expect(c.text, text);
    });

    test('illa after a move to a day refuses the move', () {
      for (final day in ['Friday', '8 Jan', '8/1']) {
        final c = one('DBMS assignment 2 extended to $day illa');
        expect(c.type, MessageClass.confirmation, reason: day);
        expect(c.date!.due, jan(8), reason: day);
      }
      final moved = one('DBMS assignment 2 extended to 8 Jan illa 9 Jan');
      expect(moved.type, MessageClass.change);
      expect(moved.date!.due, jan(9));
    });

    test('plain illa cancels nothing', () {
      expect(read('naan pannala illa'), isEmpty);
    });

    test('two lines are two deadlines', () {
      final clauses = read('DBMS A2 - Friday\nOS record - Thursday');
      expect(clauses.map((c) => c.type), [
        MessageClass.newDeadline,
        MessageClass.newDeadline,
      ]);
      expect(
        clauses.first.topic,
        topic(subject: 'DBMS', kind: TaskKind.assignment, number: 2),
      );
      expect(clauses.first.date!.due, jan(8));
      expect(clauses.last.topic, topic(subject: 'OS', kind: TaskKind.record));
      expect(clauses.last.date!.due, jan(7));
    });

    test('a question then a deadline that takes its topic', () {
      final clauses = read('Anyone finished DBMS assignment? Submit by Friday');
      expect(clauses.map((c) => c.type), [
        MessageClass.question,
        MessageClass.newDeadline,
      ]);
      expect(clauses.last.topic, dbmsAssignment);
      expect(clauses.last.date!.due, jan(8));
      expect(clauses.last.text, 'Submit by Friday');
    });

    test('an unknown subject', () {
      final c = one('DSA assignment moved to Friday');
      expect(c.type, MessageClass.change);
      expect(c.topic, topic(kind: TaskKind.assignment, unknown: 'DSA'));
    });

    test('a date alone is nothing', () {
      expect(read('See you Friday'), isEmpty);
    });
  });

  test('"not cancelled" confirms instead of cancelling', () {
    for (final text in [
      'quiz is not cancelled',
      'quiz not canceled',
      'quiz cancelled illa',
      'quiz not postponed',
      'quiz date not changed',
    ]) {
      expect(types(text), [MessageClass.confirmation], reason: text);
    }
  });

  test('a refused extension never changes a date', () {
    for (final text in [
      'quiz will not be extended, submit by Friday',
      'record not extended, Friday only',
      'record will not be extended by 2 days',
      "record won't be extended, submit Friday",
      'record won\u2019t be postponed, submit Friday',
      'record wont be changed, submit Friday',
      'submit DBMS assignment by Friday, no more extension',
      'submit record by Friday, no further extensions',
      'no extensions, record Friday',
    ]) {
      final clauses = read(text);
      expect(
        clauses.map((c) => c.type),
        contains(MessageClass.confirmation),
        reason: text,
      );
      expect(
        clauses.map((c) => c.type),
        isNot(contains(MessageClass.change)),
        reason: text,
      );
      expect(clauses.map((c) => c.extendByDays).nonNulls, isEmpty);
    }
  });

  group('questions and hearsay', () {
    test('"when" asks only at the start', () {
      expect(types('When is the DBMS quiz'), [MessageClass.question]);
      expect(types('Submit the record by Friday when you come'), [
        MessageClass.newDeadline,
      ]);
    });

    test('every closing tag is removed before the question check', () {
      for (final tag in ['ok?', 'okay?', 'ok va?', 'Right?']) {
        expect(types('DBMS record due Friday, $tag'), [
          MessageClass.newDeadline,
        ], reason: tag);
        expect(types('DBMS record due Friday. $tag'), [
          MessageClass.newDeadline,
        ], reason: tag);
      }
    });

    test('hearsay covers its part and every later one', () {
      expect(types('I think, quiz moved to friday'), [MessageClass.hearsay]);
    });
  });

  group('dates', () {
    test("a cancellation's date is the old date", () {
      final c = one('quiz on friday cancelled');
      expect(c.type, MessageClass.cancellation);
      expect(c.oldDate, jan(8));
      expect(c.date, isNull);
    });

    test('a change takes the date after "to"', () {
      final c = one('quiz moved to Friday from Wednesday');
      expect(c.date!.due, jan(8));
      expect(c.oldDate, jan(6));
    });

    test('a change takes the date after "is now"', () {
      final c = one('quiz on Wednesday is now Friday');
      expect(c.date!.due, jan(8));
      expect(c.oldDate, jan(6));
    });

    test('a change without markers takes the last date', () {
      expect(one('quiz Wednesday moved Friday').date!.due, jan(8));
    });

    test('a new deadline takes the first date', () {
      expect(one('record submit Thursday or Friday').date!.due, jan(7));
    });

    test('a change word with no new date', () {
      final c = one('Friday one is postponed');
      expect(c.type, MessageClass.postponedNoDate);
      expect(c.oldDate, jan(8));
      expect(c.date, isNull);
      expect(read('the syllabus changed'), isEmpty);
    });

    test('postponed to a date is a change', () {
      final c = one('quiz postponed to Friday');
      expect(c.type, MessageClass.change);
      expect(c.date!.due, jan(8));
    });
  });

  group('splitting', () {
    test('at commas and "and" when every part is complete', () {
      for (final text in [
        'DBMS A2 friday, OS record thursday',
        'DBMS A2 friday and OS record thursday',
        'DBMS A2 friday, OS record thursday, ok?',
      ]) {
        final clauses = read(text);
        expect(clauses.map((c) => c.topic.subject), [
          'DBMS',
          'OS',
        ], reason: text);
        expect(clauses.map((c) => c.date!.due), [jan(8), jan(7)], reason: text);
      }
    });

    test('not when what follows cannot stand alone', () {
      expect(one('record submit by Friday, 5 pm').date!.due.day.day, 8);
      expect(one('submit the record and get it signed Friday'), isNotNull);
    });

    test('not after "no." before a number', () {
      expect(one('DBMS assignment no. 2 due Friday').topic.number, 2);
    });

    test('not after "p.m." inside a sentence', () {
      final c = one('record submit by 5 p.m. on Friday');
      expect(c.date!.due.day, DateTime(2027, 1, 8));
    });

    test('after an abbreviation a new statement is still cut off', () {
      for (final text in [
        'dbms quiz 8 jan. os record due 7 jan',
        'dbms quiz friday 5 p.m. os record due thursday',
      ]) {
        expect(read(text).map((c) => c.topic.subject), [
          'DBMS',
          'OS',
        ], reason: text);
      }
    });

    test('"Jan. 8" and "5 p.m. tomorrow" stay whole', () {
      expect(one('record due Jan. 8').date!.due, jan(8));
      expect(one('record submit by 5 p.m. tomorrow').date!.due.day.day, 5);
    });

    test('a list number or emoji keeps the topic', () {
      for (final filler in ['1. ', '\u{1F447}\n']) {
        final c = one('DBMS assignment 2\n${filler}Submit by Friday');
        expect(c.topic.subject, 'DBMS', reason: filler);
        expect(c.topic.number, 2, reason: filler);
      }
      expect(one('DBMS quiz\n8/1').date!.due, jan(8));
    });

    test('a topic carries only to the next clause', () {
      expect(types('DBMS assignment is tough. Thanks all. See you Friday'), []);
      expect(
        one('DBMS assignment 2\nsubmit by Friday').topic,
        topic(subject: 'DBMS', kind: TaskKind.assignment, number: 2),
      );
    });

    test('"subject - date" is a deadline', () {
      final c = one('OS - 7/1');
      expect(c.type, MessageClass.newDeadline);
      expect(c.topic, topic(subject: 'OS'));
      expect(c.date!.due, jan(7));
    });
  });

  group('numbers', () {
    int? number(String text) => one(text).topic.number;

    test('the ways of writing one', () {
      for (final text in [
        'assignment 2 due Friday',
        'assignment-2 due Friday',
        'assignment no 2 due Friday',
        'assignment #2 due Friday',
        'A2 due Friday',
        'assignment ii due Friday',
      ]) {
        expect(number(text), 2, reason: text);
      }
      expect(number('assignment III due Friday'), 3);
    });

    test('never taken from a date, time or count', () {
      for (final text in [
        'assignment 9/1',
        'assignment 9 jan',
        'quiz 10 am Friday',
        'quiz 2 pm moved to Friday',
        'quiz 20 marks Friday',
        'assignment 2 days extended',
      ]) {
        expect(number(text), isNull, reason: text);
      }
    });

    test('A4 paper and A1 batch are not assignments', () {
      expect(number('assignment 2 on A4 sheet due Friday'), 2);
      expect(one('record in A4 sheet due Friday').topic.number, isNull);
      expect(one('A1 batch record due Friday').topic.number, isNull);
    });
  });

  group('subjects', () {
    test('by name or alias in any case', () {
      expect(one('dbms quiz friday').topic.subject, 'DBMS');
      expect(one('Database quiz friday').topic.subject, 'DBMS');
      expect(one('Operating Systems quiz friday').topic.subject, 'OS');
    });

    test('a common English word only in capitals', () {
      expect(one('IT quiz friday').topic.subject, 'Information Technology');
      expect(one('it quiz is friday').topic.subject, isNull);
    });

    test('unknown subject on a new deadline', () {
      expect(one('CN record due Friday').topic.unknownSubject, 'CN');
      expect(one('DSA A2 due Friday').topic.unknownSubject, 'DSA');
      expect(one('DSA moved to Friday').topic.unknownSubject, 'DSA');
    });

    test('some capital words are not subjects', () {
      for (final word in [
        'PDF',
        'HOD',
        'CR',
        'OK',
        'NOTE',
        'IMP',
        'FYI',
        'PPT',
        'SUBMIT',
        'MODEL',
      ]) {
        final c = one('$word assignment due Friday');
        expect(c.topic.unknownSubject, isNull, reason: word);
      }
    });
  });

  /// Each clause as one line: class, subject, kind, number, date, old date.
  List<String> brief(String text) => [
    for (final c in read(text))
      [
        c.type.name,
        c.topic.subject ?? c.topic.unknownSubject ?? '-',
        c.topic.kind?.name ?? '-',
        c.topic.number ?? '-',
        c.date?.due.day.day ?? '-',
        c.oldDate?.day.day ?? '-',
      ].join(' '),
  ];

  void table(String name, Map<String, List<String>> rows) {
    group(name, () {
      for (final MapEntry(key: text, value: expected) in rows.entries) {
        test(text.replaceAll('\n', ' / '), () {
          expect(brief(text), expected);
        });
      }
    });
  }

  table('parts of one sentence', {
    'quiz cancelled, assignment due friday': [
      'cancellation - quiz - - -',
      'newDeadline - assignment - 8 -',
    ],
    'DBMS and OS assignment friday': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline OS assignment - 8 -',
    ],
    'Submit DBMS assignment 2 and record 3 by friday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline DBMS record 3 8 -',
    ],
    'DBMS A2 friday, OS record thursday, lab fee soon': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline OS record - 7 -',
    ],
    'DBMS A2 friday, anyone done?': [
      'newDeadline DBMS assignment 2 8 -',
      'question DBMS assignment 2 - -',
    ],
    'DBMS assignment, submit by friday': ['newDeadline DBMS assignment - 8 -'],
    'Is DBMS quiz on friday, or monday?': ['question DBMS quiz - 8 -'],
    'quiz not cancelled, moved to Friday': [
      'confirmation - quiz - - -',
      'change - quiz - 8 -',
    ],
    'DBMS quiz friday; OS record thursday': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 7 -',
    ],
    'quiz cancelled but record due friday': [
      'cancellation - quiz - - -',
      'newDeadline - record - 8 -',
    ],
    'assignment due friday, DBMS': ['newDeadline DBMS assignment - 8 -'],
    'Friday, DBMS quiz': ['newDeadline DBMS quiz - 8 -'],
    'DBMS, assignment due friday': ['newDeadline DBMS assignment - 8 -'],
    'Not friday, quiz moved to monday': ['change - quiz - 11 8'],
  });

  table('classes are not tasks', {
    'OS class moved to Friday': [],
    'class cancelled tomorrow': [],
    'DBMS lab postponed': [],
    'OS lab record moved to Friday': ['change OS record - 8 -'],
  });

  table('refusals', {
    'extension not possible': ['confirmation - - - - -'],
    'no chance of extension': ['confirmation - - - - -'],
    'extension kidaiyathu': ['confirmation - - - - -'],
    'extension kedaiyathu': ['confirmation - - - - -'],
    'postpone panna mudiyathu': ['confirmation - - - - -'],
    'deadline is not going to be extended': ['confirmation - - - - -'],
    'assignment no 2 moved to Friday': ['change - assignment 2 8 -'],
  });

  table('cancelling', {
    'assignment 2 illa': ['cancellation - assignment 2 - -'],
    'quiz friday illa': ['cancellation - quiz - - 8'],
    'naan pannala illa': [],
    'no quiz tomorrow': ['cancellation - quiz - - 5'],
    'DBMS test postpone pannitanga': ['postponedNoDate DBMS quiz - - -'],
    'quiz cancel pannitanga': ['cancellation - quiz - - -'],
    'quiz cancel pannitaanga': ['cancellation - quiz - - -'],
    'quiz cancel panniyachu': ['cancellation - quiz - - -'],
    'quiz cancel aayiduchu': ['cancellation - quiz - - -'],
    'quiz cancel aachu': ['cancellation - quiz - - -'],
    'quiz shift aagiduchu friday ku': ['change - quiz - 8 -'],
    'quiz cancel': ['cancellation - quiz - - -'],
    'they may cancel the quiz': ['hearsay - quiz - - -'],
  });

  table('a date directly before the topic is the old one', {
    'Friday quiz postponed': ['postponedNoDate - quiz - - 8'],
    'Friday DSA quiz postponed': ['postponedNoDate DSA quiz - - 8'],
    'DBMS assgn Friday ku maathitanga': ['change DBMS assignment - 8 -'],
    'quiz moved to Friday': ['change - quiz - 8 -'],
  });

  table('subject lines', {
    'DBMS - Friday': ['newDeadline DBMS - - 8 -'],
    'DBMS: Friday': ['newDeadline DBMS - - 8 -'],
    'DSA - Friday': ['newDeadline DSA - - 8 -'],
    'HOD: Friday': [],
    'DBMS:\nassignment friday': ['newDeadline DBMS assignment - 8 -'],
    'DBMS:\nassignment friday\nrecord thursday': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline DBMS record - 7 -',
    ],
    'DSA:\nrecord friday': ['newDeadline DSA record - 8 -'],
  });

  table('carrying a topic', {
    'DBMS quiz friday. See you Monday': ['newDeadline DBMS quiz - 8 -'],
  });

  table('a full stop with no space', {
    'Quiz done.Record due friday': ['newDeadline - record - 8 -'],
    'DBMS quiz friday.Submit record monday': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline - record - 4 -',
    ],
    'fill https://forms.gle/abc by friday, form closes': [
      'newDeadline - form - 8 -',
    ],
    'submit record.pdf by friday': ['newDeadline - record - 8 -'],
  });

  table('unknown subjects', {
    'DSA is moved to Friday': ['change DSA - - 8 -'],
    'DSA has been postponed': ['postponedNoDate DSA - - - -'],
    'DSA CANCELLED': ['cancellation DSA - - - -'],
    'FINAL record due friday': ['newDeadline - record - 8 -'],
    'MINI project due friday': ['newDeadline - project - 8 -'],
    'URGENT assignment due friday': ['newDeadline - assignment - 8 -'],
  });

  table('only a bare topic borrows a cancellation or change', {
    'DBMS record done, quiz cancelled': ['cancellation DBMS quiz - - -'],
    'DBMS and OS quiz cancelled': [
      'cancellation DBMS quiz - - -',
      'cancellation OS quiz - - -',
    ],
    'Submit completed DBMS assignment and OS record by friday': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline OS record - 8 -',
    ],
  });

  table('a "no" elsewhere in the sentence refuses nothing', {
    'quiz moved to friday, no problem': ['change - quiz - 8 -'],
    'DBMS assignment moved to friday, no submission today': [
      'change DBMS assignment - 8 -',
    ],
    'quiz cancelled, no class tomorrow': ['cancellation - quiz - - 5'],
  });

  table('a later subject shares the kind before it', {
    'DBMS quiz friday and OS monday': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS quiz - 4 -',
    ],
    'DBMS quiz friday, OS class monday': ['newDeadline DBMS quiz - 8 -'],
    'Friday IT quiz postponed': [
      'postponedNoDate Information Technology quiz - - 8',
    ],
  });

  table('full stops that do not end a sentence', {
    'record submit by 10 a.m. on friday': ['newDeadline - record - 8 -'],
    'bring any file e.g. record on friday': ['newDeadline - record - 8 -'],
  });

  table('questions change nothing', {
    'Is DBMS quiz moved to friday and OS quiz cancelled?': [
      'question DBMS quiz - 8 -',
      'question OS quiz - - -',
    ],
    'DBMS quiz moved to friday, OS quiz cancelled?': [
      'question DBMS quiz - 8 -',
      'question OS quiz - - -',
    ],
    'Is DBMS quiz friday, OS record monday?': [
      'question DBMS quiz - 8 -',
      'question OS record - 4 -',
    ],
    'I think DBMS A2 friday, OS record thursday': [
      'hearsay DBMS assignment 2 8 -',
      'hearsay OS record - 7 -',
    ],
    'DBMS A2 friday, anyone done?': [
      'newDeadline DBMS assignment 2 8 -',
      'question DBMS assignment 2 - -',
    ],
    'OS record thursday, I think DBMS A2 friday': [
      'newDeadline OS record - 7 -',
      'hearsay DBMS assignment 2 8 -',
    ],
  });

  table('number lists', {
    'DBMS assignment 2 and 3 by friday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline DBMS assignment 3 8 -',
    ],
    'DBMS assignments 2, 3 by friday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline DBMS assignment 3 8 -',
    ],
    'DBMS assignment 2 and 3 moved to friday': [
      'change DBMS assignment 2 8 -',
      'change DBMS assignment 3 8 -',
    ],
    'DBMS assignment 2 and 9/1': ['newDeadline DBMS assignment 2 9 -'],
    'DBMS assignment 2, 5 pm friday': ['newDeadline DBMS assignment 2 8 -'],
  });

  test('a listed number is not read as a time', () {
    for (final c in read('DBMS assignment 2 and 3 by friday')) {
      expect(c.date!.due, jan(8));
    }
  });

  table('also and too', {
    'Submit DBMS record friday, OS also': [
      'newDeadline DBMS record - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'Submit DBMS record friday, OS too': [
      'newDeadline DBMS record - 8 -',
      'newDeadline OS record - 8 -',
    ],
  });

  table('"not" with a date refuses nothing', {
    'quiz is not on thursday it is moved to friday': ['change - quiz - 8 7'],
  });

  table('"no" and a kind', {
    'no record book available': [],
    'no quiz': ['cancellation - quiz - - -'],
    'no quiz on friday': ['cancellation - quiz - - 8'],
  });

  table('two dates around a topic', {
    'Friday quiz moved to Monday': ['change - quiz - 11 8'],
    'quiz moved to Monday': ['change - quiz - 4 -'],
  });

  table('words of its own', {
    'DBMS assignment is hard, OS quiz friday': ['newDeadline OS quiz - 8 -'],
    'DBMS final assignment and OS record friday': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline OS record - 8 -',
    ],
  });

  table('questions without a question mark', {
    'is the DBMS quiz moved to friday': ['question DBMS quiz - 8 -'],
    'will the quiz be postponed to friday': ['question - quiz - 8 -'],
    'Did sir extend DBMS assignment to monday': [
      'question DBMS assignment - 4 -',
    ],
    'Is DBMS quiz cancelled': ['question DBMS quiz - - -'],
    'Is DBMS assignment due friday': ['question DBMS assignment - 8 -'],
    'guys is DBMS quiz friday': ['question DBMS quiz - 8 -'],
    'hi, is the quiz moved to friday': ['question - quiz - 8 -'],
    'why is DBMS quiz moved to friday': ['question DBMS quiz - 8 -'],
    'DBMS quiz postponed to friday or not': ['question DBMS quiz - 8 -'],
    'Do we have DBMS quiz friday': ['question DBMS quiz - 8 -'],
    'any quiz tomorrow': ['question - quiz - 5 -'],
  });

  table('requests to the teacher', {
    'Can you extend the DBMS assignment to friday': [
      'question DBMS assignment - 8 -',
    ],
    'Please extend the DBMS assignment to friday sir': [
      'question DBMS assignment - 8 -',
    ],
    'Lets ask sir to extend DBMS assignment to friday': [
      'question DBMS assignment - 8 -',
    ],
    'Sir please postpone the quiz to friday': ['question - quiz - 8 -'],
    'Sir postpone DBMS quiz to friday': ['question DBMS quiz - 8 -'],
    'We need extension for DBMS assignment till friday': [
      'question DBMS assignment - 8 -',
    ],
    'Please extend DBMS assignment sir, OS record due friday': [
      'question DBMS assignment - - -',
      'newDeadline OS record - 8 -',
    ],
    'sir agreed to extend DBMS assignment to friday': [
      'change DBMS assignment - 8 -',
    ],
    'DBMS assignment extend pannitanga friday ku': [
      'change DBMS assignment - 8 -',
    ],
    'if DBMS quiz is postponed to friday i will tell': [
      'hearsay DBMS quiz - 8 -',
    ],
  });

  table('statements that only look like questions', {
    'Do submit DBMS A2 by friday': ['newDeadline DBMS assignment 2 8 -'],
    'Any doubts ask me, DBMS record due friday': [
      'newDeadline DBMS record - 8 -',
    ],
    'Please submit DBMS A2 by friday': ['newDeadline DBMS assignment 2 8 -'],
    'All submit DBMS record by friday': ['newDeadline DBMS record - 8 -'],
    'Everyone submit DBMS record by friday': ['newDeadline DBMS record - 8 -'],
    'Should submit DBMS record by friday': ['newDeadline DBMS record - 8 -'],
    'Have to submit DBMS record by friday': ['newDeadline DBMS record - 8 -'],
    'Will conduct DBMS quiz on friday': ['newDeadline DBMS quiz - 8 -'],
    'DBMS quiz\nis moved to friday': ['change DBMS quiz - 8 -'],
    'DBMS quiz, has been moved to friday': ['change DBMS quiz - 8 -'],
    'Who all have not submitted DBMS record, submit by friday': [
      'newDeadline DBMS record - 8 -',
    ],
    'DBMS quiz is postponed to friday, if any doubts ask': [
      'change DBMS quiz - 8 -',
    ],
  });

  test('a subject spelt like a question word opens no question', () {
    final own = ClauseReader(lexicon, const [Subject(name: 'IS', aliases: [])]);
    final clause = own
        .read(
          ChatMessage(
            id: 'm',
            groupId: 'g',
            sender: 'Asha',
            text: 'IS quiz friday',
            sentAt: sent,
            source: MessageSource.export,
            edited: false,
            deleted: false,
          ),
        )
        .single;
    expect(clause.type, MessageClass.newDeadline);
    expect(clause.topic.subject, 'IS');
  });

  table('refusals in any wording', {
    for (final text in [
      "DBMS assignment can't be extended beyond friday",
      'DBMS assignment can\u2019t be extended beyond friday',
      'DBMS assignment cant be extended beyond friday',
      'DBMS assignment cannot be extended beyond friday',
      "Sir didn't extend the DBMS assignment, friday is final",
      'DBMS assignment extension till friday not possible',
      'DBMS assignment extension kidaikathu, friday submit pannunga',
    ])
      text: ['confirmation DBMS assignment - 8 -'],
    for (final text in [
      "quiz isn't cancelled",
      "quiz hasn't been cancelled",
      'quiz never got cancelled',
      'quiz cancel aagala',
      'quiz cancel pannala',
      'quiz cancel panna maatanga',
      'no change in quiz',
      'quiz extension request rejected',
    ])
      text: ['confirmation - quiz - - -'],
    'Sir refused to extend DBMS assignment, submit by friday': [
      'confirmation DBMS assignment - - -',
      'newDeadline DBMS assignment - 8 -',
    ],
    'DBMS assignment date not changed, friday': [
      'confirmation DBMS assignment - 8 -',
    ],
  });

  table('a negation about something else refuses nothing', {
    'Dont forget DBMS quiz moved to friday': ['change DBMS quiz - 8 -'],
    "Those who haven't submitted DBMS assignment deadline extended to friday": [
      'change DBMS assignment - 8 -',
    ],
    'DBMS quiz is postponed not cancelled': ['postponedNoDate DBMS quiz - - -'],
    'DBMS quiz not cancelled only moved to friday': ['change DBMS quiz - 8 -'],
    'DBMS quiz postponed, new date not announced yet': [
      'postponedNoDate DBMS quiz - - -',
    ],
    'DBMS quiz moved to friday not thursday': ['change DBMS quiz - 8 7'],
  });

  table('the day a task is leaving is the old one', {
    'DBMS quiz on friday is postponed': ['postponedNoDate DBMS quiz - - 8'],
    'quiz scheduled tomorrow is postponed': ['postponedNoDate - quiz - - 5'],
    "Friday's quiz moved to monday": ['change - quiz - 11 8'],
    'Friday\u2019s quiz moved to monday': ['change - quiz - 11 8'],
    'The DBMS quiz on friday is moved to monday': ['change DBMS quiz - 11 8'],
    'DBMS quiz on friday is cancelled': ['cancellation DBMS quiz - - 8'],
    'DBMS quiz thursday friday ku maathitanga': ['change DBMS quiz - 8 7'],
    'Sir postponed friday quiz to monday': ['change - quiz - 11 8'],
    'DBMS quiz is friday changed from thursday': ['change DBMS quiz - 8 7'],
  });

  table('topic lines', {
    'DBMS\nAssignment 2\nDue friday': ['newDeadline DBMS assignment 2 8 -'],
    'Subject: DBMS\nTask: assignment 2\nDue date: 8/1/2027': [
      'newDeadline DBMS assignment 2 8 -',
    ],
    'DBMS assignment\nOS record\nCN quiz\nall due friday': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline OS record - 8 -',
      'newDeadline CN quiz - 8 -',
    ],
    'Assignment 2\nDBMS\nDue friday': ['newDeadline DBMS assignment 2 8 -'],
    'DBMS quiz\n8/1\nOS record\n9/1': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 9 -',
    ],
    'DBMS:\nassignment 1\nfriday\nassignment 2\nsaturday': [
      'newDeadline DBMS assignment 1 8 -',
      'newDeadline DBMS assignment 2 9 -',
    ],
  });

  table('a date line carries down', {
    'Friday:\nDBMS quiz\nOS record submission': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'Friday:\n1. DBMS quiz\n2. OS record\nSaturday:\n1. CN quiz': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
      'newDeadline CN quiz - 9 -',
    ],
    'Due friday:\nDBMS A2\nOS record is tough': [
      'newDeadline DBMS assignment 2 8 -',
    ],
    'Friday:\nDBMS quiz\nOS record thursday\nCN quiz': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 7 -',
    ],
    'Friday:\nDBMS quiz cancelled': ['cancellation DBMS quiz - - -'],
  });

  table('one date for several tasks', {
    'Tomorrow DBMS quiz and OS record submission': [
      'newDeadline DBMS quiz - 5 -',
      'newDeadline OS record - 5 -',
    ],
    'Tomorrow: DBMS quiz, OS record': [
      'newDeadline DBMS quiz - 5 -',
      'newDeadline OS record - 5 -',
    ],
    'Tomorrow is the last date for DBMS assignment and OS record': [
      'newDeadline DBMS assignment - 5 -',
      'newDeadline OS record - 5 -',
    ],
    'Submit DBMS assignment by friday and OS record': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'OS record & DBMS assignment due friday': [
      'newDeadline OS record - 8 -',
      'newDeadline DBMS assignment - 8 -',
    ],
    'OS record + DBMS assignment due friday': [
      'newDeadline OS record - 8 -',
      'newDeadline DBMS assignment - 8 -',
    ],
    'DBMS A2 & A3 due friday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline DBMS assignment 3 8 -',
    ],
    'Record of OS and DBMS due friday': [
      'newDeadline OS record - 8 -',
      'newDeadline DBMS record - 8 -',
    ],
    'DBMS quiz moved to friday and OS record': ['change DBMS quiz - 8 -'],
    'DBMS quiz friday cancelled and OS record': [
      'cancellation DBMS quiz - - 8',
    ],
    'DBMS quiz friday, OS record done': ['newDeadline DBMS quiz - 8 -'],
    'DBMS A2 friday OS record thursday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline OS record - 7 -',
    ],
    'DBMS A2 friday CN record thursday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline CN record - 7 -',
    ],
  });

  table('a remark after a complete statement', {
    'DBMS quiz tomorrow, might be tough': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS record submit friday, sir might check': [
      'newDeadline DBMS record - 8 -',
      'hearsay DBMS record - - -',
    ],
    'DBMS assignment due friday, i think all know': [
      'newDeadline DBMS assignment - 8 -',
      'hearsay DBMS assignment - - -',
    ],
    'DBMS quiz tomorrow, might be tough, OS record thursday': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
      'newDeadline OS record - 7 -',
    ],
    for (final tag in ['got it?', 'understood?', 'clear?'])
      'DBMS assignment due friday, $tag': ['newDeadline DBMS assignment - 8 -'],
    'DBMS assignment due friday, everyone finished?': [
      'newDeadline DBMS assignment - 8 -',
      'question DBMS assignment - - -',
    ],
    'DBMS assignment due friday, all done?': [
      'newDeadline DBMS assignment - 8 -',
      'question DBMS assignment - - -',
    ],
  });

  table('a closing hedge covers what it closes', {
    for (final hedge in [
      ', i think',
      ', not sure',
      ' but not sure',
      ', it seems',
      ' it seems',
      ', someone said',
      ' probably',
      ', rumour',
    ])
      'quiz moved to friday$hedge': ['hearsay - quiz - 8 -'],
  });

  table('a denied date is no deadline', {
    'DBMS quiz not on thursday, its on friday': ['newDeadline DBMS quiz - 8 -'],
    'DBMS assignment not thursday but friday': [
      'newDeadline DBMS assignment - 8 -',
    ],
    'DBMS quiz not on friday': [],
  });

  table('"no", a subject and a kind', {
    'No DBMS quiz tomorrow': ['cancellation DBMS quiz - - 5'],
    'Tomorrow no DBMS quiz': ['cancellation DBMS quiz - - 5'],
    'No IT quiz tomorrow': ['cancellation Information Technology quiz - - 5'],
    'No CN quiz tomorrow': ['cancellation CN quiz - - 5'],
    'No clear DBMS quiz tomorrow': ['newDeadline DBMS quiz - 5 -'],
    'No quiz tomorrow, its on friday': ['change - quiz - 8 5'],
  });

  table('a reason or a result is a part of its own', {
    'DBMS class cancelled so quiz on friday': ['newDeadline DBMS quiz - 8 -'],
    'Friday class cancelled so DBMS quiz moved to thursday': [
      'change DBMS quiz - 7 -',
    ],
    'DBMS quiz on friday because OS class cancelled': [
      'newDeadline DBMS quiz - 8 -',
    ],
    'DBMS quiz on friday since OS class cancelled': [
      'newDeadline DBMS quiz - 8 -',
    ],
    'No class tomorrow so DBMS quiz moved to friday': [
      'change DBMS quiz - 8 -',
    ],
    for (final it in ['it is', 'its', "it's", 'it\u2019s'])
      'DBMS quiz is not cancelled $it moved to friday': [
        'confirmation DBMS quiz - - -',
        'change DBMS quiz - 8 -',
      ],
    'DBMS quiz is not cancelled it is now friday': [
      'confirmation DBMS quiz - - -',
      'change DBMS quiz - 8 -',
    ],
    'IT is moved to friday': ['change Information Technology - - 8 -'],
    'DBMS quiz cancelled because sir is absent': [
      'cancellation DBMS quiz - - -',
    ],
  });

  table('a new date', {
    'DBMS quiz postponed. New date is friday': [
      'postponedNoDate DBMS quiz - - -',
      'change DBMS quiz - 8 -',
    ],
    'DBMS quiz friday is the new date': ['change DBMS quiz - 8 -'],
  });

  table('Tanglish endings', {
    'naalaiku DBMS quiz illa da': ['cancellation DBMS quiz - - 5'],
    'DBMS quiz illa guys': ['cancellation DBMS quiz - - -'],
    'DBMS quiz illa bro': ['cancellation DBMS quiz - - -'],
    'DBMS quiz illa naalaiku': ['cancellation DBMS quiz - - 5'],
    'DBMS quiz friday ku maathiyachu': ['change DBMS quiz - 8 -'],
    'quiz thalli pochu friday ku': ['change - quiz - 8 -'],
    'quiz thalli pochu': ['postponedNoDate - quiz - - -'],
  });

  table('found while probing', {
    'We wont have DBMS quiz tomorrow': ['cancellation DBMS quiz - - 5'],
    "There won't be any DBMS quiz tomorrow": ['cancellation DBMS quiz - - 5'],
    'No more DBMS quiz tomorrow': ['cancellation DBMS quiz - - 5'],
    'DBMS quiz is not there tomorrow': ['cancellation DBMS quiz - - 5'],
    "DBMS quiz won't happen tomorrow": ['cancellation DBMS quiz - - 5'],
    'No DBMS quiz since sir is on leave': ['cancellation DBMS quiz - - -'],
    'DBMS quiz friday illa saturday': ['change DBMS quiz - 9 8'],
    'DBMS quiz tomorrow is cancelled and will be held on friday': [
      'change DBMS quiz - 8 5',
    ],
    'OS quiz postponed, new date will be informed tomorrow': [
      'postponedNoDate OS quiz - - -',
    ],
    'OS quiz moved to friday. Not sure though': ['hearsay OS quiz - 8 -'],
    '@Ravi is DBMS quiz tomorrow': ['question DBMS quiz - 5 -'],
    'Sir is taking DBMS quiz on friday': ['newDeadline DBMS quiz - 8 -'],
    'DBMS/OS quiz friday': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS quiz - 8 -',
    ],
    'DBMS assignment (2 & 3) friday': [
      'newDeadline DBMS assignment 2 8 -',
      'newDeadline DBMS assignment 3 8 -',
    ],
    'DBMS assignment 1 friday and 2 saturday': [
      'newDeadline DBMS assignment 1 8 -',
      'newDeadline DBMS assignment 2 9 -',
    ],
    'Friday DBMS quiz saturday OS record': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 9 -',
    ],
    'Tomorrow 1st hour DBMS quiz and 2nd hour OS quiz': [
      'newDeadline DBMS quiz - 5 -',
      'newDeadline OS quiz - 5 -',
    ],
    'For tomorrow DBMS assignment 2 and OS record should be submitted': [
      'newDeadline DBMS assignment 2 5 -',
      'newDeadline OS record - 5 -',
    ],
    'Friday DBMS quiz, OS record and fees': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
      'newDeadline - fee - 8 -',
    ],
    'Friday holiday, DBMS quiz saturday': ['newDeadline DBMS quiz - 9 -'],
    'DBMS quiz friday unless it is postponed': [
      'newDeadline DBMS quiz - 8 -',
      'hearsay DBMS quiz - - -',
    ],
    'Sir not coming tomorrow DBMS quiz postponed to friday': [
      'change DBMS quiz - 8 5',
    ],
    'DBMS quiz not postponed but OS quiz moved to friday': [
      'confirmation DBMS quiz - - -',
      'change OS quiz - 8 -',
    ],
    'DBMS assignment 2 has been uploaded\nDue friday': [
      'newDeadline DBMS assignment 2 8 -',
    ],
    'DBMS\nOS\nrecords due friday': [
      'newDeadline DBMS record - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'No DBMS class tomorrow, OS quiz friday': ['newDeadline OS quiz - 8 -'],
    'Due to OS exam DBMS quiz moved to friday': ['change DBMS quiz - 8 -'],
    'Instead of OS quiz DBMS quiz on friday': ['newDeadline DBMS quiz - 8 -'],
    'C++ record due friday': ['newDeadline - record - 8 -'],
  });

  table('lacking something calls nothing off', {
    'I dont have OS record': [],
    'Bro i dont have DBMS assignment 2 questions': [],
    'DBMS assignment is not there in classroom': [],
    'No record, no entry to lab': [],
    'No record or observation accepted after friday': [
      'newDeadline - record - 8 -',
    ],
    'I dont have DBMS quiz tomorrow': ['newDeadline DBMS quiz - 5 -'],
  });

  table('a condition does not reach back', {
    'DBMS record due friday, will inform if any change': [
      'newDeadline DBMS record - 8 -',
      'hearsay DBMS record - - -',
    ],
    'DBMS quiz moved to friday, let me know if any changes': [
      'change DBMS quiz - 8 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz friday, please inform if any change': [
      'newDeadline DBMS quiz - 8 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz friday if any change i will tell': [
      'newDeadline DBMS quiz - 8 -',
      'hearsay DBMS quiz - - -',
    ],
    'Sir will extend DBMS assignment to friday if we ask': [
      'hearsay DBMS assignment - 8 -',
    ],
  });

  table('a doubt about something else', {
    'DBMS quiz tomorrow dont know anything': ['newDeadline DBMS quiz - 5 -'],
    'DBMS quiz on friday portions not confirmed yet': [
      'newDeadline DBMS quiz - 8 -',
    ],
    'DBMS quiz tomorrow enna panradhu': ['newDeadline DBMS quiz - 5 -'],
    'DBMS quiz moved to friday, not confirmed': ['hearsay DBMS quiz - 8 -'],
    'DBMS quiz moved to friday not confirmed yet': ['hearsay DBMS quiz - 8 -'],
  });

  table('a timetable names no tasks', {
    'Tomorrow\'s timetable:\nDBMS\nOS': [],
    'Friday:\nDBMS\nOS': [],
    'Friday:\nDBMS\nQuiz': ['newDeadline DBMS quiz - 8 -'],
  });

  table('what an earlier doubt covers', {
    'Have you all submitted OS record, last date is friday': [
      'question OS record - - -',
      'newDeadline OS record - 8 -',
    ],
    'I heard OS record got extended, last date is friday': [
      'hearsay OS record - - -',
      'hearsay OS record - 8 -',
    ],
    'I heard OS record got extended, submit by friday': [
      'hearsay OS record - - -',
      'hearsay OS record - 8 -',
    ],
    'Can you extend DBMS assignment to friday, OS record to saturday': [
      'question DBMS assignment - 8 -',
      'question OS record - 9 -',
    ],
    'Please postpone DBMS quiz to friday sir, OS quiz also': [
      'question DBMS quiz - 8 -',
      'question OS quiz - - -',
    ],
  });

  table('a change to something that is no task', {
    'Trip moved to friday': [],
    'DBMS record due thursday, trip moved to friday': [
      'newDeadline DBMS record - 7 -',
    ],
    'DBMS record due thursday. Trip is moved to friday': [
      'newDeadline DBMS record - 7 -',
    ],
    'DBMS quiz tomorrow room changed': ['newDeadline DBMS quiz - 5 -'],
    'OS quiz tomorrow, trip cancelled': ['newDeadline OS quiz - 5 -'],
    'DBMS assignment due friday otherwise marks cancelled': [
      'newDeadline DBMS assignment - 8 -',
    ],
    'Submit DBMS assignment by friday, else sir will cancel marks': [
      'newDeadline DBMS assignment - 8 -',
    ],
    'Though OS class is cancelled DBMS quiz is on friday': [
      'newDeadline DBMS quiz - 8 -',
    ],
    'Move to lab 2 for DBMS quiz tomorrow': ['newDeadline DBMS quiz - 5 -'],
    'As sir postponed DBMS quiz to friday': ['change DBMS quiz - 8 -'],
    'What a day, DBMS quiz tomorrow': ['newDeadline DBMS quiz - 5 -'],
    'DBMS quiz date changed to friday': ['change DBMS quiz - 8 -'],
  });

  table('an extension whose day comes first', {
    'DBMS assignment friday varaikum extend pannitaru': [
      'change DBMS assignment - 8 -',
    ],
    'DBMS assignment till friday extended': ['change DBMS assignment - 8 -'],
    'DBMS assignment upto friday extended': ['change DBMS assignment - 8 -'],
    'DBMS assignment friday extended': ['change DBMS assignment - 8 -'],
    'DBMS assignment due friday got extended': ['change DBMS assignment - 8 -'],
    'DBMS assignment till friday extended to monday': [
      'change DBMS assignment - 11 8',
    ],
    'DBMS assignment due friday extended by 2 days': [
      'change DBMS assignment - - 8',
    ],
    'DBMS quiz on friday postponed': ['postponedNoDate DBMS quiz - - 8'],
    'DBMS quiz moved from friday': [],
  });

  group('the same day at a new time', () {
    void at(String text, int day, int minute) => test(text, () {
      final c = one(text);
      expect(c.type, MessageClass.change);
      expect(
        c.date!.due,
        DueDate(day: DateTime(2027, 1, day), minuteOfDay: minute),
      );
    });
    at('DBMS quiz tomorrow changed to 2 pm', 5, 14 * 60);
    at('DBMS quiz tomorrow preponed to 9 am', 5, 9 * 60);
    at('DBMS quiz friday 10 am changed to 2 pm', 8, 14 * 60);
    at("Tomorrow's DBMS quiz postponed to 3 pm", 5, 15 * 60);
    at('DBMS quiz on friday moved to saturday 2 pm', 9, 14 * 60);
  });

  group('a time without a day', () {
    for (final (text, minute) in [
      ('DBMS quiz tomorrow 10 am, changed to 2 pm', 14 * 60),
      ('DBMS quiz tomorrow 10 am, changed from 10 am to 8 pm', 20 * 60),
    ]) {
      test(text, () {
        final clauses = read(text);
        expect(clauses.map((c) => c.type), [
          MessageClass.newDeadline,
          MessageClass.change,
        ]);
        expect(
          clauses.last.date!.due,
          DueDate(day: DateTime(2027, 1, 5), minuteOfDay: minute),
        );
      });
    }

    test('not when a class moves', () {
      expect(read('DBMS quiz tomorrow 10 am, class moved to 8 pm'), [
        isA<Clause>().having((c) => c.date!.due.day, 'day', jan(5).day),
      ]);
    });

    test('a time without a day belongs to the day before it', () {
      final clauses = read('DBMS quiz tomorrow 10 am, OS quiz 2 pm');
      expect(clauses.map((c) => c.topic.subject), ['DBMS', 'OS']);
      expect(clauses.map((c) => c.date!.due), [
        DueDate(day: DateTime(2027, 1, 5), minuteOfDay: 10 * 60),
        DueDate(day: DateTime(2027, 1, 5), minuteOfDay: 14 * 60),
      ]);
    });

    test('also when the time is still to come today', () {
      final clauses = read('Friday:\nDBMS quiz at 8 pm\nOS record submission');
      expect(clauses.map((c) => c.date!.due), [
        DueDate(day: DateTime(2027, 1, 8), minuteOfDay: 20 * 60),
        jan(8),
      ]);
    });
  });

  table('"no to" refuses', {
    'Sir said no to cancel DBMS quiz': ['confirmation DBMS quiz - - -'],
    'Sir said no to postpone DBMS quiz to friday': [
      'confirmation DBMS quiz - 8 -',
    ],
    'Sir said no to extending DBMS assignment to friday': [
      'confirmation DBMS assignment - 8 -',
    ],
    'Sir said no for postponing DBMS quiz': ['confirmation DBMS quiz - - -'],
    'No problem DBMS quiz moved to friday': ['change DBMS quiz - 8 -'],
  });

  table('a deadline after a question or a remark', {
    'Did you all submit OS record, tomorrow is last date': [
      'question OS record - - -',
      'newDeadline OS record - 5 -',
    ],
    'Have you submitted DBMS assignment, friday is the last date': [
      'question DBMS assignment - - -',
      'newDeadline DBMS assignment - 8 -',
    ],
    'Did everyone finish OS record, submission is tomorrow': [
      'question OS record - - -',
      'newDeadline OS record - 5 -',
    ],
    'Is everyone ready, OS record submission tomorrow': [
      'question - - - - -',
      'newDeadline OS record - 5 -',
    ],
    'Not sure about portions but DBMS quiz is tomorrow': [
      'hearsay - - - - -',
      'newDeadline DBMS quiz - 5 -',
    ],
    'When is DBMS quiz, friday or monday': ['question DBMS quiz - 8 -'],
    'Is DBMS quiz confirmed, friday right': ['question DBMS quiz - 8 -'],
    'Not sure, DBMS quiz is tomorrow': ['hearsay DBMS quiz - 5 -'],
    'I think, DBMS quiz is tomorrow': ['hearsay DBMS quiz - 5 -'],
    'Is it true, DBMS quiz moved to friday': [
      'question - - - - -',
      'question DBMS quiz - 8 -',
    ],
    'Did you all submit OS record, tomorrow is last date?': [
      'question OS record - 5 -',
    ],
  });

  table('orders to the class', {
    'Can you all please submit OS record by tomorrow': [
      'newDeadline OS record - 5 -',
    ],
    'Can everyone submit the DBMS assignment by friday': [
      'newDeadline DBMS assignment - 8 -',
    ],
    'Will you all submit OS record by friday': ['newDeadline OS record - 8 -'],
    'Could you guys kindly submit OS record by friday': [
      'newDeadline OS record - 8 -',
    ],
    'Can we submit OS record by friday': ['question OS record - 8 -'],
    'Can you extend OS record to friday': ['question OS record - 8 -'],
    'Can everyone submit OS record by friday?': ['question OS record - 8 -'],
  });

  table('Tanglish questions', {
    'DBMS quiz friday ku postpone pannitangala': ['question DBMS quiz - 8 -'],
    'DBMS quiz friday ku postpone aayiducha': ['question DBMS quiz - 8 -'],
    'sir DBMS quiz ah friday ku postpone pannuvaara': [
      'question DBMS quiz - 8 -',
    ],
    'quiz cancel aayiducha': ['question - quiz - - -'],
    'quiz cancel pannitangala': ['question - quiz - - -'],
    'DBMS quiz friday ku maathitangala': ['question DBMS quiz - 8 -'],
    'DBMS assignment friday ku extended macha': [
      'change DBMS assignment - 8 -',
    ],
    'DBMS quiz friday ku postpone pannitanga': ['change DBMS quiz - 8 -'],
    'DBMS quiz cancel aayiduchu': ['cancellation DBMS quiz - - -'],
  });

  table('a task with words of its own takes the day before it', {
    'Friday:\nDBMS quiz at 10 am\nOS record submission': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'Friday:\nDBMS quiz - online\nOS record - hard copy': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'DBMS quiz friday, OS record submission to mam': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'Friday:\nDBMS quiz is there\nOS record is compulsory': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'Friday:\nOS record to be submitted': ['newDeadline OS record - 8 -'],
    'DBMS quiz friday, OS record should be completed': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'DBMS quiz moved to friday, OS record submission to mam': [
      'change DBMS quiz - 8 -',
    ],
  });

  table('a change to another thing', {
    'DBMS record due thursday, seminar moved to friday': [
      'newDeadline DBMS record - 7 -',
      'change seminar - - 8 -',
    ],
    'DBMS record due thursday. Seminar is moved to friday': [
      'newDeadline DBMS record - 7 -',
      'change Seminar - - 8 -',
    ],
    'DBMS record due thursday, seminar cancelled': [
      'newDeadline DBMS record - 7 -',
      'cancellation seminar - - - -',
    ],
    'DBMS assignment due thursday, now moved to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    'DBMS assignment due thursday, sir finally extended to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    'DBMS assignment due thursday, ramesh sir moved to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    "DBMS assignment due thursday. Don't extend it": [
      'newDeadline DBMS assignment - 7 -',
      'confirmation DBMS assignment - - -',
    ],
    'DBMS assignment due thursday. Good news, extended to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    'DBMS assignment due thursday, kandipa friday ku maathitanga': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    'DBMS record due thursday, sir said seminar moved to friday': [
      'newDeadline DBMS record - 7 -',
      'change seminar - - 8 -',
    ],
    'DBMS record due thursday. Seminar this week moved to friday': [
      'newDeadline DBMS record - 7 -',
      'change Seminar - - 8 -',
    ],
    'DBMS record due thursday. Sports day moved to friday': [
      'newDeadline DBMS record - 7 -',
      'change Sports - - 8 -',
    ],
    'DBMS assignment due thursday. Priya preponed it to wednesday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 6 -',
    ],
    'DBMS assignment due thursday, management extended to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change management - - 8 -',
    ],
    'DBMS assignment due thursday. We have hackathon so moved to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    'DBMS assignment due thursday, deadline moved to friday': [
      'newDeadline DBMS assignment - 7 -',
      'change DBMS assignment - 8 -',
    ],
    'DBMS quiz thursday, seminar moved to friday, OS record saturday': [
      'newDeadline DBMS quiz - 7 -',
      'newDeadline OS record - 9 -',
      'change seminar - - 8 -',
    ],
  });

  table('a date after a task is postponed or cancelled', {
    for (final text in [
      'It will be on friday',
      'It is on friday',
      'Date: friday',
      'Will be on friday',
    ]) ...{
      'DBMS quiz postponed. $text': [
        'postponedNoDate DBMS quiz - - -',
        'change DBMS quiz - 8 -',
      ],
      'DBMS quiz cancelled. $text': [
        'cancellation DBMS quiz - - -',
        'change DBMS quiz - 8 -',
      ],
    },
    'DBMS quiz postponed. See you monday': ['postponedNoDate DBMS quiz - - -'],
    'DBMS quiz postponed. Meeting on friday': [
      'postponedNoDate DBMS quiz - - -',
    ],
    'Is DBMS quiz postponed? It is on friday': ['question DBMS quiz - - -'],
  });

  table('wished for, not done', {
    'Hope DBMS quiz is postponed to friday': ['hearsay DBMS quiz - 8 -'],
    'Pray DBMS quiz gets cancelled': ['hearsay DBMS quiz - - -'],
    'Wish DBMS quiz was moved to friday': ['hearsay DBMS quiz - 8 -'],
    'Hope you all are ready for DBMS quiz tomorrow': [
      'newDeadline DBMS quiz - 5 -',
    ],
    'Trying to postpone DBMS quiz to friday': ['hearsay DBMS quiz - 8 -'],
    'Sir is thinking of postponing DBMS quiz to friday': [
      'hearsay DBMS quiz - 8 -',
    ],
    'Sir is planning to postpone DBMS quiz to friday': [
      'hearsay DBMS quiz - 8 -',
    ],
    'Hope sir postpones DBMS quiz to friday': ['hearsay DBMS quiz - 8 -'],
    'Hope sir cancels DBMS quiz': ['hearsay DBMS quiz - - -'],
    'Hope mam extends DBMS assignment to friday': [
      'hearsay DBMS assignment - 8 -',
    ],
    'Hope sir changes DBMS quiz to friday': ['hearsay DBMS quiz - 8 -'],
    'Vote for postponing DBMS quiz to friday': ['hearsay DBMS quiz - 8 -'],
  });

  table('a day that is about something else', {
    'Today sir postponed DBMS quiz to friday': ['change DBMS quiz - 8 -'],
    'Tomorrow DBMS quiz is postponed to friday': ['change DBMS quiz - 8 5'],
    'As tomorrow is holiday DBMS quiz is moved to thursday': [
      'change DBMS quiz - 7 -',
    ],
    'Due to holiday tomorrow DBMS quiz is moved to thursday': [
      'change DBMS quiz - 7 -',
    ],
    'As sir is on leave DBMS quiz is on friday': [
      'newDeadline DBMS quiz - 8 -',
    ],
  });

  table('a task line right above another task', {
    'DBMS assignment\nOS record due friday': [
      'newDeadline DBMS assignment - 8 -',
      'newDeadline OS record - 8 -',
    ],
    'DBMS assignment 1\nDBMS assignment 2 due friday': [
      'newDeadline DBMS assignment 1 8 -',
      'newDeadline DBMS assignment 2 8 -',
    ],
    'DBMS quiz\nPortions unit 1\nOS record due friday': [
      'newDeadline OS record - 8 -',
    ],
    'DBMS quiz\nOS record moved to friday': ['change OS record - 8 -'],
    'Exams\nDBMS - 8/1\nOS - 9/1': [
      'newDeadline DBMS exam - 8 -',
      'newDeadline OS exam - 9 -',
    ],
  });

  /// Messages that must be read, but only as [types].
  void only(String name, Set<MessageClass> types, List<String> texts) =>
      group(name, () {
        for (final text in texts) {
          test(text.replaceAll('\n', ' / '), () {
            final found = read(text).map((c) => c.type).toSet();
            expect(found, isNotEmpty);
            expect(found.difference(types), isEmpty);
          });
        }
      });

  const doubts = {MessageClass.question, MessageClass.hearsay};

  only('a doubt covers the tasks joined to it', doubts, [
    'Do we have DBMS quiz and OS quiz on friday',
    'Is DBMS assignment and OS record due friday',
    'Should we submit DBMS assignment and OS record by friday',
    'Can anyone confirm if DBMS quiz is on friday',
    'Do you know if DBMS quiz is tomorrow',
    'What if DBMS quiz is on monday',
    'I think DBMS assignment and OS record due friday',
    'I heard DBMS quiz and OS quiz are on friday',
    'Heard from CSE B, DBMS quiz is on friday',
    'Is it true, DBMS quiz on friday',
    'Is there DBMS quiz tomorrow and OS record submission',
    'Do we have DBMS quiz, OS quiz on friday',
    'Can we submit DBMS assignment, OS record by friday',
    'Do we have to submit DBMS assignment, OS record tomorrow',
    'Any news, DBMS quiz tomorrow',
    'Is monday ok, DBMS quiz on monday',
    'Is it confirmed & DBMS quiz is tomorrow',
    'Did you ask sir, if DBMS quiz is on friday',
    'What if, DBMS quiz on monday',
    'Rumour going around, DBMS quiz on friday',
  ]);

  table('a doubt about something else ends at the comma', {
    'Why are you worried, DBMS quiz is only on friday': [
      'question - - - - -',
      'newDeadline DBMS quiz - 8 -',
    ],
    'How is it possible, DBMS quiz tomorrow and OS exam friday': [
      'question - - - - -',
      'newDeadline DBMS quiz - 5 -',
      'newDeadline OS exam - 8 -',
    ],
    'Is there class tomorrow, DBMS quiz on friday': [
      'question - - - 5 -',
      'newDeadline DBMS quiz - 8 -',
    ],
  });

  table('a reply word before a change', {
    for (final reply in ['Yes', 'Yeah', 'Ya', 'Aama', 'Oh', 'Sorry', 'Wait'])
      'DBMS quiz friday. $reply preponed to thursday': [
        'newDeadline DBMS quiz - 8 -',
        'change DBMS quiz - 7 -',
      ],
    'DBMS quiz friday. Yes cancelled': [
      'newDeadline DBMS quiz - 8 -',
      'cancellation DBMS quiz - - -',
    ],
    'DBMS quiz friday. Yes postponed': [
      'newDeadline DBMS quiz - 8 -',
      'postponedNoDate DBMS quiz - - -',
    ],
  });

  group('an unknown word before a change', () {
    for (final (text, type, unknown, day) in [
      (
        'DBMS quiz friday. Lakshmi preponed to thursday',
        MessageClass.change,
        'Lakshmi',
        jan(7),
      ),
      (
        'DBMS quiz thursday, seminar moved to friday',
        MessageClass.change,
        'seminar',
        jan(8),
      ),
      ('Seminar is moved to friday', MessageClass.change, 'Seminar', jan(8)),
      (
        'DBMS quiz thursday. Management extended to friday',
        MessageClass.change,
        'Management',
        jan(8),
      ),
      (
        'DBMS quiz thursday, hackathon cancelled',
        MessageClass.cancellation,
        'hackathon',
        null,
      ),
    ]) {
      test(text, () {
        final clause = read(text).last;
        expect(clause.type, type);
        expect(
          clause.topic,
          Topic(
            subject: null,
            kind: null,
            number: null,
            unknownSubject: unknown,
          ),
        );
        expect(clause.date?.due, day);
      });
    }

    for (final text in [
      'DBMS quiz thursday, trip moved to friday',
      'DBMS quiz thursday, room changed',
      'DBMS quiz thursday, class moved to friday',
    ]) {
      test(text, () => expect(brief(text), ['newDeadline DBMS quiz - 7 -']));
    }

    test('a doubt before it covers it', () {
      expect(
        read('Is it true, seminar moved to friday').map((c) => c.type),
        everyElement(MessageClass.question),
      );
    });
  });

  table('a remark about another task on the line', {
    for (final remark in [
      'OS assignment 2 uploaded',
      'OS assignment 2 posted in classroom',
      'OS assignment 2 is given',
      'OS assignment 2 not needed',
      'OS assignment 2 date will be announced',
      'OS record not needed',
      'no quiz for OS',
      'OS quiz tough',
      'check OS assignment 2 answers',
    ])
      'DBMS quiz friday, $remark': ['newDeadline DBMS quiz - 8 -'],
    for (final task in [
      'OS record submission',
      'OS record hard copy',
      'OS record online',
      'OS record submission to mam',
      'OS record also',
      'OS record at 2 pm',
    ])
      'DBMS quiz friday, $task': [
        'newDeadline DBMS quiz - 8 -',
        'newDeadline OS record - 8 -',
      ],
    'Friday:\nDBMS quiz unit 1\nOS assignment 2 uploaded in classroom': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS assignment 2 8 -',
    ],
    'Friday:\nOS record with sign, DBMS quiz unit 1': [
      'newDeadline OS record - 8 -',
      'newDeadline DBMS quiz - 8 -',
    ],
    for (final settled in [
      'not needed for lab batch 2',
      'date will be announced',
      'date not yet announced',
      'completed',
    ])
      'Friday:\nOS record $settled': [],
    for (final loose in [
      'as announced',
      'unit 1 as told by sir',
      'portions shared in group',
    ])
      'Friday:\nDBMS quiz $loose': ['newDeadline DBMS quiz - 8 -'],
    'Friday:\nOS record with sign': ['newDeadline OS record - 8 -'],
  });

  table('a wish right after a deadline', {
    'DBMS assignment due friday hope sir extends': [
      'newDeadline DBMS assignment - 8 -',
      'hearsay DBMS assignment - - -',
    ],
    'DBMS quiz tomorrow hope it gets postponed': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz tomorrow, praying for postponement': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz is tomorrow, tried for postponement but sir said no': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz tomorrow, sir thinking of postponing': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz tomorrow, hope it gets cancelled': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz tomorrow, hope it is cancelled': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - - -',
    ],
    'DBMS quiz tomorrow, hope its postponed to friday': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - 8 -',
    ],
    'DBMS quiz tomorrow, i wish it is postponed to friday': [
      'newDeadline DBMS quiz - 5 -',
      'hearsay DBMS quiz - 8 -',
    ],
    'Hope DBMS quiz is tomorrow and not today': ['newDeadline DBMS quiz - 5 -'],
  });

  // It once read the rest of the line again at each of the words: 20 seconds.
  test('a long line of wish words is read quickly', () {
    final watch = Stopwatch()..start();
    final found = brief(
      'DBMS quiz tomorrow ${'think try hope vote ' * 150}'.trim(),
    );
    expect(found.first, 'newDeadline DBMS quiz - 5 -');
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });

  table('a reason is no deadline', {
    'Due to holiday tomorrow, OS record submission moved to thursday': [
      'change OS record - 7 -',
    ],
    'Instead of OS quiz tomorrow, submit DBMS record friday': [
      'newDeadline DBMS record - 8 -',
    ],
    'As discussed tomorrow DBMS quiz': ['newDeadline DBMS quiz - 5 -'],
    'Because of exam tomorrow DBMS record due friday': [
      'newDeadline - exam - 5 -',
      'newDeadline DBMS record - 8 -',
    ],
    'DBMS quiz postponed because of OS exam on friday': [
      'postponedNoDate DBMS quiz - - -',
      'newDeadline OS exam - 8 -',
    ],
    'DBMS quiz moved to monday because of OS exam on friday': [
      'change DBMS quiz - 4 -',
      'newDeadline OS exam - 8 -',
    ],
    'As discussed DBMS quiz tomorrow': ['newDeadline DBMS quiz - 5 -'],
    'Due to rain tomorrow DBMS quiz is on friday': [
      'newDeadline DBMS quiz - 8 -',
    ],
  });

  table('small rules', {
    'Can everyone bring OS record tomorrow': ['newDeadline OS record - 5 -'],
    'Can you please bring OS record tomorrow': ['question OS record - 5 -'],
    'Can you bring my OS record tomorrow': ['question OS record - 5 -'],
    'DBMS quiz Today preponed to thursday': ['change DBMS quiz - 7 -'],
    'DBMS quiz friday preponed to thursday': ['change DBMS quiz - 7 8'],
    'DBMS assignment due friday\nOS record?': [
      'newDeadline DBMS assignment - 8 -',
    ],
    'OS record?\nDBMS assignment due friday': [
      'newDeadline DBMS assignment - 8 -',
    ],
    'DBMS quiz postponed. Sir told it will be on friday': [
      'postponedNoDate DBMS quiz - - -',
      'change DBMS quiz - 8 -',
    ],
  });

  only(
    'a date called wrong or fake',
    {MessageClass.hearsay},
    [
      '8 Jan is wrong for DBMS assignment 2',
      'DBMS assignment 2 due 8 Jan is fake',
      'DBMS assignment 2 due 8 Jan is not true',
      'DBMS quiz moved to friday is fake news',
      'DBMS quiz on friday is a rumour',
      'DBMS assignment 2 due 8 Jan, that is wrong',
      'DBMS assignment 2 due 8 Jan is wrong guys',
      'DBMS assignment 2 due 8 Jan, sir told its fake',
      'Fake news DBMS quiz on friday',
      'Its not true that DBMS quiz is on friday',
      '8 Jan for DBMS assignment 2 is wrong',
    ],
  );

  table('a date put right', {
    'Sorry wrong date, DBMS assignment 2 is due 8 Jan': [
      'newDeadline DBMS assignment 2 8 -',
    ],
    '8 Jan is wrong for DBMS assignment 2, correct date is 9 Jan': [
      'hearsay DBMS assignment 2 8 -',
      'newDeadline DBMS assignment 2 9 -',
    ],
    for (final remark in [
      'last time marks were wrong',
      'wrong answers have negative marks',
      'fake submissions get zero',
    ])
      'DBMS quiz tomorrow, $remark': ['newDeadline DBMS quiz - 5 -'],
    'Wrong date sorry DBMS assignment 2 is due 8 Jan': [
      'newDeadline DBMS assignment 2 8 -',
    ],
  });

  List<String> bothOn(int day, String second) => [
    'newDeadline DBMS quiz - $day -',
    'newDeadline $second $day -',
  ];

  table('a second task that the class is told to do', {
    'Tomorrow: DBMS quiz 10am, OS quiz 2pm': bothOn(5, 'OS quiz -'),
    'DBMS quiz tomorrow 10am and OS quiz 2pm': bothOn(5, 'OS quiz -'),
    'DBMS quiz tomorrow and we have to submit OS record': bothOn(
      5,
      'OS record -',
    ),
    for (final order in [
      'bring OS record without fail',
      'complete OS record without fail',
      'get OS record signed',
      'get OS record signed from Kumar sir',
      'upload OS record in classroom',
      'keep OS record ready',
      'remember OS record',
      'OS record submission in lab',
      'OS record submission compulsory',
      'OS record signature from mam',
      'OS record must without fail',
    ])
      'DBMS quiz friday, $order': bothOn(8, 'OS record -'),
    'DBMS quiz friday, upload OS assignment': bothOn(8, 'OS assignment -'),
    'DBMS quiz friday and dont forget OS record': bothOn(8, 'OS record -'),
    for (final place in ['to Priya mam', 'in classroom', 'to Kumar sir'])
      'Submit DBMS assignment by friday and OS record $place': [
        'newDeadline DBMS assignment - 8 -',
        'newDeadline OS record - 8 -',
      ],
    'Friday: DBMS quiz, OS record to Priya mam, CN assignment in classroom': [
      ...bothOn(8, 'OS record -'),
      'newDeadline CN assignment - 8 -',
    ],
    for (final same in ['day', 'date'])
      'DBMS assignment due friday, OS assignment also same $same': [
        'newDeadline DBMS assignment - 8 -',
        'newDeadline OS assignment - 8 -',
      ],
    'Tomorrow DBMS quiz iruku, OS record um kudukanum': bothOn(
      5,
      'OS record -',
    ),
    'naalaiku DBMS quiz, OS record kondu vaanga': bothOn(5, 'OS record -'),
    'naalaiku DBMS quiz, OS record mudikanum': bothOn(5, 'OS record -'),
    'naalaiku DBMS quiz, OS record sign pannanum': bothOn(5, 'OS record -'),
    for (final order in ['bring', 'submit', 'please complete', 'dont forget'])
      'DBMS quiz friday $order OS record': bothOn(8, 'OS record -'),
    'DBMS quiz friday bring OS record thursday': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 7 -',
    ],
    'DBMS quiz friday, bring OS record, OS quiz saturday': [
      ...bothOn(8, 'OS record -'),
      'newDeadline OS quiz - 9 -',
    ],
    'DBMS quiz friday, submit OS record and DBMS record by saturday': [
      'newDeadline DBMS quiz - 8 -',
      'newDeadline OS record - 9 -',
      'newDeadline DBMS record - 9 -',
    ],
    // The day before it counts, not a later one that belongs to another task.
    'DBMS quiz friday 10am, OS quiz 2pm, OS record monday': [
      ...bothOn(8, 'OS quiz -'),
      'newDeadline OS record - 4 -',
    ],
    'DBMS quiz friday, bring OS record without fail, OS quiz saturday': [
      ...bothOn(8, 'OS record -'),
      'newDeadline OS quiz - 9 -',
    ],
  });

  test('a second task keeps its own clock time', () {
    for (final text in [
      'DBMS quiz tomorrow 10am and OS quiz 2pm',
      'DBMS quiz tomorrow 10am and OS quiz 2 pm',
      'DBMS quiz tomorrow 10am, OS quiz at 2pm',
    ]) {
      expect(
        [for (final c in read(text)) c.date!.due],
        [
          DueDate(day: DateTime(2027, 1, 5), minuteOfDay: 600),
          DueDate(day: DateTime(2027, 1, 5), minuteOfDay: 840),
        ],
        reason: text,
      );
    }
    final three = read(
      'DBMS quiz tomorrow 10am, OS quiz at 2pm, OS record 4pm',
    );
    expect(
      three.last.date!.due,
      DueDate(day: DateTime(2027, 1, 5), minuteOfDay: 960),
    );
  });

  table('a second task that is not for the day', {
    for (final remark in [
      'bring OS record later',
      'complete OS record soon',
      'OS assignment 2 submit asap',
      'submit OS record next week',
      'OS record can be submitted later',
      'OS record can be given to Priya mam',
      'dont bring OS record',
      'sir said dont bring OS record',
      'not compulsory to bring OS record',
      'OS assignment 2 submission not needed',
      'get OS record marks from mam',
      'upload OS assignment answers',
      'OS assignment solutions in classroom',
      'OS record doubts to Priya mam',
      'OS quiz marks 2pm',
      'OS assignment 2 is in classroom',
      'OS assignment 2 will be posted in classroom',
      'talk to Priya mam about OS record',
      'OS record submit panniyachu',
      'bring OS record next day',
      'OS record completed',
      'OS assignment 2 uploaded in classroom',
    ])
      'DBMS quiz friday, $remark': ['newDeadline DBMS quiz - 8 -'],
  });

  table('an order with no comma before it', {
    for (final remark in [
      'no need to submit OS record',
      'not compulsory to bring OS record',
      'dont bring OS record',
      'did you complete OS record',
      'who will bring OS record',
      'i forgot to bring OS record',
    ])
      'DBMS quiz friday $remark': ['newDeadline DBMS quiz - 8 -'],
  });

  table('the last date after a question about the task', {
    for (final (text, day) in [
      ('What about OS record, tomorrow is last date', 5),
      ('How about OS record, tomorrow last date', 5),
      ('What about OS record, need to submit by tomorrow', 5),
    ])
      text: ['question OS record - - -', 'newDeadline OS record - $day -'],
    'What about DBMS assignment, friday is the deadline': [
      'question DBMS assignment - - -',
      'newDeadline DBMS assignment - 8 -',
    ],
    'No extension, friday is the deadline': ['confirmation - - - 8 -'],
  });

  only('still a question', doubts, [
    'When is DBMS assignment last date, friday',
    'Is DBMS assignment there, friday last date ah',
    'What about OS record, is tomorrow the last date',
    'When is OS record due, tomorrow or friday last date',
    'What about OS record, tomorrow is last date?',
  ]);

  table('the day of a reason is no new date', {
    for (final reason in [
      'due to holiday tomorrow',
      'due to fest on friday',
      'due to fest till friday',
      'as sir is on leave friday',
    ])
      for (final change in ['postponed', 'moved', 'extended'])
        // "Extended till friday" gives the new day.
        if (change != 'extended' || !reason.contains('till'))
          'DBMS quiz $change $reason': ['postponedNoDate DBMS quiz - - -'],
    'DBMS assignment extended due to holiday on friday': [
      'postponedNoDate DBMS assignment - - -',
    ],
    for (final reason in ['due to', 'as'])
      'DBMS quiz postponed $reason OS exam on friday': [
        'postponedNoDate DBMS quiz - - -',
        'newDeadline OS exam - 8 -',
      ],
    'DBMS quiz cancelled due to holiday on friday': [
      'cancellation DBMS quiz - - -',
    ],
    'DBMS quiz on friday postponed due to holiday tomorrow': [
      'postponedNoDate DBMS quiz - - 8',
    ],
    'DBMS quiz friday moved due to holiday tomorrow': [
      'postponedNoDate DBMS quiz - - 8',
    ],
    'DBMS quiz postponed due to rain to friday': ['change DBMS quiz - 8 -'],
    'DBMS quiz postponed due to rain friday ku': ['change DBMS quiz - 8 -'],
    'DBMS quiz postponed due to fest from thursday to friday': [
      'change DBMS quiz - 8 7',
    ],
    'DBMS quiz postponed due to OS exam to friday': ['change DBMS quiz - 8 -'],
    'DBMS quiz postponed due to friday': ['change DBMS quiz - 8 -'],
    'DBMS quiz postponed due to holiday tomorrow, will be on friday': [
      'change DBMS quiz - 8 -',
    ],
    'DBMS quiz postponed due to sir absence, now on friday': [
      'postponedNoDate DBMS quiz - - -',
      'change DBMS quiz - 8 -',
    ],
    'DBMS quiz postponed to friday due to holiday tomorrow': [
      'change DBMS quiz - 8 -',
    ],
    'DBMS quiz postponed to friday as sir is on leave tomorrow': [
      'change DBMS quiz - 8 -',
    ],
    for (final reason in ['due to', 'because of'])
      'DBMS quiz postponed $reason OS exam on friday, new date saturday': [
        'postponedNoDate DBMS quiz - - -',
        'newDeadline OS exam - 8 -',
        'change DBMS quiz - 9 -',
      ],
    'DBMS quiz postponed due to exam on friday': [
      'postponedNoDate DBMS quiz - - -',
      'newDeadline - exam - 8 -',
    ],
    'DBMS quiz moved due to OS exam on friday': [
      'postponedNoDate DBMS quiz - - -',
      'newDeadline OS exam - 8 -',
    ],
    'Trip postponed due to DBMS exam on friday': [
      'newDeadline DBMS exam - 8 -',
    ],
    'Due to OS exam on friday, DBMS quiz is postponed': [
      'newDeadline OS exam - 8 -',
      'postponedNoDate DBMS quiz - - -',
    ],
    for (final change in ['postponed', 'moved'])
      'Due to holiday on friday, DBMS quiz is $change': [
        'postponedNoDate DBMS quiz - - -',
      ],
    'DBMS quiz postponed because sir is on leave friday': [
      'postponedNoDate DBMS quiz - - -',
    ],
  });

  table('a date that is not confirmed', {
    for (final text in [
      'Not confirmed yet, DBMS quiz on friday',
      'Not yet confirmed, DBMS quiz on friday',
      'Not officially confirmed, DBMS quiz on friday',
      'Not confirmed DBMS quiz on friday',
      'Unconfirmed, DBMS quiz on friday',
      'Not 100% sure, DBMS quiz on friday',
      'Not sure, DBMS quiz on friday',
      'DBMS quiz on friday, not yet confirmed',
      'DBMS quiz on friday, not officially confirmed',
      'DBMS quiz on friday unconfirmed',
      'DBMS quiz on friday is not confirmed',
      'DBMS quiz is not confirmed on friday',
      'DBMS quiz on friday, not 100% sure',
      'DBMS quiz on friday. It is not confirmed',
      'Not yet confirmed by sir, DBMS quiz on friday',
      'Dont know exactly, DBMS quiz on friday',
      'Date not confirmed, DBMS quiz on friday',
    ])
      text: ['hearsay DBMS quiz - 8 -'],
    for (final change in ['cancelled', 'postponed'])
      'DBMS quiz $change, not confirmed': ['hearsay DBMS quiz - - -'],
    'OS quiz not confirmed, DBMS quiz on friday': [
      'hearsay OS quiz - - -',
      'newDeadline DBMS quiz - 8 -',
    ],
    for (final text in [
      'DBMS quiz is confirmed on friday',
      'DBMS quiz on friday confirmed',
      'DBMS quiz on friday venue not confirmed',
      'Portions not confirmed, DBMS quiz on friday',
      'Portions not yet confirmed but DBMS quiz on friday',
    ])
      text: ['newDeadline DBMS quiz - 8 -'],
  });

  table('more kinds of work', {
    for (final (name, kind) in [
      ('viva', 'viva'),
      ('practical', 'practical'),
      ('practicals', 'practical'),
      ('practical exam', 'exam'),
      ('practical exams', 'exam'),
      ('presentation', 'presentation'),
      ('CAT', 'exam'),
      ('cat', 'exam'),
      ('retest', 'retest'),
    ]) ...{
      'DBMS $name on friday': ['newDeadline DBMS $kind - 8 -'],
      'DBMS $name moved to friday': ['change DBMS $kind - 8 -'],
    },
    'DBMS CAT 1 on friday': ['newDeadline DBMS exam 1 8 -'],
    'CAT 1 on friday': ['newDeadline - exam 1 8 -'],
    'CAT on friday': ['newDeadline - exam - 8 -'],
    'DBMS practical record due friday': ['newDeadline DBMS record - 8 -'],
    'DBMS practical file submit by friday': ['newDeadline DBMS record - 8 -'],
    'DBMS practical class on friday': [],
    'DBMS quiz friday, presentation topic will be given': [
      'newDeadline DBMS quiz - 8 -',
    ],
    'DBMS quiz friday, OS presentation ppt uploaded': [
      'newDeadline DBMS quiz - 8 -',
    ],
    'DBMS presentation topic is given on friday': [],
    'CAT1 on friday': ['newDeadline - exam 1 8 -'],
    'CAT moved to friday': ['change - exam - 8 -'],
    'No CAT on friday': ['cancellation - exam - - 8'],
    'My cat is sick': [],
    'See my cat friday': [],
    'My cat died on friday': [],
    'Feeding my cat, back on friday': [],
    'DBMS quiz friday. My cat is sick': ['newDeadline DBMS quiz - 8 -'],
    'DBMS viva tomorrow and OS record friday': [
      'newDeadline DBMS viva - 5 -',
      'newDeadline OS record - 8 -',
    ],
    for (final (name, kind) in [
      ('viva', 'viva'),
      ('practicals', 'practical'),
      ('presentation', 'presentation'),
      ('retest', 'retest'),
    ]) ...{
      'No $name tomorrow': ['cancellation - $kind - - 5'],
      'DBMS $name is not happening': ['cancellation DBMS $kind - - -'],
    },
  });

  test('the subject stays beside an unknown word', () {
    for (final (text, subject) in [
      ('DBMS hackathon moved to friday', 'DBMS'),
      ('DBMS assessment moved to friday', 'DBMS'),
      ('DBMS quiz thursday. OS seminar moved to friday', 'OS'),
      ('DBMS quiz thursday. Seminar moved to friday', null),
    ]) {
      final clause = read(text).last;
      expect(clause.type, MessageClass.change, reason: text);
      expect(clause.topic.subject, subject, reason: text);
      expect(clause.topic.unknownSubject, isNotNull, reason: text);
      expect(clause.date!.due, jan(8), reason: text);
    }
    expect(
      one('DBMS hackathon moved to friday').topic.unknownSubject,
      'hackathon',
    );
  });

  table('a new word before a change moves no task beside it', {
    for (final word in [
      'answers',
      'solutions',
      'classroom',
      'signature',
      'topics',
      'slides',
      'CAT',
    ])
      'DBMS quiz friday. $word postponed': [
        'newDeadline DBMS quiz - 8 -',
        'postponedNoDate $word - - - -',
      ],
  });

  table('hearsay leaves the deadline before it standing', {
    for (final heard in [
      ', i heard its postponed to friday',
      ', i think its postponed to friday',
      ', heard it is postponed to friday',
      ' i heard its postponed to friday',
      ', not sure but its postponed to friday',
      ', i heard, postponed to friday',
      ' might get postponed to friday',
      ', maybe postponed to friday',
    ])
      'DBMS quiz tomorrow$heard': [
        'newDeadline DBMS quiz - 5 -',
        'hearsay DBMS quiz - 8 -',
      ],
    'DBMS quiz tomorrow, i think': ['hearsay DBMS quiz - 5 -'],
    'DBMS quiz tomorrow i heard': ['hearsay DBMS quiz - 5 -'],
    'I heard its postponed to friday': ['hearsay - - - 8 -'],
  });

  table('a line under a day', {
    for (final line in [
      '(posted in classroom)',
      'uploaded in classroom',
      'given last week',
      'already posted',
    ])
      'Friday:\nDBMS assignment 2 $line\nOS record': [
        'newDeadline DBMS assignment 2 8 -',
        'newDeadline OS record - 8 -',
      ],
    for (final line in [
      'not needed',
      'over',
      'done',
      'corrected',
      'marks posted',
      'solutions uploaded',
      'will be posted soon',
    ])
      'Friday:\nDBMS assignment 2 $line\nOS record': [
        'newDeadline OS record - 8 -',
      ],
  });

  // The new deadlines of a message, those with a borrowed day marked.
  void borrowed(String name, Map<String, List<String>> rows) => group(name, () {
    for (final MapEntry(key: text, value: expected) in rows.entries) {
      test(text.replaceAll('\n', ' / '), () {
        expect([
          for (final c in read(text))
            if (c.type == MessageClass.newDeadline)
              '${c.topic.subject} ${c.topic.kind!.name}'
                  '${c.dayBorrowed ? ' borrowed' : ''}',
          // Only a new deadline can have one.
          for (final c in read(text))
            if (c.type != MessageClass.newDeadline && c.dayBorrowed) c.type,
        ], expected);
      });
    }
  });

  borrowed('a day said of the task beside this one', {
    for (final second in [
      'dont forget OS assignment 2',
      'submit OS assignment 2',
      'complete OS assignment 2 also',
      'complete OS assignment 2 before that',
      'OS assignment 2 upload link in group',
      'OS assignment 2 submission was yesterday',
      'OS assignment 2 in classroom',
      'OS assignment 2 to Kumar sir',
      'OS assignment 2',
    ])
      'DBMS quiz friday, $second': ['DBMS quiz', 'OS assignment borrowed'],
    'Dont forget OS assignment 2, DBMS quiz friday': [
      'OS assignment borrowed',
      'DBMS quiz',
    ],
    'Dont forget OS assignment 2, DBMS assignment due friday': [
      'OS assignment borrowed',
      'DBMS assignment',
    ],
    'Remember OS quiz, DBMS quiz friday': ['OS quiz borrowed', 'DBMS quiz'],
    'Submit DBMS assignment by friday and OS record in classroom': [
      'DBMS assignment',
      'OS record borrowed',
    ],
    for (final text in [
      'DBMS quiz tomorrow 10am and OS quiz 2pm',
      'DBMS quiz tomorrow at 10am, OS quiz at 2pm',
    ])
      text: ['DBMS quiz', 'OS quiz borrowed'],
    for (final line in ['uploaded in classroom', 'posted', 'given already'])
      'Friday:\nDBMS quiz\nOS assignment 2 $line': [
        'DBMS quiz',
        'OS assignment borrowed',
      ],
    'Friday:\nDBMS quiz\nDont forget OS record': [
      'DBMS quiz',
      'OS record borrowed',
    ],
    'DBMS assignment\nOS record due friday': [
      'DBMS assignment borrowed',
      'OS record',
    ],
  });

  borrowed('a day clearly shared', {
    for (final text in [
      'DBMS assignment 2 and OS assignment 2 due friday',
      'Submit DBMS assignment 2 and OS assignment 2 by friday',
      'Friday:\nDBMS assignment\nOS assignment 2',
      'Friday: DBMS assignment, OS assignment 2',
      'Submissions on friday: DBMS assignment, OS assignment 2',
      'DBMS assignment due friday, OS assignment also same day',
      'DBMS assignment due friday, OS assignment due friday',
    ])
      text: ['DBMS assignment', 'OS assignment'],
    'Submit DBMS assignment and OS record by friday': [
      'DBMS assignment',
      'OS record',
    ],
    for (final text in [
      'Friday:\nDBMS quiz 10am\nOS quiz 11am',
      'Friday: DBMS quiz 10am, OS quiz 2pm',
      'DBMS quiz and OS quiz friday',
    ])
      text: ['DBMS quiz', 'OS quiz'],
  });

  only('a plan or a guess after a question gives no day', doubts, [
    for (final rest in [
      'i will submit friday',
      'we will submit on friday',
      'we can submit on friday',
      'lets submit friday',
      'i thought friday is last date',
      'friday is last date right',
      'i need to submit by friday',
      'those who submit tomorrow',
      'we will submit on friday due to rain',
    ])
      'What about OS assignment 2, $rest',
  ]);

  table('the last day after a question', {
    for (final rest in [
      'friday is last date',
      'friday is the last day',
      'due friday',
      'friday is the deadline',
      'submit by friday',
      'everyone must submit by friday',
      'we have to submit by friday',
      'need to submit by friday',
      'we should submit by friday',
    ])
      'What about OS assignment 2, $rest': [
        'question OS assignment 2 - -',
        'newDeadline OS assignment 2 8 -',
      ],
  });

  table('the day of a holiday is no new date', {
    for (final cause in [
      'due to friday holiday',
      'due to tomorrow holiday',
      "due to tomorrow's holiday",
      'due to friday leave',
      'due to friday bandh',
      'because of friday strike',
      'because friday is holiday',
      'since friday is a holiday',
    ])
      'DBMS quiz postponed $cause': ['postponedNoDate DBMS quiz - - -'],
    for (final comma in ['', ','])
      'Due to friday holiday$comma DBMS quiz is postponed': [
        'postponedNoDate DBMS quiz - - -',
      ],
    'DBMS quiz cancelled due to friday holiday': [
      'cancellation DBMS quiz - - -',
    ],
    'DBMS quiz postponed due to friday holiday to saturday': [
      'change DBMS quiz - 9 -',
    ],
    'DBMS quiz postponed to friday holiday': ['change DBMS quiz - 8 -'],
    'DBMS quiz postponed to thursday due to friday holiday': [
      'change DBMS quiz - 7 -',
    ],
    // The word is still not the task before it.
    'DBMS quiz friday. Bandh postponed': [
      'newDeadline DBMS quiz - 8 -',
      'postponedNoDate Bandh - - - -',
    ],
    'DBMS quiz tomorrow. Due to strike postponed to friday': [
      'newDeadline DBMS quiz - 5 -',
      'change DBMS quiz - 8 -',
    ],
  });

  table('the new day after the reason', {
    for (final rest in [
      'due to server issue till friday',
      'due to fest upto friday',
      'due to fest friday varaikum',
      'due to thursday holiday till friday',
    ])
      'DBMS assignment extended $rest': ['change DBMS assignment - 8 -'],
    for (final rest in [
      'due to rain and will be on friday',
      'due to rain and will be held on friday',
      'due to rain and will be conducted on friday',
      'due to rain and it will be on friday',
      'due to rain will be on friday',
      'due to bandh tomorrow and conducted on friday',
      'because sir is absent and will be on friday',
    ])
      'DBMS quiz postponed $rest': ['change DBMS quiz - 8 -'],
    for (final rest in [
      'due to fest till friday',
      'because holiday will be on friday',
      'due to holiday will be on friday',
      'as sir will be on leave friday',
      'due to fest conducted on friday',
      'due to elections which will be held on friday',
    ])
      'DBMS quiz postponed $rest': ['postponedNoDate DBMS quiz - - -'],
    'DBMS assignment extended due to OS exam till friday': [
      'change DBMS assignment - 8 -',
    ],
    'DBMS quiz postponed as OS exam will be on friday': [
      'postponedNoDate DBMS quiz - - -',
      'newDeadline OS exam - 8 -',
    ],
  });

  table('a second task after a change', {
    for (final order in [
      'bring OS record without fail',
      'dont forget OS record',
      'submit OS record also',
      'OS record kudukanum',
    ])
      'DBMS quiz moved to friday, $order': [
        'change DBMS quiz - 8 -',
        'newDeadline OS record - 8 -',
      ],
    'DBMS quiz moved from thursday to friday, bring OS record': [
      'change DBMS quiz - 8 7',
      'newDeadline OS record - 8 -',
    ],
    'DBMS quiz moved to friday, bring OS record tomorrow': [
      'change DBMS quiz - 8 -',
      'newDeadline OS record - 5 -',
    ],
    'DBMS quiz moved to friday, bring OS record and CN record': [
      'change DBMS quiz - 8 -',
      'newDeadline OS record - 8 -',
      'newDeadline CN record - 8 -',
    ],
    'DBMS quiz on friday moved to monday, bring OS record': [
      'change DBMS quiz - 11 8',
      'newDeadline OS record - 11 -',
    ],
    'DBMS quiz moved to friday, OS record also': [
      'change DBMS quiz - 8 -',
      'change OS record - 8 -',
    ],
    for (final also in ['', ' also']) ...{
      'DBMS quiz cancelled, submit OS record$also': [
        'cancellation DBMS quiz - - -',
      ],
      'DBMS assignment extended by 2 days, submit OS record$also': [
        'change DBMS assignment - - -',
      ],
    },
  });

  table('an order before a change', {
    'Bring OS record, DBMS quiz moved to friday': [
      'newDeadline OS record - 8 -',
      'change DBMS quiz - 8 -',
    ],
    'Submit OS assignment 2, DBMS quiz cancelled': [
      'cancellation DBMS quiz - - -',
    ],
    'Dont forget OS assignment 2, DBMS quiz postponed': [
      'postponedNoDate DBMS quiz - - -',
    ],
    'Submit OS record, DBMS assignment extended by 2 days': [
      'change DBMS assignment - - -',
    ],
    'DBMS and OS assignment moved to friday': [
      'change DBMS assignment - 8 -',
      'change OS assignment - 8 -',
    ],
  });

  table('another number is another task', {
    'Submit DBMS assignment 1, assignment 2 is cancelled': [
      'cancellation DBMS assignment 2 - -',
    ],
    'Submit DBMS assignment 1, assignment 2 moved to friday': [
      'newDeadline DBMS assignment 1 8 -',
      'change DBMS assignment 2 8 -',
    ],
    'Submit DBMS assignment 1, assignment 1 moved to friday': [
      'change DBMS assignment 1 8 -',
    ],
  });

  table('a list after opening words', {
    for (final opening in [
      'Reminder:',
      'We have',
      'Sir said',
      'Note:',
      'Update:',
      'Dear students',
    ])
      '$opening DBMS quiz and OS record tomorrow': [
        'newDeadline DBMS quiz - 5 -',
        'newDeadline OS record - 5 -',
      ],
    'Prepare for DBMS quiz and OS quiz tomorrow': [
      'newDeadline DBMS quiz - 5 -',
      'newDeadline OS quiz - 5 -',
    ],
    'Prepare OS record, DBMS quiz cancelled': ['cancellation DBMS quiz - - -'],
    'DBMS quiz friday. Notice postponed': [
      'newDeadline DBMS quiz - 8 -',
      'postponedNoDate Notice - - - -',
    ],
  });

  borrowed('a reminder before the day of another task', {
    'Reminder: OS assignment 2, DBMS quiz friday': [
      'OS assignment borrowed',
      'DBMS quiz',
    ],
    'We have DBMS quiz and OS record tomorrow': ['DBMS quiz', 'OS record'],
  });

  borrowed('a day that belongs to something else', {
    for (final text in [
      'Seminar on friday, submit OS assignment 2',
      'Friday sir on leave, OS assignment 2 submission',
      'Friday holiday, OS assignment 2 submit pannunga',
      'Class on friday, submit OS assignment 2',
    ])
      text: ['OS assignment borrowed'],
    for (final text in [
      'Friday, submit OS assignment 2',
      'Coming friday 1st hour, submit OS assignment 2',
      'Has to be submitted by friday, OS assignment 2',
      'Tomorrow last date, submit OS assignment 2',
      'Tomorrow is the last date, submit OS assignment 2',
      'Guys by friday 5 pm, please submit OS assignment 2',
      'Friday morning, OS assignment 2 submission',
      'Seminar on friday, submit OS assignment 2 by thursday',
      'OS assignment 2 due friday, sir is on leave',
    ])
      text: ['OS assignment'],
  });

  table('compulsory work beside a change', {
    for (final must in ['is compulsory', 'must', 'is mandatory'])
      'OS record $must, DBMS quiz cancelled': ['cancellation DBMS quiz - - -'],
    'OS record is compulsory, DBMS quiz moved to friday': [
      'newDeadline OS record - 8 -',
      'change DBMS quiz - 8 -',
    ],
  });

  only('a hope or a tag after a question gives no day', doubts, [
    'What about OS assignment 2, friday is last date only na',
    'What about OS assignment 2, friday is last date na',
    'What about OS assignment 2, hope friday is last date',
  ]);

  table('no extension after a question', {
    for (final comma in ['', ','])
      'What about OS assignment 2, no extension$comma friday is last date': [
        'question OS assignment 2 - -',
        'confirmation OS assignment 2 8 -',
      ],
  });

  borrowed('a new date said of the task beside this one', {
    'Bring OS record, DBMS quiz moved to friday': ['OS record borrowed'],
    'Submit OS record, DBMS record moved to friday': ['OS record borrowed'],
    'DBMS quiz moved to friday, bring OS record without fail': [
      'OS record borrowed',
    ],
  });

  group('deleted messages', () {
    test('a placeholder gives nothing', () {
      expect(read('This message was deleted', deleted: true), isEmpty);
    });

    test('a deleted message that kept its text is read', () {
      expect(read('DBMS quiz friday', deleted: true), hasLength(1));
    });
  });

  group('a correction', () {
    /// "7", "7 not 8", or "" when the text corrects nothing.
    String corrected(String text) => read(text)
        .where((c) => c.isCorrection)
        .map((c) {
          expect(c.type, MessageClass.change);
          expect(c.topic, topic());
          final DueDate(:day, :minuteOfDay) = c.date!.due;
          final time = minuteOfDay == null ? '' : ' at ${minuteOfDay ~/ 60}';
          final not = c.oldDate == null ? '' : ' not ${c.oldDate!.day.day}';
          return c.date!.dayAssumed ? time.trim() : '${day.day}$time$not';
        })
        .join(', ');

    for (final MapEntry(key: text, value: expected) in {
      'Sorry its 7 Jan': '7',
      'Sorry, 7 Jan': '7',
      'sorry, Thursday': '7',
      'Sorry guys 7th': '7',
      'Sorry guys, it is on 7 Jan': '7',
      'Sorry. Its 7 Jan': '7',
      'Sorry, due 7 Jan': '7',
      'Sorry, 7 Jan 5 pm': '7 at 17',
      'Sorry, 10 pm': 'at 22',
      'Sorry, 3 pm': 'at 15',
      'Sorry my mistake, 7 Jan only': '7',
      '*7 Jan': '7',
      '*Thursday': '7',
      '7 Jan*': '7',
      'Correction: 7 Jan': '7',
      'Correction - its Thursday': '7',
      'Typo, 7 Jan': '7',
      'I mean 7 Jan': '7',
      'I meant thursday': '7',
      '7 Jan, not 8 Jan': '7 not 8',
      '7 Jan not 8 Jan da': '7 not 8',
      'Its 7 Jan, not 8 Jan': '7 not 8',
      'Not 8 Jan, 7 Jan': '7 not 8',
      'Not 8 Jan, its 7 Jan': '7 not 8',
      'Sorry, not 8 Jan, its 7 Jan': '7 not 8',
      'No, 6 Jan only': '6',
      'No 6 Jan': '6',
      'Wrong da, 6 Jan only': '6',
      'Wrong date, its 6 Jan': '6',
      'Yeah its on friday': '8',
      'Its 7 Jan': '7',
      'Its on 7 Jan only': '7',
      "It's friday guys": '8',
      'DBMS assignment 2 due 8 Jan. Sorry, 7 Jan': '7',
      'DBMS assignment 2 due 8 Jan\n*7 Jan': '7',
      'No, 6 Jan only. Sir told in class': '6',
      // These correct nothing.
      '7 Jan': '',
      'Friday': '',
      'Friday only': '',
      'Yeah friday': '',
      'ok friday': '',
      '*7 Jan*': '',
      '* 7 Jan': '',
      '*Deadline:\n7 Jan*': '',
      'Its monday': '',
      'Sorry I will come on Friday': '',
      'Sorry, I am on leave on Friday': '',
      'Sorry, OS class is on Friday': '',
      'Sorry, DBMS assignment 2 is due 7 Jan': '',
      'Sorry, 7 Jan?': '',
      'Is it 7 Jan, not 8 Jan?': '',
      'No, not 6 Jan': '',
      'Not 8 Jan': '',
      'No class on friday': '',
      'I mean the OS class on friday': '',
      'Its my birthday on friday': '',
      '7 Jan, 8 Jan': '',
      'Sorry, 7 Jan or 8 Jan': '',
    }.entries) {
      test(
        text.replaceAll('\n', ' / '),
        () => expect(corrected(text), expected),
      );
    }

    test('a time that is over today keeps no day of its own', () {
      expect(one('submit by 5 pm').date!.dayAssumed, isTrue);
      expect(read('by 5 pm'), isEmpty);
      expect(one('OS record by 5 pm').date!.dayAssumed, isTrue);
    });

    test('is all that its message says', () {
      expect(read('Sorry, due 7 Jan'), hasLength(1));
      expect(types('DBMS assignment 2 due 8 Jan. Sorry, 7 Jan'), [
        MessageClass.newDeadline,
        MessageClass.change,
      ]);
    });
  });

  group('a rumour is no news', () {
    for (final text in [
      'Apparently OS record is moved to Monday',
      'OS record is apparently moved to Monday',
      'OS record moved to Monday apparently',
      'Seems OS record is moved to Monday',
      'Seems like OS record is moved to Monday',
      'Seems its moved to Monday',
      'Looks like OS record is moved to Monday',
      'Looks like the OS record is moved to Monday',
      'Someone told OS record is moved to Monday',
      'Somebody told me OS record is moved to Monday',
      'People are saying OS record is moved to Monday',
      'B section people are saying OS record is moved to Monday',
      'They are saying OS record is moved to Monday',
      'Hearing that OS record is moved to Monday',
      'Hearing OS record is moved to Monday',
      'OS record is possibly moved to Monday',
      'Possibly OS record moved to Monday',
      'OS record moved to Monday nu kelvi patten',
      'OS record Monday ku maathitanga nu soldranga',
      'OS record Monday ku maathitanga pola',
      'OS record Monday ku maathitanga pola iruku',
      'OS record cancelled pola da',
      'My friend said OS record is extended to Monday',
      'My friend told OS record is extended to Monday',
      'A friend said OS record is extended to Monday',
      'OS record extended to Monday, my friend said',
    ]) {
      test(text, () => expect(types(text), [MessageClass.hearsay]));
    }
  });

  group('news that sounds like a rumour', () {
    for (final MapEntry(key: text, value: type) in {
      'Sir said OS record is extended to Monday': MessageClass.change,
      'CR said OS record is extended to Monday': MessageClass.change,
      'HOD told OS record is extended to Monday': MessageClass.change,
      'Mam said OS record is moved to Monday': MessageClass.change,
      'OS record Monday ku maathitanga nu sir soldranga': MessageClass.change,
      'Mam OS record Monday ku submit panna soldranga':
          MessageClass.newDeadline,
      'HOD solranga OS record moved to Monday': MessageClass.change,
      'Seems tough guys DBMS quiz tomorrow': MessageClass.newDeadline,
      'Looks like a tough one, DBMS quiz tomorrow': MessageClass.newDeadline,
      'DBMS quiz tomorrow, looks tough': MessageClass.newDeadline,
      'DBMS quiz tomorrow, last year pola mcq': MessageClass.newDeadline,
      'My friends, OS record is due Monday': MessageClass.newDeadline,
      'DBMS quiz friday, tell your friends': MessageClass.newDeadline,
    }.entries) {
      test(text, () => expect(types(text), [type]));
    }
  });

  table('seminars and internal assessments', {
    'DBMS seminar on Friday': ['newDeadline DBMS seminar - 8 -'],
    'DBMS seminar friday': ['newDeadline DBMS seminar - 8 -'],
    'Friday DBMS seminar': ['newDeadline DBMS seminar - 8 -'],
    'DBMS seminar 2 on friday': ['newDeadline DBMS seminar 2 8 -'],
    'Attend DBMS seminar on friday': ['newDeadline DBMS seminar - 8 -'],
    'DBMS seminar is on friday, OS quiz moved to monday': [
      'newDeadline DBMS seminar - 8 -',
      'change OS quiz - 4 -',
    ],
    'DBMS seminar topics on friday': [],
    'DBMS seminar hall on friday': [],
    'Seminar on friday': [],
    'Seminar 2 on friday': [],
    'OS record due friday. Seminar on monday': ['newDeadline OS record - 8 -'],
    'DBMS quiz friday in seminar hall': ['newDeadline DBMS quiz - 8 -'],
    'OS IA 1 on Friday': ['newDeadline OS exam 1 8 -'],
    'OS IA 2 on Friday': ['newDeadline OS exam 2 8 -'],
    'OS IA on Friday': ['newDeadline OS exam - 8 -'],
    'OS IA1 on Friday': ['newDeadline OS exam 1 8 -'],
    'IA 1 on friday': ['newDeadline - exam 1 8 -'],
    'OS internal assessment on Friday': ['newDeadline OS exam - 8 -'],
    'OS internal assessment 1 on Friday': ['newDeadline OS exam 1 8 -'],
    'OS internal assessment 2 moved to monday': ['change OS exam 2 4 -'],
    'OS IA 1 postponed to monday': ['change OS exam 1 4 -'],
    'OS IA 1 cancelled': ['cancellation OS exam 1 - -'],
  });

  group('news called fake or wrong', () {
    List<String> brief(String text) => [
      for (final c in read(text))
        '${c.type.name} ${c.date?.due.day.day ?? '-'}'
            '${c.disownsDay ? ' disowned' : ''}',
    ];
    for (final MapEntry(key: text, value: expected) in {
      'DBMS assignment 2 moved from 6 Jan to 8 Jan is fake': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 changed from 6 Jan to 8 Jan is wrong da': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 extended to 8 Jan. That is fake': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 extended to 8 Jan. Its wrong': ['hearsay 8 disowned'],
      "DBMS assignment 2 extended to 8 Jan. It's wrong guys": [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 extended to 8 Jan. Thats fake news': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 extended to 8 Jan. Fake news': ['hearsay 8 disowned'],
      'DBMS assignment 2 extended to 8 Jan\nThis is fake': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 extended to 8 Jan, that is fake': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 moved from 6 Jan to 8 Jan. That is fake': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 8 Jan thappu da': ['hearsay 8 disowned'],
      'DBMS assignment 2 extended to 8 Jan thappu': ['hearsay 8 disowned'],
      'DBMS assignment 2 extended to 8 Jan. Adhu thappu da': [
        'hearsay 8 disowned',
      ],
      'DBMS assignment 2 due 8 Jan. 6 Jan is wrong': ['newDeadline 8'],
      'DBMS assignment 2 due 8 Jan. The date in classroom is wrong': [
        'newDeadline 8',
      ],
      'DBMS quiz friday. Wrong date for OS record in classroom': [
        'newDeadline 8',
      ],
      'DBMS quiz extended to friday. That is fake news, no extension': [
        'hearsay 8 disowned',
        'confirmation -',
      ],
      'Fake news da, no extension': ['confirmation -'],
      'DBMS assignment 2 due 8 Jan. Question 3 is wrong': ['newDeadline 8'],
      'Wrong. DBMS assignment 2 due 8 Jan': ['newDeadline 8'],
      'OS record due 7 Jan. DBMS assignment 2 extended to 8 Jan. That is fake':
          ['newDeadline 7', 'hearsay 8 disowned'],
      'DBMS quiz friday. That is wrong. Its on thursday': [
        'hearsay 8 disowned',
        'change 7',
      ],
      'DBMS quiz cancelled. That is fake': ['hearsay - disowned'],
    }.entries) {
      test(text.replaceAll('\n', ' / '), () => expect(brief(text), expected));
    }
  });

  group('moved earlier by some days', () {
    for (final MapEntry(key: text, value: expected) in {
      'DBMS quiz preponed by 2 days': 'change -2',
      'DBMS quiz advanced by 2 days': 'change -2',
      'DBMS quiz is preponed by one week': 'change -7',
      'DBMS quiz preponed 2 days': 'change -2',
      'DBMS quiz 2 days prepone aagiduchu': 'change -2',
      'Preponed by 2 days': 'change -2',
      'DBMS quiz extended by 2 days': 'change 2',
      'DBMS quiz not preponed by 2 days': 'confirmation null',
      'Is DBMS quiz preponed by 2 days?': 'question null',
      'DBMS quiz might be preponed by 2 days': 'hearsay null',
      'Apparently DBMS quiz is advanced by 2 days': 'hearsay null',
      'Advanced DBMS quiz on friday': 'newDeadline null',
      'DBMS quiz preponed by 2 days to friday': 'change -2 to 8',
    }.entries) {
      test(text, () {
        final Clause(:type, :extendByDays, :date) = one(text);
        final to = type == MessageClass.change && date != null
            ? ' to ${date.due.day.day}'
            : '';
        expect('${type.name} $extendByDays$to', expected);
      });
    }
  });

  table('the day that stays when another is refused', {
    'DBMS assignment 2 not extended to 14 Jan, Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 is not extended to 14 Jan. Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 not extended to 14 Jan, only Thursday': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 not extended to 14 Jan, its Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 not extended to 14 Jan, Thursday itself': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 extended to 14 Jan illa, Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 14 Jan ku extend pannala, Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 not extended to 13 Jan, Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 not extended to 14 Jan, 7 Jan only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 extended to monday illa, Friday only': [
      'confirmation DBMS assignment 2 8 -',
    ],
    'DBMS assignment 2 no extension to 14 Jan, Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 no extension, Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 not extended to 14 Jan, Thursday': [
      'confirmation DBMS assignment 2 14 -',
    ],
    'DBMS assignment 2 not extended to 14 Jan': [
      'confirmation DBMS assignment 2 14 -',
    ],
    'DBMS assignment 2 not extended, 14 Jan, Thursday only': [
      'confirmation DBMS assignment 2 14 -',
    ],
    'DBMS assignment 2 not extended from 7 Jan to 14 Jan': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 no extension. Thursday only': [
      'confirmation DBMS assignment 2 7 -',
    ],
    'DBMS assignment 2 due 14 Jan. Thursday only': [
      'newDeadline DBMS assignment 2 14 -',
    ],
    'Not extended to 14 Jan, Thursday only': ['confirmation - - - 7 -'],
    'DBMS assignment 2 due 14 Jan, Thursday only': [
      'newDeadline DBMS assignment 2 14 -',
    ],
    'DBMS assignment 2 extended to 14 Jan, Thursday only': [
      'change DBMS assignment 2 14 -',
    ],
  });
}
