import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// Later messages that answer an open question, or do not.
void main() {
  final a2 = say('DBMS assignment 2 due 6 Jan', at(4));

  group('whether an announcement is new', () {
    final asked = say('DBMS assignment due 14 Jan', at(5), by: 'Priya');

    test('stays open when the known one gets another date', () {
      final result = run([
        a2,
        asked,
        say('DBMS assignment 2 moved to 8 Jan', at(5, 19)),
      ]);
      expect(kinds(result), [QuestionKind.newOrChange]);
      expect(result.deadlines.single.reminderDates, [jan(8), jan(14)]);
    });

    test('stays open when the known one is cancelled', () {
      final result = run([
        a2,
        asked,
        say('DBMS assignment 2 cancelled', at(5, 19)),
      ]);
      expect(kinds(result), [QuestionKind.newOrChange]);
    });
  });

  test('the date given to other work leaves the question open', () {
    final result = run([
      a2,
      say('DBMS assignment due 14 Jan', at(5)),
      say('DBMS assignment 3 due 16 Jan', at(5, 19)),
      say('DBMS assignment 3 moved to 14 Jan', at(5, 20)),
    ]);
    expect(kinds(result), [QuestionKind.newOrChange]);
    expect(titled(result, 'DBMS assignment 2').reminderDates, [
      jan(6),
      jan(14),
    ]);
  });

  group('a clear announcement', () {
    test('answers which Friday an announcement meant', () {
      final result = run([
        say('OS record due next Friday', at(4)),
        say('OS record due 15 Jan', at(5)),
      ]);
      expect(listed(result), ['OS record: 15']);
      expect(result.deadlines.single.flags, isEmpty);
      expect(result.questions, isEmpty);
    });

    test('answers which Friday a change meant', () {
      final result = run([
        say('OS record due 6 Jan', at(4)),
        say('OS record moved to next Friday', at(5)),
        say('OS record due 15 Jan', at(5, 19)),
      ]);
      expect(listed(result), ['OS record: 15']);
      expect(result.questions, isEmpty);
    });

    test('ends a conflict once the messages are old', () {
      final result = run([
        say('OS record due 7 Jan', at(4)),
        say('OS record moved to 8 Jan', at(5, 9), by: 'Priya'),
        say('OS record moved to 9 Jan', at(5, 10), by: 'Bala'),
        say('OS record due 8 Jan', at(5, 20)),
      ]);
      expect(listed(result), ['OS record: 8']);
      expect(result.questions, isEmpty);
    });
  });

  group('a new deadline answers', () {
    test('whether next week had new work', () {
      final result = run([
        say('OS record due 6 Jan', at(4)),
        say('OS record due 13 Jan', at(5)),
        say('OS record due 13 Jan', at(7)),
      ]);
      expect(listed(result), ['OS record: 6', 'OS record: 13']);
      expect(result.questions, isEmpty);
      expect(result.deadlines.first.reminderDates, [jan(6)]);
    });

    test('a change to unknown work', () {
      final result = run([
        say('DBMS quiz moved to Friday', at(5)),
        say('DBMS quiz on Friday', at(5, 19)),
      ]);
      expect(listed(result), ['DBMS quiz: 8']);
      expect(result.questions, isEmpty);
    });

    test('a late extension', () {
      final result = run([
        say('OS record due 6 Jan', at(4)),
        say('OS record extended to Monday', at(7)),
        say('OS record due Monday', at(7, 19)),
      ]);
      expect(listed(result), ['OS record: 6', 'OS record: 11']);
      expect(result.questions, isEmpty);
    });

    test('also when it only gets that date later', () {
      final result = run([
        say('DBMS quiz moved to 12 Jan', at(4)),
        say('DBMS quiz on 10 Jan', at(5)),
        say('DBMS quiz moved to 12 Jan', at(6)),
      ]);
      expect(listed(result), ['DBMS quiz: 12']);
      expect(result.questions, isEmpty);
    });

    test('also a late extension of the week before', () {
      final result = run([
        say('OS record due 6 Jan', at(4)),
        say('OS record extended to 12 Jan', at(7, 9)),
        say('OS record due 14 Jan', at(7, 10)),
        say('OS record due 12 Jan', at(7, 11)),
      ]);
      expect(listed(result), ['OS record: 6', 'OS record: 12']);
      expect(result.questions, isEmpty);
      expect(result.deadlines.first.reminderDates, [jan(6)]);
    });

    test('but not a question about another date or subject', () {
      final result = run([
        say('DBMS quiz moved to 9 Jan', at(5)),
        say('OS quiz moved to 8 Jan', at(5, 19)),
        say('DBMS quiz on 8 Jan', at(5, 20)),
      ]);
      expect(result.questions, hasLength(2));
    });
  });

  test('naming the cancelled one of two answers the whole question', () {
    final result = run([
      a2,
      say('DBMS assignment 3 due 14 Jan', at(4, 19)),
      say('DBMS assignment cancelled', at(5)),
      say('DBMS assignment 2 cancelled', at(5, 19)),
    ]);
    expect(listed(result), [
      'DBMS assignment 2: 6 cancelled',
      'DBMS assignment 3: 14',
    ]);
    expect(result.questions, isEmpty);
  });
}
