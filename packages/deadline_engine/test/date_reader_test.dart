import 'dart:io';

import 'package:deadline_engine/src/date_reader.dart';
import 'package:deadline_engine/src/lexicon.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

void main() {
  final lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());
  final reader = DateReader(lexicon);

  // Monday.
  final monday = DateTime(2027, 1, 4, 18, 42);
  final friday = DateTime(2027, 1, 8, 18, 42);
  final saturday = DateTime(2027, 1, 9, 18, 42);

  List<DateReading> read(String text, [DateTime? sentAt]) =>
      reader.read(lexicon.normalise(text), sentAt ?? monday);

  DueDate jan(int day, [int? minute]) =>
      DueDate(day: DateTime(2027, 1, day), minuteOfDay: minute);

  List<(DueDate, DueDate?)> dates(String text, [DateTime? sentAt]) => [
    for (final r in read(text, sentAt)) (r.due, r.alternative),
  ];

  /// The parts of the normalised text that the readings cover.
  List<String> spans(String text, [DateTime? sentAt]) {
    final normalised = lexicon.normalise(text);
    return [
      for (final r in reader.read(normalised, sentAt ?? monday))
        normalised.substring(r.start, r.end),
    ];
  }

  void expectDate(
    String text,
    DueDate due, {
    DueDate? alternative,
    DateTime? sentAt,
  }) {
    expect(dates(text, sentAt), [(due, alternative)], reason: text);
  }

  void expectNothing(String text, [DateTime? sentAt]) {
    expect(dates(text, sentAt), isEmpty, reason: text);
  }

  group('the table in the brief', () {
    test('weekday', () => expectDate('wednesday', jan(6)));

    test('weekday that is today', () {
      expectDate('friday', jan(8), alternative: jan(15), sentAt: friday);
    });

    test('next weekday, coming one in the same week', () {
      expectDate('next friday', jan(8), alternative: jan(15));
    });

    test('next weekday, coming one in the next week', () {
      expectDate('next friday', jan(15), sentAt: saturday);
    });

    test('tomorrow and day after', () {
      expectDate('tomorrow', jan(5));
      expectDate('naalaiku', jan(5));
      expectDate('naalanniku', jan(6));
      expectDate('day after tomorrow', jan(6));
    });

    test('explicit dates', () {
      for (final text in [
        '9/1',
        '9 jan',
        'jan 9',
        '9th january',
        '09-01-2027',
        '9.1.27',
        '9th of jan',
        '9 jan 2027',
        'january 9, 2027',
        '9/1ku',
      ]) {
        expectDate(text, jan(9));
      }
    });

    test('no year, sent in late December, means next January', () {
      expectDate('submit by 4/1', jan(4), sentAt: DateTime(2026, 12, 28, 10));
    });

    test('a date just past stays in this year', () {
      expectDate('2/1', jan(2));
    });

    test('impossible dates', () {
      expectNothing('31/2');
      expectNothing('45/3');
      expectNothing('31 february');
    });

    test('weekday with a time', () {
      expectDate('friday 5 pm', jan(8, 1020));
      expectDate('friday 5 manikku', jan(8, 1020));
      expectDate('friday 17:00', jan(8, 1020));
      expectDate('friday 10 manikku', jan(8, 600));
    });

    test('end of day has no time', () => expectDate('friday eod', jan(8)));

    test('time with no date is today only if still ahead', () {
      expectDate('5 pm', jan(4, 1020), sentAt: DateTime(2027, 1, 4, 10));
      expectNothing('5 pm');
    });

    test('unit and marks numbers are not dates', () {
      expectNothing('unit 3/4');
      expectNothing('units 3/4');
      expectNothing('marks 9/10');
      expectNothing('marks: 9/10');
      expectNothing('chapter - 3/4, page 2/5, module 1/2, score 9/10');
    });

    test('extension in days is not a date', () {
      expect(reader.extendByDays('extended by 2 days'), 2);
      expectNothing('extended by 2 days');
    });
  });

  group('decisions', () {
    test('weekday beside an agreeing date is one reading', () {
      expectDate('friday 8/1', jan(8));
      expectDate('8 jan, friday', jan(8));
      expectDate('friday 8/1', jan(8), sentAt: DateTime(2026, 12, 28, 10));
    });

    test('weekday beside a disagreeing date gives the earlier first', () {
      expectDate('friday 9/1', jan(8), alternative: jan(9));
      expectDate('9 jan, friday', jan(8), alternative: jan(9));
      expectDate('friday 7/1', jan(7), alternative: jan(8));
      expectDate('friday 9/1 5 pm', jan(8, 1020), alternative: jan(9, 1020));
    });

    test('weekday today with a passed time means next week', () {
      expectDate('friday 5 pm', jan(15, 1020), sentAt: friday);
    });

    test('weekday today with a time ahead keeps both', () {
      expectDate(
        'friday 11 pm',
        jan(8, 1380),
        alternative: jan(15, 1380),
        sentAt: friday,
      );
    });

    test('alternative has the same time', () {
      expectDate('next friday 5 pm', jan(8, 1020), alternative: jan(15, 1020));
    });

    test('ordinal alone needs a cue', () {
      for (final text in [
        'by 9th',
        'on 9th',
        'before 9th',
        'till 9th',
        'due 9th',
        '9th ku',
        '9thku',
      ]) {
        expectDate(text, jan(9));
      }
      expectNothing('9th');
      expectNothing('the 9th sem syllabus');
    });

    test('ordinal is the next such day, today included', () {
      expectDate('by 4th', jan(4));
      expectDate(
        'by 3rd',
        DueDate(day: DateTime(2027, 2, 3), minuteOfDay: null),
      );
      expectDate(
        'by 31st',
        DueDate(day: DateTime(2027, 3, 31), minuteOfDay: null),
        sentAt: DateTime(2027, 2, 2),
      );
    });

    test('dash and dot dates need a year', () {
      expectNothing('9-1');
      expectNothing('9.1');
      expectDate('9.1.2027', jan(9));
    });

    test('time before or after its date', () {
      expectDate('5 pm friday', jan(8, 1020));
      expectDate('tomorrow 11:59 pm', jan(5, 1439));
      expectDate('friday 9.30 am', jan(8, 570));
      expectDate('friday at 1.30 manikku', jan(8, 810));
      expectDate('naalaiku evening 5 manikku', jan(5, 1020));
      expectDate('5 pm ku friday', jan(8, 1020));
      expectDate('friday 5manikku', jan(8, 1020));
      expectDate('friday 5 maniku', jan(8, 1020));
    });

    test('twelve o clock', () {
      expectDate('friday 12 am', jan(8, 0));
      expectDate('friday 12 pm', jan(8, 720));
      expectDate('friday 12 manikku', jan(8, 720));
    });

    test('a dot time needs a suffix, and impossible times are ignored', () {
      expectDate('friday 9.30', jan(8));
      expectDate('friday 13 pm', jan(8));
      expectDate('friday 5:75', jan(8));
    });

    test('midnight means the end of the day', () {
      expectDate('friday midnight', jan(8));
      expectDate('eod', jan(4));
    });

    test('a time alone has an assumed day', () {
      final sent = DateTime(2027, 1, 4, 9);
      expect(reader.read('at 3 pm', sent).single.dayAssumed, isTrue);
      expect(reader.read('today 3 pm', sent).single.dayAssumed, isFalse);
      expect(reader.read('friday 3 pm', sent).single.dayAssumed, isFalse);
      expect(reader.read('by eod', sent).single.dayAssumed, isFalse);
    });

    test('today with a passed time is still today', () {
      expectDate('today 5 pm', jan(4, 1020));
      expectDate('innaiku 5 manikku', jan(4, 1020));
    });

    test('a time away from its date does not make a second reading', () {
      expectDate(
        'friday submit the record at 5 pm',
        jan(8),
        sentAt: DateTime(2027, 1, 4, 10),
      );
    });

    test('two dates give two readings in text order', () {
      expect(dates('os on 9/1, dbms friday'), [(jan(9), null), (jan(8), null)]);
      expect(dates('friday 5 pm\nsaturday 6 pm'), [
        (jan(8, 1020), null),
        (jan(9, 1080), null),
      ]);
      expect(dates('5 pm friday 6 pm saturday'), [
        (jan(8, 1020), null),
        (jan(9, 1080), null),
      ]);
      expect(dates('friday\n9/1'), [(jan(8), null), (jan(9), null)]);
    });

    test('the span covers the date and its time', () {
      expect(spans('submit friday 8/1 5 pm ok'), ['friday 8/1 5 pm']);
      expect(spans('submit next friday 5 pm'), ['next friday 5 pm']);
      expect(spans('submit 5 pm on 9/1 ok'), ['5 pm on 9/1']);
      expect(spans('submit by 9th'), ['9th']);
    });

    test('days are calendar days, not 24 hour steps', () {
      expectDate(
        'tomorrow',
        DueDate(day: DateTime(2027, 3, 29), minuteOfDay: null),
        sentAt: DateTime(2027, 3, 28, 23, 30),
      );
    });
  });

  group('not dates', () {
    test('"may" as a verb after a number', () {
      expectNothing('assignment 2 may be postponed');
      expectNothing('assignment 2 may get extended');
      expectDate(
        '2 may',
        DueDate(day: DateTime(2027, 5, 2), minuteOfDay: null),
      );
    });

    test('a task number before a month is not the day', () {
      expectDate('assignment 2 jan 9', jan(9));
    });

    test('a count or range after a month is not the day', () {
      expectDate('exam 9 jan 10 marks', jan(9));
      expectDate('exam 9 jan 10-12', jan(9));
      expectDate('exam 9 jan 10 to 12', jan(9));
      expectDate('quiz 9 jan 2 units', jan(9));
    });

    test('a number after a month that is a time is not the day', () {
      expectNothing('jan 9 manikku');
      expectDate('9 jan 5 pm', jan(9, 1020));
    });

    test('numbers inside longer runs', () {
      expectNothing('version 1.9/1');
      expectNothing('9/1/2027/4');
    });
  });

  group('everyday phrasing', () {
    DueDate feb(int day) =>
        DueDate(day: DateTime(2027, 2, day), minuteOfDay: null);

    test('"of" before a short month', () {
      expectDate('by 9th of feb', feb(9));
    });

    test('an ordinal that numbers something else is not a date', () {
      expectDate('submit by 1st hour tomorrow', jan(5));
      expectNothing('from 2nd year');
      expectNothing('on 2nd floor');
      expectNothing('by 9th of next month');
    });

    test('words between a date and its time', () {
      expectDate('tomorrow morning 9 am', jan(5, 540));
      expectDate('friday night 11:59 pm', jan(8, 1439));
      expectDate('tomorrow within 5 pm', jan(5, 1020));
      expectDate('naalaiku kulla 5 pm', jan(5, 1020));
    });

    test('"may" after a number is the month unless a listed verb follows', () {
      for (final verb in [
        'be',
        'get',
        'move',
        'change',
        'extend',
        'postpone',
      ]) {
        expectNothing('assignment 2 may $verb');
      }
      expectDate(
        '9 may exam',
        DueDate(day: DateTime(2027, 5, 9), minuteOfDay: null),
      );
      final may2 = DueDate(day: DateTime(2027, 5, 2), minuteOfDay: null);
      expectDate('2 may ku', may2);
      expectDate('2 may friday', jan(8), alternative: may2);
    });
  });

  group('mixed phrasing', () {
    DueDate may(int day) =>
        DueDate(day: DateTime(2027, 5, day), minuteOfDay: null);

    test('a relative day beside a date or weekday is one reading', () {
      expectDate('tomorrow 5/1', jan(5));
      expectDate('tomorrow (tuesday)', jan(5));
      expectDate('tomorrow (friday)', jan(5), alternative: jan(8));
      expectDate('naalaiku friday', jan(5), alternative: jan(8));
      expectDate('friday, tomorrow', jan(5), alternative: jan(8));
      expectDate('tomorrow 8/1', jan(5), alternative: jan(8));
      expectDate(
        'naalaiku friday 5 pm',
        jan(5, 1020),
        alternative: jan(8, 1020),
      );
      expect(spans('submit tomorrow (friday) ok'), ['tomorrow (friday']);
    });

    test('two dates linked by "till" stay apart', () {
      expect(dates('today till friday'), [(jan(4), null), (jan(8), null)]);
    });

    test('an ordinal beside a weekday is the date', () {
      expectDate('friday 15th', jan(15));
      expectDate('15th friday', jan(15));
      expectDate('friday 15th submit pannunga', jan(15));
      expectDate('friday 1st hour', jan(8));
      expectDate('friday 3rd yr', jan(8));
      expectDate('friday 2nd assignment', jan(8));
      expect(spans('friday 15th'), ['friday 15th']);
    });

    test('next week', () {
      expectDate('next week friday', jan(15));
      expectDate('friday next week', jan(15));
      expectDate('next week on friday', jan(15));
      expectDate('next week friday', jan(15), sentAt: saturday);
      expectDate('friday next week 5 pm', jan(15, 1020));
    });

    test('a weekday that has gone by', () {
      for (final text in [
        'last friday',
        'previous friday',
        'pona friday',
        'last week friday',
        'last friday 5 pm',
      ]) {
        expectNothing(text, DateTime(2027, 1, 4, 10));
      }
      expectDate('last date friday', jan(8));
    });

    test('scores and 24/7 are not dates', () {
      for (final text in [
        '24/7',
        '9/10 marks',
        '9/10 mark',
        '9/10 score',
        'marks 9/10',
        'mark 9/10',
        'score 9/10',
      ]) {
        expectNothing(text);
      }
      expectDate(
        '24/7/2027',
        DueDate(day: DateTime(2027, 7, 24), minuteOfDay: null),
      );
    });

    test('a number before "may"', () {
      expectDate('9 may exam', may(9));
    });

    test('part of day decides am or pm', () {
      expectDate('friday night 8 manikku', jan(8, 1200));
      expectDate('friday 8 night', jan(8, 1200));
      expectDate('friday morning 7', jan(8, 420));
      expectDate('friday kaalaila 7 manikku', jan(8, 420));
      expectDate('friday 6 manikku morning', jan(8, 360));
      expectDate('friday saayandhiram 6', jan(8, 1080));
      expectDate('friday afternoon 2:30', jan(8, 870));
      expectDate('friday evening 5.30', jan(8, 1050));
      expectDate('friday morning 9 am', jan(8, 540));
      expectDate('friday afternoon 12', jan(8, 720));
      expect(spans('submit friday 8 night ok'), ['friday 8 night']);
    });

    test('night 12 is the end of the day', () {
      expectDate('friday night 12', jan(8));
      expectDate('friday 12 night', jan(8));
      expectDate('friday night 12 manikku', jan(8));
    });

    test('a part of day alone, or beside a count, sets no time', () {
      expectDate('friday night', jan(8));
      expectDate('friday morning 2 hours', jan(8));
      expectDate('friday evening 3 assignments', jan(8));
      expectDate('jan 9 morning', jan(9));
      expectDate('unit 5 night friday', jan(8));
      expectNothing('night');
    });

    test('a part of day with no date is today if still ahead', () {
      expectDate('night 8 manikku', jan(4, 1200));
      expectNothing('morning 7');
    });
  });

  group('week, ordinal and kulla phrasing', () {
    final morning = DateTime(2027, 1, 4, 10);
    DueDate day(int month, int number) =>
        DueDate(day: DateTime(2027, month, number), minuteOfDay: null);

    void reads(String text, List<DueDate> due) {
      test('"${text.replaceAll('\n', ' ')}"', () {
        expect(dates(text, morning), [for (final d in due) (d, null)]);
      });
    }

    // Next week.
    reads('next week, friday', [jan(15)]);
    reads('next week la friday submit', [jan(15)]);
    reads('friday of next week', [jan(15)]);

    // Past weeks.
    reads('last week on friday', []);
    reads('last week la friday', []);
    reads('friday of last week', []);
    reads('pona vaaram friday', []);

    // "The" before an ordinal.
    reads('friday the 15th', [jan(15)]);
    reads('on friday, the 15th', [jan(15)]);
    reads('by the 9th', [jan(9)]);

    // Ordinals that number something else.
    reads('from 2nd years', []);
    reads('on 2nd half', []);
    reads('by 2nd sems', []);
    reads('by 1st week', []);
    reads('from 1st periods', []);
    reads('on 1st bench', []);
    reads('from 3rd std', []);
    reads('doubt on 2nd assignment', []);
    reads('on 2nd slip test', []);
    reads('from 9th', []);
    reads('moved from 9th to 12th', [jan(9), jan(12)]);
    reads('moved from the 9th to the 12th', [jan(9), jan(12)]);

    // "Kulla" is "ku".
    reads('9/1kulla', [jan(9)]);
    reads('jan 9kulla', [jan(9)]);
    reads('15th kulla', [jan(15)]);
    reads('9thkulla', [jan(9)]);
    reads('fridaykulla submit pannunga', [jan(8)]);
    reads('naalaikulla', [jan(5)]);
    reads('sat kulla', [jan(9)]);

    // "May" the verb.
    reads('assignment 2 may not be there', []);
    reads('assignment 2 may go to next week', []);
    reads('section 2 may submit later', []);
    for (final verb in [
      'not',
      'go',
      'come',
      'submit',
      'have',
      'need',
      'also',
    ]) {
      reads('2 may $verb', []);
    }
    reads('9 may exam', [day(5, 9)]);
    reads('assignment 2 due 9 may', [day(5, 9)]);

    // Fractions beside a counting word.
    for (final word in ['batch', 'team', 'group', 'section']) {
      reads('$word 1/2', []);
    }
    for (final word in [
      'hour',
      'hours',
      'hr',
      'hrs',
      'an hour',
      'members',
      'people',
      'persons',
      'pages',
      'questions',
    ]) {
      reads('1/2 $word', []);
    }
    reads('submit 9/1', [jan(9)]);

    // "From" starts a range only when "to" comes straight after the day.
    reads('from 9th jan to 12th jan', [jan(9), jan(12)]);
    reads('from 2nd topic upload to drive', []);
    reads('from 2nd topic. send it to sir', []);
    reads('from 2nd topic\nreply to me', []);
    reads('from 3rd we have to submit', []);

    // A month on the first day of a range.
    reads('moved from 9th january to 12th', [jan(9), jan(12)]);
    reads('from 9 jan to 12th', [jan(9), jan(12)]);
    reads('from 30th january to 2nd', [jan(30), day(2, 2)]);
    reads('from jan 9 to 12th', [jan(9), jan(12)]);
    reads('from 20th march to 25th', [day(3, 20), day(3, 25)]);

    // The second day is the one nearest the first, earlier or later.
    reads('preponed from 15th to 12th', [jan(15), jan(12)]);
    reads('moved from 9th to 12th jan', [jan(9), jan(12)]);
    reads('from 5th to 3rd', [jan(5), day(2, 3)]);
    reads('from 20th to 25th', [jan(20), jan(25)]);
    reads('from 15th january to 12th', [jan(15), jan(12)]);
    reads('from 15th march to 12th', [day(3, 15), day(3, 12)]);
    reads('from 15th to 12th february', [day(2, 15), day(2, 12)]);

    // A range may start with any kind of date.
    // "preponed from 15th to 12th" is covered above.
    reads('preponed from 15/1 to 12th', [jan(15), jan(12)]);
    reads('preponed from 15th jan 2027 to 12th', [jan(15), jan(12)]);
    reads('from 9/1 to 12th', [jan(9), jan(12)]);
    for (final first in [
      'moved from 30/3',
      'from 30.3.2027',
      'from march 30, 2027',
      'from 30th march (tuesday)',
      'from 30th march,',
    ]) {
      reads('$first to 2nd', [day(3, 30), day(4, 2)]);
    }
    reads('from friday to 20th', [jan(8), jan(20)]);
    reads('from tomorrow to 12th', [jan(5), jan(12)]);
    reads('moved from tuesday 30 march to friday 2nd', [day(3, 30), day(4, 2)]);
    reads('moved from 3rd to 12th', [jan(3), jan(12)]);
    reads('from 2nd to 31st', [jan(2), jan(31)]);
    reads('from 9th to 12th of march', [day(3, 9), day(3, 12)]);
    reads('from 9th march till 12th', [day(3, 9), day(3, 12)]);
    reads('from 9th till 12th', [jan(9), jan(12)]);
    reads('from 9th (saturday) to 12th', [jan(9), jan(12)]);
    reads('from 9th to 12/3', [day(3, 9), day(3, 12)]);
    reads('from 15th feb to 30th', [day(2, 15)]);
    test('a weekday that disagrees with the first date of a range', () {
      expect(dates('from monday 30th march to 2nd', morning), [
        (jan(4), day(3, 30)),
        (day(4, 2), null),
      ]);
    });

    // A time between the first date and "to".
    reads('from 9th jan 5 pm to 12th', [jan(9, 1020), jan(12)]);
    reads('from friday 5 pm to 12th 6 pm', [jan(8, 1020), jan(12, 1080)]);
    reads('from 9th 5 pm till 12th', [jan(9, 1020), jan(12)]);
    reads('moved from 15th jan at 5pm to 12th', [jan(15, 1020), jan(12)]);
    reads('from friday at 5 pm to 12th', [jan(8, 1020), jan(12)]);
    reads('from 9th jan by 5 pm to 12th', [jan(9, 1020), jan(12)]);
    reads('from 9th jan (5 pm) to 12th', [jan(9, 1020), jan(12)]);
    reads('from 9th at 5 pm to 12th', [jan(9, 1020), jan(12)]);
    reads('from 9th (5 pm) to 12th', [jan(9, 1020), jan(12)]);
    reads('from 9th jan (by 5:30 pm) to 12th', [jan(9, 1050), jan(12)]);
    reads('moved from friday evening to 12th', [jan(8), jan(12)]);
    reads('from 9th jan morning 10 to 12th', [jan(9, 600), jan(12)]);

    // Punctuation before "to".
    for (final mark in ['-', '–', ';', ':', '->', '=>', '→']) {
      reads('moved from 15/1 $mark to 12th', [jan(15), jan(12)]);
      reads('moved from 15th $mark to 12th', [jan(15), jan(12)]);
    }

    // Without "from" or a word for a change, "to" may name who gets the work.
    reads('submit friday by 5 pm to 2nd group leader', [jan(8, 1020)]);
    reads('submit friday - to 2nd group leader', [jan(8)]);

    // An ordinal after "last date" and the like.
    reads('last date for fees is 10th', [jan(10)]);
    reads('due date 10th', [jan(10)]);
    reads('deadline: 10th', [jan(10)]);
    reads('last date is the 10th', [jan(10)]);
    reads('submission - 10th', [jan(10)]);
    reads('deadline for 2nd years is friday', [jan(8)]);
    reads('last date for 2nd assignment is friday', [jan(8)]);
    reads('last date over. 10th', []);
    for (final text in [
      'last date to submit the dbms lab record is 10th',
      'last date to submit assignment 2 is 10th',
      'deadline for assignment 1 is 10th',
      'deadline for 3rd years is 10th',
      'last date for 2nd sem fees is 10th',
      'last date for fees, 10th',
      'due date for 1st installment is 10th',
      'deadline for the 2nd phase was the 10th',
      'deadline :- 10th',
      'last date for fees of rs.500 is 10th',
      'last date for the unit 2.1 record is 10th',
    ]) {
      reads(text, [jan(10)]);
    }

    // An ordinal after any other word numbers the noun after it.
    for (final text in [
      'deadline for 2nd group is friday',
      'deadline for 1st and 2nd year is friday',
      'last date for 1st phase is friday',
      'submission of 2nd draft friday',
      'due date for 2nd term fees friday',
    ]) {
      reads(text, [jan(8)]);
    }
    reads('last date for fees is over! the 2nd group is ready', []);
    reads('is the deadline over?\n2nd group is ready', []);

    // In the same sentence: after a change word, "now" or "date", or last.
    reads('deadline extended to 10th', [jan(10)]);
    reads('deadline extended to the 10th for all', [jan(10)]);
    reads('deadline is now 10th', [jan(10)]);
    reads('deadline now 10th for all', [jan(10)]);
    reads('submission date 10th', [jan(10)]);
    reads('submission date 10th for all', [jan(10)]);
    reads('last date for fees 10th', [jan(10)]);
    reads('last date for fees 10th 5 pm', [jan(10, 1020)]);
    reads('last date for fees 10th at 5 pm. pay fast', [jan(10, 1020)]);
    reads('last date for fees 10th 🙏\npay fast', [jan(10)]);
    reads('deadline moved to 12th due to holiday', [jan(12)]);
    reads('submission postponed to 15th', [jan(15)]);
    reads('friday is the deadline for 2nd', [jan(8)]);
    reads('friday is the deadline for the 2nd', [jan(8)]);
    reads('friday is the deadline for 1st and 2nd', [jan(8)]);

    // A comma or dash after another ordinal makes a list.
    reads('last date for fees is 10th, 2nd installment on 15th', [
      jan(10),
      jan(15),
    ]);
    reads('deadline for 1st, 2nd and 3rd years is friday', [jan(8)]);
    reads('deadline for 1st-3rd groups is friday', [jan(8)]);
    reads('friday is the deadline for 1st, 2nd', [jan(8)]);
    reads('deadline for 2nd group - 10th', [jan(10)]);

    // A change word is enough without a deadline cue.
    reads('extended to 10th', [jan(10)]);
    reads('postponed to 12th', [jan(12)]);
    reads('exam shifted to the 12th due to rain', [jan(12)]);
    reads('test is now 12th', [jan(12)]);
    reads('moved 15th to 12th', [jan(15), jan(12)]);
    reads('moved 3rd to 12th', [jan(3), jan(12)]);
    for (final place in [
      'moved to 2nd floor',
      'shifted to 3rd hour',
      'moved to 2nd lab',
      'moved to 2nd building',
      'exam hall changed to 3rd room',
      'moved to 2nd slot',
      'postponed to 2nd round',
      'shifted to 2nd group',
      'moved to the 3rd section',
      'changed to 2nd unit',
      'extended to 2nd assignment',
      'changed 2nd question',
    ]) {
      reads(place, []);
    }

    // WhatsApp marks for bold, italic and struck text.
    reads('Last date is *10th*', [jan(10)]);
    reads('*Deadline:* 10th', [jan(10)]);
    reads('*Last date* for fees is _*10th*_', [jan(10)]);
    reads('*Friday*', [jan(8)]);
    reads('_8 Jan_', [jan(8)]);
    reads('submit by *9th*', [jan(9)]);
    reads('moved from ~9/1~ to *12th*', [jan(9), jan(12)]);
    reads('*8* jan', [jan(8)]);

    // The cue may end a line, with the day on the next.
    reads('Deadline:\n10th', [jan(10)]);
    reads('Last date:\n10th for all', [jan(10)]);
    reads('*Last date:*\n*10th*', [jan(10)]);
    reads('Deadline :- \r\nthe 10th', [jan(10)]);
    reads('Deadline:\n2nd group - friday', [jan(8)]);
    reads('Deadline over\n10th is a holiday', []);

    // A comma between the weekday and the week.
    reads('friday, next week', [jan(15)]);
    reads('last week, friday', []);
    reads('friday, last week', []);

    // A cue, or an ordinary next word, makes "may" the month.
    reads('exam 9 may', [day(5, 9)]);
    reads('assignment 9 may', [day(5, 9)]);
    reads('by 2 may submit the record', [day(5, 2)]);
    for (final cue in ['on', 'before', 'till', 'due']) {
      reads('$cue 2 may submit', [day(5, 2)]);
    }
    reads('2 may submit later', []);
    reads('2 may not come', []);

    // A kind of work after an ordinal blocks it only after "on".
    reads('by 9th record submission', [jan(9)]);
    reads('before 9th assignment submit pannunga', [jan(9)]);
    reads('till 9th assignment', [jan(9)]);
    reads('due 9th assignment', [jan(9)]);

    // "Batch" after a date is not a count of it.
    reads('submit before 9/1 batch 2', [jan(9)]);
    reads('batch 1/2 lab friday', [jan(8)]);
    reads('9/1 submit', [jan(9)]);

    // An ordinal after a cue but no link word, with words after it.
    for (final text in [
      'last date for fees 10th, pay fast',
      'last date for fees 10th so pay fast',
      'last date for fees 10th only',
      'last date for fees 10th da',
      'last date for fees 10th (without fine)',
      'deadline for assignment 10th, submit fast',
      'due date for record 10th please submit on time',
      'last date for fees 10th da, office is on 2nd floor',
    ]) {
      reads(text, [jan(10)]);
    }
    reads('last date for fees 10th 5 pm sharp', [jan(10, 1020)]);
    reads('submission of record 10th 2 pm lab', [jan(10, 840)]);
    reads('last date for fees 10th to 12th', [jan(10), jan(12)]);
    reads('last date for fees 10th - 12th', [jan(10)]);
    reads('last date for fees 10th, 2nd installment on 15th', [
      jan(10),
      jan(15),
    ]);
    reads('last date for fees 10th for A batch, exam on friday', [
      jan(10),
      jan(8),
    ]);

    // Another date in the sentence does not hide a day that ends its clause.
    reads('last date for fees 10th, exam on friday', [jan(10), jan(8)]);
    reads('last date for fees - 10th, exam on friday', [jan(10), jan(8)]);
    reads('last date for fees, 10th, exam on friday', [jan(10), jan(8)]);
    reads('last date :- 10th only, exam on friday', [jan(10), jan(8)]);
    reads('exam friday, last date for fees - 10th', [jan(8), jan(10)]);
    reads('last date - 10th only, exam on friday', [jan(10), jan(8)]);
    reads('last date - 10th only, exam on 12th', [jan(10), jan(12)]);
    reads('exam friday, last date - 10th only', [jan(8), jan(10)]);
    for (final time in ['at 5 pm', 'by 5 pm', '5 pm']) {
      reads('exam friday, last date for fees 10th $time', [
        jan(8),
        jan(10, 1020),
      ]);
    }
    reads('exam friday, last date for fees 10th evening', [jan(8), jan(10)]);
    for (final closing in [
      'only',
      'da',
      'so pay fast',
      'please pay',
      'pls pay',
      'pay fast',
      'submit fast',
      'sharp',
    ]) {
      reads('last date for fees 10th $closing, exam on friday', [
        jan(10),
        jan(8),
      ]);
    }
    reads('last date for fees 10th 5 pm sharp, exam on friday', [
      jan(10, 1020),
      jan(8),
    ]);
    reads('last date - 10th pay before friday', [jan(10), jan(8)]);
    reads('last date is 8 jan, 2nd only later', [jan(8)]);

    // It does hide an ordinal that may count something.
    reads('last date for fees, 2nd lot friday', [jan(8)]);
    reads('last date for fees, 2nd lot is 10th', [jan(10)]);
    for (final years in [
      '2nd, 3rd',
      '2nd & 3rd',
      '2nd/3rd',
      '2nd, 3rd and 4th',
    ]) {
      reads('deadline for cse $years year is friday', [jan(8)]);
    }
    reads('deadline for 2nd group, 3rd group is friday', [jan(8)]);
    for (final years in ['2nd-year', '2nd & final year', '2nd/final year']) {
      reads('deadline for cse $years is friday', [jan(8)]);
    }
    reads('last date for B.Tech 2nd-year fees is 10th', [jan(10)]);
    reads('deadline for cse 2nd-year is over', []);
    reads('last date for fees 10th-pay fast', [jan(10)]);
    reads('last date for fees 10th & 12th', [jan(10)]);
    reads('last date for fees 10th -pay fast, exam on friday', [
      jan(10),
      jan(8),
    ]);

    // After a comma and an earlier date.
    reads('record submission on 8/1, 2nd group on 11/1', [jan(8), jan(11)]);
    reads('last date for fees is 8 jan, 2nd installment 15 jan', [
      jan(8),
      jan(15),
    ]);
    reads('last date for exam fees 8 jan, 2nd installment later', [jan(8)]);
    reads('last date for fees is 8 jan, 2nd, hurry', [jan(8)]);
    reads('record submission tomorrow, 2nd group friday', [jan(5), jan(8)]);
    reads('record submission friday, 2nd group monday 11 jan', [
      jan(8),
      jan(11),
    ]);

    // After a change word, the month already named goes on.
    reads('exam on 3rd feb postponed to 5th', [day(2, 3), day(2, 5)]);
    reads('test on 10th feb is postponed to 12th', [day(2, 10), day(2, 12)]);
    reads('last date 10th feb extended to 15th', [day(2, 10), day(2, 15)]);
    reads('exam on 30th march postponed to 2nd', [day(3, 30), day(4, 2)]);
    reads('exam on 10/2 preponed to 5th', [day(2, 10), day(2, 5)]);
    reads('exam on 15th march preponed to 28th', [day(3, 15), day(2, 28)]);
    reads('exam on 30th march preponed to 5th', [day(3, 30), day(3, 5)]);
    reads('exam on 10th feb. test postponed to 12th', [day(2, 10), jan(12)]);
    reads('test on 10th feb, postponed to 12th', [day(2, 10), day(2, 12)]);
    // Not when another task stands between.
    reads('exam on 10 feb, assignment postponed to 12th', [
      day(2, 10),
      jan(12),
    ]);
    reads('exam on 10 feb, slip test postponed to 12th', [day(2, 10), jan(12)]);
    reads('exam on 10 feb, record last date extended to 12th', [
      day(2, 10),
      jan(12),
    ]);
    // Not a month that was only worked out, nor a day already gone.
    reads('last date was 3rd, extended to 12th', [day(2, 3), jan(12)]);
    reads('exam on 3rd feb preponed to 30th', [day(2, 3), jan(30)]);
    reads('last date 28 dec extended to 30th', [
      DueDate(day: DateTime(2026, 12, 28), minuteOfDay: null),
      jan(30),
    ]);

    // Only filler words may stand between, or the month is another task's.
    for (final text in [
      'exam starts 10 feb, deadline extended to 12th',
      'exam on 10 feb, class shifted to 12th',
      'fees last date 10 feb, lab moved to 12th',
      'exam on 10 feb, 2nd test postponed to 12th',
    ]) {
      reads(text, [day(2, 10), jan(12)]);
    }
    for (final filler in [
      'has been',
      'have been',
      'was',
      'got',
      'will be',
      '(wednesday) is now',
    ]) {
      reads('test on 10th feb $filler postponed to 12th', [
        day(2, 10),
        day(2, 12),
      ]);
    }
    test('a time between the old date and the change word', () {
      expect(dates('test on 10th feb 5 pm is postponed to 12th', morning), [
        (DueDate(day: DateTime(2027, 2, 10), minuteOfDay: 1020), null),
        (day(2, 12), null),
      ]);
    });

    // Only a delay must move forward.
    reads('exam on 28 jan changed to 10th', [jan(28), jan(10)]);
    reads('exam on 28 jan is now 10th', [jan(28), jan(10)]);
    reads('exam on 30th march moved to 2nd', [day(3, 30), day(3, 2)]);
    reads('exam on 28 jan changed to 2nd', [jan(28), day(2, 2)]);
    for (final delay in ['postponed', 'extended', 'pushed']) {
      reads('exam on 28 jan $delay to 10th', [jan(28), day(2, 10)]);
      reads('exam on 10th feb $delay to 5th', [day(2, 10), day(3, 5)]);
    }

    // A second, later day after a comma or dash.
    reads('last date for fees 10 jan, 12th with fine', [jan(10), jan(12)]);
    reads('last date for fees 8/1 - 12th with fine', [jan(8), jan(12)]);
    reads('last date for fees 10 jan, 12th', [jan(10), jan(12)]);
    reads('fees last date 8th without fine, 12th with fine', [jan(8), jan(12)]);
    reads('last date for fees is 8 jan, 12th group later', [jan(8)]);

    // Words after the day, with another date in the sentence.
    for (final words in ['guys', 'kindly pay']) {
      reads('last date for fees 10th $words, exam on friday', [
        jan(10),
        jan(8),
      ]);
    }
    reads('last date for fees 10th guys, exam on 12th', [jan(10), jan(12)]);
    reads('assignment due tomorrow, last date for fees 10th without fine', [
      jan(5),
      jan(10),
    ]);

    // More nouns that an ordinal numbers.
    for (final noun in [
      'installment',
      'copy',
      'draft',
      'term',
      'cabin',
      'hall',
      'row',
    ]) {
      reads('moved to 2nd $noun', []);
    }
    reads('on 10th hall tickets will be given', [jan(10)]);
    // Straight after "by", "on" or "before" it is the day all the same.
    for (final text in [
      'pay by 10th term fees',
      'by 10th draft submission',
      'before the 10th copy the record',
      'on 10th term fees must be paid',
    ]) {
      reads(text, [jan(10)]);
    }
    reads('last date for paying 2nd installment is friday', [jan(8)]);
    for (final text in [
      'last date for fees is 10th term fees',
      'extended to 10th term fees',
      'postponed to the 10th term fees',
      'due 10th term fees',
      'till 10th term fees can be paid',
    ]) {
      reads(text, [jan(10)]);
    }
    reads('last date 2nd installment is friday', [jan(8)]);
    reads('deadline: 2nd installment friday', [jan(8)]);
    reads('exam friday morning 10 hall 2', [jan(8, 600)]);

    // "Upto" and "pushed".
    reads('extended upto 10th', [jan(10)]);
    reads('extended up to 10th', [jan(10)]);
    reads('exam pushed to 12th', [jan(12)]);
    reads('exam on 3rd feb pushed to 5th', [day(2, 3), day(2, 5)]);
    reads('exam friday upto 2nd topic', [jan(8)]);

    // The cue's line may say more before its colon.
    for (final line in ['Last date for fees:', 'Submission date:']) {
      reads('$line\n10th', [jan(10)]);
      reads('$line\n- 10th', [jan(10)]);
    }
    reads('Deadline for records:\n- 2nd group friday', [jan(8)]);
    // Unless it already has the date.
    reads('Record submission tomorrow in this order:\n1st CSE A\n2nd CSE B', [
      jan(5),
    ]);
    reads('Submission is on friday, order:\n1st CSE A', [jan(8)]);
    reads('exam friday, last date for fees:\n10th', [jan(8), jan(10)]);

    // A point inside a sentence.
    reads('last date for B.Tech fees is 10th', [jan(10)]);
    reads('last date to pay Rs. 500 is 10th', [jan(10)]);
    reads('last date for B.Tech fees 10th, exam on friday', [jan(10), jan(8)]);
    reads('last date over.the 10th is a holiday', []);
  });

  group('extendByDays', () {
    test('reads the number of days', () {
      for (final text in [
        'deadline extended by 2 days',
        'extended by another 2 days',
        '2 days extension',
        'date extend 2 days',
      ]) {
        expect(reader.extendByDays(text), 2, reason: text);
      }
      expect(reader.extendByDays('extended by 1 day'), 1);
      expect(reader.extendByDays('preponed by 2 days'), -2);
      expect(reader.extendByDays('preponed by one week'), -7);
    });

    test('reads weeks and number words', () {
      for (final (text, days) in [
        ('extended by one week', 7),
        ('extended by a week', 7),
        ('extended by 1 week', 7),
        ('extended by one day', 1),
        ('extended by two days', 2),
        ('extended by 2 weeks', 14),
        ('one week extension', 7),
      ]) {
        expect(reader.extendByDays(text), days, reason: text);
      }
      for (final text in [
        'extended by one to two weeks',
        'extra week extension',
        'no extension by one week',
      ]) {
        expect(reader.extendByDays(text), isNull, reason: text);
      }
    });

    test('is null otherwise', () {
      for (final text in [
        'submit in 2 days',
        'no extension, only 2 days left',
        'no extension for 2 days',
        'extended to friday',
      ]) {
        expect(reader.extendByDays(text), isNull, reason: text);
      }
    });
  });
}
