/// Whole chats, from the text of an export to the list and the questions. Uses
/// only what the package exports.
library;

import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

final _lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());

List<ChatMessage> _parse(String export) =>
    parseExport(export, groupId: 'class', dayFirst: true).messages;

ReplayResult _replay(List<ChatMessage> messages) => replay(
  messages: messages,
  edits: const [],
  subjects: const [
    Subject(name: 'DBMS', aliases: ['database']),
    Subject(name: 'OS', aliases: ['operating systems']),
    Subject(name: 'Maths', aliases: []),
  ],
  lexicon: _lexicon,
);

ReplayResult _import(String export) =>
    _replay(mergeMessages(const [], _parse(export)));

/// A day of January 2027, with the time when there is one.
String _day(DueDate due) {
  expect((due.day.year, due.day.month), (2027, 1));
  final minute = due.minuteOfDay;
  if (minute == null) return '${due.day.day}';
  return '${due.day.day} at ${minute ~/ 60}:'
      '${(minute % 60).toString().padLeft(2, '0')}';
}

/// "title: day", the status and flags if any, and the days to remind of when
/// there are more than one.
List<String> _list(ReplayResult result) => [
  for (final d in result.deadlines)
    [
      '${d.title}: ${_day(d.due)}',
      if (d.status != DeadlineStatus.open) d.status.name,
      for (final flag in d.flags) flag.name,
      if (d.reminderDates.length > 1)
        'remind ${d.reminderDates.map(_day).join(' and ')}',
    ].join(', '),
];

/// "kind: titles", then the dates to choose from.
List<String> _questions(ReplayResult result) => [
  for (final q in result.questions)
    [
      '${q.kind.name}: ${[for (final id in q.deadlineIds) result.deadlines.singleWhere((d) => d.id == id).title].join(' or ')}',
      if (q.proposed case final date?) _day(date),
      if (q.alternative case final date?) _day(date),
      ?q.subjectWord,
    ].join(', '),
];

/// Everything an app shows or stores.
List<Object?> _everything(ReplayResult result) => [
  for (final d in result.deadlines)
    [
      d.id,
      d.title,
      d.due,
      d.status,
      d.flags,
      d.reminderDates,
      d.messageIds,
      d.revision,
      [for (final h in d.history) '${h.messageId} ${h.from} ${h.to}'],
    ],
  ...result.questions,
];

// The 4th of January 2027 is a Monday.

const _week = '''
04/01/27, 9:02 am - Messages and calls are end-to-end encrypted.
04/01/27, 9:02 am - Arun: Good morning all
04/01/27, 9:05 am - Arun: Deadlines this week:
1. DBMS assignment 2 - Wednesday
2. OS record - Thursday
04/01/27, 9:20 am - Priya: ok thanks da
04/01/27, 9:20 am - Bala: Is the assignment really on Wednesday?
04/01/27, 2:00 pm - Bala: I heard OS record is moved to Friday
05/01/27, 8:10 pm - Priya: DBMS assgn Friday ku maathitanga
05/01/27, 8:10 pm - Bala: super
05/01/27, 8:12 pm - Chitra: Yes extended to Friday
05/01/27, 9:00 pm - Chitra: OS record is not extended to Friday
06/01/27, 9:00 am - Arun: DBMS quiz friday, dont forget OS record
''';

