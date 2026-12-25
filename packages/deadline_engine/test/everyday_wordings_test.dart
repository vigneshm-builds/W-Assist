import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// The result of messages sent an hour apart on the 4th, a Monday. One that
/// starts with "B: " is by Bala, all others by Arun.
ReplayResult after(List<String> texts) => run([
  for (final (i, text) in texts.indexed)
    text.startsWith('B: ')
        ? say(text.substring(3), at(4, 9 + i), by: 'Bala')
        : say(text, at(4, 9 + i)),
]);

/// The deadlines and the days the questions offer.
String seen(ReplayResult result) => [
  ...listed(result),
  for (final q in result.questions)
    '? ${{
      for (final d in [q.proposed, q.alternative]) ?d?.day.day,
    }.join('/')}',
].join(', ');

void main() {
  void gives(String expected, List<List<String>> chats) {
    for (final texts in chats) {
      test('${texts.join(' | ')} -> $expected', () {
        expect(seen(after(texts)), expected);
      });
    }
  }

  /// The deadline keeps its day, and a question is open.
  void asks(String kept, List<List<String>> chats) {
    for (final texts in chats) {
      test('${texts.join(' | ')} asks', () {
        final result = after(texts);
        expect(listed(result), [kept]);
        expect(result.questions, isNotEmpty);
      });
    }
  }

  group('a day of the month alone', () {
    gives('DBMS quiz: 7', [
      ['DBMS quiz 7th'],
      ['DBMS quiz - 7th'],
      ['DBMS quiz: 7th'],
      ['DBMS quiz 7th, all the best'],
    ]);
    gives('OS viva: 6', [
      ['OS viva 6th'],
    ]);
    gives('DBMS quiz: 7 at 15', [
      ['DBMS quiz 7th 3 pm'],
    ]);
    gives('', [
      ['DBMS quiz 1st hour'],
      ['DBMS quiz 2nd unit'],
      ['Got 2nd in DBMS quiz'],
    ]);
    test('one after an announcement moves it earlier or asks', () {
      for (final text in ['DBMS quiz 7th', 'Sorry DBMS quiz 7th']) {
        final result = after(['DBMS quiz on friday', text]);
        final due = result.deadlines.single.due.day.day;
        expect(due == 7 || result.questions.isNotEmpty, isTrue, reason: text);
      }
    });
    test('one for each batch', () {
      for (final text in [
        'OS viva 6th for batch 1, 7th for batch 2',
        'OS viva: batch 1 - 6th, batch 2 - 7th',
      ]) {
        final result = after([text]);
        expect(result.deadlines.first.due.day.day, 6, reason: text);
      }
    });
  });

  group('a range starts on its first day', () {
    for (final (title, text) in [
      ('DBMS viva', 'DBMS viva 6th to 8th Jan'),
      ('DBMS exam', 'DBMS exam from 6 to 8 Jan'),
      ('DBMS exam', 'DBMS exam 6 to 8 Jan'),
      ('DBMS exam', 'DBMS exam 6 and 7 Jan'),
      ('DBMS viva', 'DBMS viva 6 & 7 Jan'),
      ('DBMS exam', 'DBMS exam 6th and 7th Jan'),
      ('DBMS exam', 'DBMS exam 6, 7 and 8 Jan'),
      ('OS viva', 'OS viva 6-7 Jan'),
      ('OS viva', 'OS viva on 6-8 Jan'),
      ('OS viva', 'OS viva on 6 - 8 Jan'),
      ('DBMS practical', 'DBMS practical 6-8 Jan'),
      ('DBMS exam', 'DBMS exam 6–8 January'),
    ]) {
      test(text, () {
        final result = after([text]);
        expect(result.deadlines.first.title, title);
        expect(result.deadlines.first.due, jan(6));
      });
    }
    gives('DBMS quiz 2: 8', [
      ['DBMS quiz 2 - 8 Jan'],
    ]);
    gives('DBMS assignment 2: 8', [
      ['DBMS assignment 2, 8 Jan'],
      ['DBMS assignment 2 - 8 Jan'],
      ['Submit DBMS assignment 2 till 8 Jan'],
      [
        'DBMS assignment 2 due 6 Jan',
        'DBMS assignment 2 moved from 6 to 8 Jan',
      ],
      ['DBMS assignment 2 due 6 Jan', 'DBMS assignment 2 postponed 6 to 8 Jan'],
    ]);
    test('one that starts before the day in the list is seen', () {
      for (final text in ['DBMS viva is 6-8 Jan', 'DBMS viva 6th to 8th Jan']) {
        final result = after(['DBMS viva on 8 Jan', text]);
        final due = result.deadlines.first.due.day.day;
        expect(due == 6 || result.questions.isNotEmpty, isTrue, reason: text);
      }
    });
  });

  group('a correction with more words', () {
    gives('DBMS quiz: 7', [
      ['DBMS quiz on friday', 'Sorry its thursday, friday is holiday'],
      ['DBMS quiz on friday', 'Sorry its thursday not friday, please note'],
      ['DBMS quiz on friday', 'Sorry guys its on 7 Jan, I typed wrongly'],
      ['DBMS quiz on friday', 'Wrong date, it is on 7th, please note'],
      ['DBMS quiz on friday', 'Correct date is thursday'],
    ]);
    asks('DBMS quiz: 8', [
      ['DBMS quiz on friday', 'Sorry its thursday sir said now'],
      ['DBMS quiz on friday', 'Sorry thursday, prepare well'],
      ['DBMS quiz on friday', 'B: Its thursday, sir told'],
      ['DBMS quiz on friday', 'B: Date is 7 Jan'],
    ]);
    test('moves the date or asks', () {
      for (final text in [
        'Sorry da thursday ku',
        'Not friday da thursday ku',
        'not 8, 7 Jan',
      ]) {
        final result = after(['DBMS quiz on friday', text]);
        final due = result.deadlines.single.due.day.day;
        expect(due == 7 || result.questions.isNotEmpty, isTrue, reason: text);
      }
    });
    gives('DBMS quiz: 8', [
      ['DBMS quiz on friday', 'Sorry I cant come on thursday'],
      ['DBMS quiz on friday', 'B: Its monday so late da'],
      ['DBMS quiz on friday', 'Sorry thursday I am going home'],
    ]);
  });

  group('days, hours and times', () {
    asks('DBMS quiz: 8', [
      ['DBMS quiz on 8 Jan', 'DBMS quiz 2 days earlier'],
      ['DBMS quiz on 8 Jan', 'DBMS quiz 2 days before'],
      ['DBMS quiz on 8 Jan', 'DBMS quiz one day early'],
    ]);
    asks('DBMS quiz: 8 at 15', [
      ['DBMS quiz on 8 Jan at 3 pm', 'DBMS quiz preponed by 1 hour'],
      ['DBMS quiz on 8 Jan at 3 pm', 'DBMS quiz preponed by one hour'],
      ['DBMS quiz on 8 Jan at 3 pm', 'DBMS quiz is 1 hour early'],
      ['DBMS quiz on 8 Jan at 3 pm', 'DBMS quiz is at 10'],
    ]);
    asks('DBMS quiz: 8 at 17', [
      ['DBMS quiz on 8 Jan at 5 pm', 'DBMS quiz is at 3'],
    ]);
    asks('OS assignment: 7', [
      ['OS assignment due 7 Jan', 'Submit before 10 am'],
    ]);
    gives('DBMS quiz: 8', [
      ['DBMS quiz on 8 Jan', 'DBMS quiz study 2 days before'],
      ['DBMS quiz on 8 Jan', 'DBMS quiz is at LH 3'],
    ]);
  });

  group('a deleted message that let work slip', () {
    ReplayResult deletedAfter(String text) => run([
      say('DBMS quiz on 8 Jan', at(4, 9)),
      say(text, at(4, 10), deleted: true),
    ]);
    test('asks about a cancellation', () {
      final result = deletedAfter('DBMS quiz cancelled');
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.questions.single.proposed, jan(8));
    });
    test('asks about a later date', () {
      final result = deletedAfter('DBMS quiz postponed to 12 Jan');
      expect(kinds(result), [QuestionKind.conflict]);
      expect(result.deadlines.single.reminderDates, contains(jan(8)));
    });
    test('is silent about an earlier date', () {
      expect(kinds(deletedAfter('DBMS quiz preponed to 7 Jan')), isEmpty);
    });
  });
}
