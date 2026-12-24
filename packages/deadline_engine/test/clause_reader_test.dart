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
      final c = one(text);
      expect(c.type, MessageClass.confirmation, reason: text);
      expect(c.extendByDays, isNull, reason: text);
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

    test('hearsay covers every part of its sentence', () {
      expect(types('I think DBMS A2 friday, OS record thursday'), [
        MessageClass.hearsay,
      ]);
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

    test('not when a part has no date of its own', () {
      expect(one('DBMS and OS assignment friday').date!.due, jan(8));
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

  group('deleted messages', () {
    test('a placeholder gives nothing', () {
      expect(read('This message was deleted', deleted: true), isEmpty);
    });

    test('a deleted message that kept its text is read', () {
      expect(read('DBMS quiz friday', deleted: true), hasLength(1));
    });
  });
}