const _dispute = '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 6 Jan
04/01/27, 9:00 pm - Priya: DBMS assignment 2 extended to Friday
05/01/27, 10:00 pm - Bala: 8 Jan is wrong for DBMS assignment 2. No extension
''';

void main() {
  void chat(
    String name,
    String export, {
    required List<String> list,
    List<String> questions = const [],
  }) => test(name, () {
    final result = _import(export);
    expect(_list(result), list);
    expect(_questions(result), questions);
  });

  chat(
    'a list of two, a question, hearsay, a change and a reminder',
    _week,
    list: [
      'OS record: 7, remind 7 and 8',
      'DBMS assignment 2: 8',
      'DBMS quiz: 8',
    ],
    questions: ['newOrChange: OS record, 8'],
  );

  chat(
    'a quiz that moves without its subject asks',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on Thursday, OS record due Friday
05/01/27, 6:00 pm - Priya: Quiz moved to Monday
05/01/27, 6:05 pm - Bala: which quiz?
''',
    list: ['DBMS quiz: 7, remind 7 and 11', 'OS record: 8'],
    questions: ['whichDeadline: DBMS quiz, 11'],
  );

  chat(
    'the subject answers which quiz moved',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on Thursday, OS record due Friday
05/01/27, 6:00 pm - Priya: Quiz moved to Monday
05/01/27, 6:05 pm - Bala: which quiz?
05/01/27, 6:06 pm - Priya: DBMS quiz moved to Monday
''',
    list: ['OS record: 8', 'DBMS quiz: 11'],
  );

  chat(
    'a postponement with the new date on the next line',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 6 Jan
04/01/27, 7:30 pm - Priya: Sir told now
DBMS assignment 2 postponed
New date: 15 Jan
04/01/27, 7:31 pm - Bala: Yes postponed to 15 Jan
''',
    list: ['DBMS assignment 2: 15'],
  );

  chat(
    'a postponement whose date comes a day later',
    '''
04/01/27, 9:00 am - Arun: OS record due 7 Jan
05/01/27, 9:00 am - Priya: OS record postponed, date later
''',
    list: ['OS record: 7, postponedNoDate'],
  );

  chat(
    'a practical that is off does not cancel the exam',
    '''
04/01/27, 9:00 am - Arun: DBMS exam on 11 Jan 10 am
05/01/27, 5:00 pm - Priya: No practicals tomorrow
05/01/27, 5:01 pm - Priya: DBMS practical cancelled
05/01/27, 5:02 pm - Bala: Exam also ah?
05/01/27, 5:03 pm - Priya: No, exam is on 11 Jan only
''',
    list: ['DBMS exam: 11 at 10:00'],
    questions: ['whichDeadline: DBMS exam'],
  );

  chat(
    'hearsay first, then the real news',
    '''
04/01/27, 9:00 am - Arun: OS record submit by Wednesday
04/01/27, 1:00 pm - Bala: I heard OS record is extended to Monday
04/01/27, 1:02 pm - Priya: maybe, not sure
04/01/27, 6:00 pm - Arun: OS record extended to Friday, sir confirmed
''',
    list: ['OS record: 8'],
  );

  chat(
    'hearsay alone changes nothing',
    '''
04/01/27, 9:00 am - Arun: OS record submit by Wednesday
04/01/27, 1:00 pm - Bala: I heard OS record is extended to Friday
04/01/27, 1:05 pm - Priya: Friday ah?
''',
    list: ['OS record: 6'],
  );

  chat(
    'Tanglish: a move that someone denies',
    '''
04/01/27, 9:00 am - Arun: OS record naalaikku submit pannanum
04/01/27, 9:05 am - Bala: Extension irukka?
04/01/27, 6:00 pm - Priya: OS record 8 Jan ku thalli vechutanga
04/01/27, 6:01 pm - Bala: aama Friday ku maathitanga
04/01/27, 6:05 pm - Chitra: OS record extended to 8 Jan illa
''',
    list: ['OS record: 8, remind 5 and 8'],
    questions: ['conflict: OS record, 5, 8'],
  );

  chat(
    'a date called wrong a day after the move',
    _dispute,
    list: ['DBMS assignment 2: 8, remind 6 and 8'],
    questions: ['conflict: DBMS assignment 2, 6, 8'],
  );

  chat(
    'a cancellation that someone denies',
    '''
04/01/27, 9:00 am - Arun: DBMS practical tomorrow 10 am
04/01/27, 9:30 am - Priya: DBMS practical cancel aagiduchu
04/01/27, 6:00 pm - Bala: DBMS lab is not cancelled
''',
    list: ['DBMS practical: 5 at 10:00, cancelled'],
    questions: ['conflict: DBMS practical'],
  );

  group('imported again', () {
    for (final (name, export) in [('week', _week), ('dispute', _dispute)]) {
      final all = _parse(export);
      final expected = _everything(_replay(mergeMessages(const [], all)));

      test('twice gives the same: $name', () {
        final once = mergeMessages(const [], all);
        final twice = mergeMessages(once, _parse(export));
        expect(_everything(_replay(twice)), expected);
      });

      test('in overlapping halves, in any order, gives the same: $name', () {
        for (var cut = 1; cut < all.length; cut++) {
          final early = all.sublist(0, cut + 1);
          final late = all.sublist(cut);
          for (final (a, b) in [(early, late), (late, early)]) {
            final merged = mergeMessages(mergeMessages(const [], a), b);
            expect(_everything(_replay(merged)), expected, reason: 'at $cut');
          }
        }
      });
    }
  });
}
