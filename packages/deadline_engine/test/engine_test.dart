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

  chat(
    'the sender corrects a date: sorry',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: Sorry its 7 Jan
04/01/27, 9:10 am - Bala: ok
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date: star',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: *7 Jan
04/01/27, 9:10 am - Bala: ok
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date: word',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: Correction: 7 Jan
04/01/27, 9:10 am - Bala: ok
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date: not',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: 7 Jan, not 8 Jan
04/01/27, 9:10 am - Bala: ok
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date: weekday',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: sorry, Thursday
04/01/27, 9:10 am - Bala: ok
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date: due',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: Sorry, due 7 Jan
04/01/27, 9:10 am - Bala: ok
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date in the same minute',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:00 am - Arun: Sorry its 7 Jan
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a date in the same message',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan. Sorry, 7 Jan
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'the sender corrects a move in the same minute',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
05/01/27, 9:00 am - Arun: DBMS assignment 2 extended to 12 Jan
05/01/27, 9:00 am - Arun: Sorry its 11 Jan
''',
    list: ['DBMS assignment 2: 8, remind 8 and 11 and 12'],
    questions: ['conflict: DBMS assignment 2, 11, 12'],
  );

  chat(
    'the sender corrects a date and the time stays',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz friday 2 pm
04/01/27, 9:01 am - Arun: Sorry, Thursday
''',
    list: ['DBMS quiz: 7 at 14:00'],
  );

  chat(
    'the sender corrects only the time',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz friday 2 pm
04/01/27, 9:01 am - Arun: Sorry, 1 pm
''',
    list: ['DBMS quiz: 8 at 13:00'],
  );

  chat(
    'the sender corrects to a later date',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: Sorry, 9 Jan
''',
    list: ['DBMS assignment 2: 8, remind 8 and 9'],
    questions: ['whichDate: DBMS assignment 2, 8, 9'],
  );

  chat(
    'a correction is about the last deadline of its sender',
    '''
04/01/27, 9:00 am - Arun: OS record due 8 Jan
04/01/27, 9:01 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:02 am - Priya: Maths quiz on 9 Jan
04/01/27, 9:03 am - Arun: Sorry, 7 Jan
''',
    list: ['DBMS assignment 2: 7', 'OS record: 8', 'Maths quiz: 9'],
  );

  chat(
    'a correction after a repeat of a known date',
    '''
04/01/27, 9:00 am - Arun: OS record due 8 Jan
04/01/27, 9:01 am - Priya: DBMS assignment 2 due 8 Jan
04/01/27, 9:02 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:03 am - Arun: Sorry, 7 Jan
''',
    list: ['DBMS assignment 2: 7', 'OS record: 8'],
  );

  chat(
    'a correction after a message with several deadlines',
    '''
04/01/27, 9:00 am - Arun: OS record due 9 Jan. DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: Sorry, 7 Jan
''',
    list: [
      'DBMS assignment 2: 8, remind 7 and 8',
      'OS record: 9, remind 7 and 9',
    ],
    questions: ['whichDeadline: OS record or DBMS assignment 2, 7'],
  );

  chat(
    'a correction that names the wrong date of one of several',
    '''
04/01/27, 9:00 am - Arun: OS record due 9 Jan. DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: 7 Jan, not 8 Jan
''',
    list: ['DBMS assignment 2: 7', 'OS record: 9'],
  );

  chat(
    'someone else corrects a date',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Priya: No, 6 Jan only
''',
    list: ['DBMS assignment 2: 8, remind 6 and 8'],
    questions: ['whichDate: DBMS assignment 2, 6, 8'],
  );

  chat(
    'someone else calls a date wrong and gives another',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Priya: Wrong da, 6 Jan only
''',
    list: ['DBMS assignment 2: 8, remind 6 and 8'],
    questions: ['whichDate: DBMS assignment 2, 6, 8'],
  );

  chat(
    'someone else agrees with a date',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Priya: Yeah its on friday
''',
    list: ['DBMS assignment 2: 8'],
  );

  chat(
    'an answer about something else than the last deadline',
    '''
04/01/27, 8:00 am - Arun: OS viva on 12 Jan
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Priya: Its on friday
''',
    list: ['DBMS assignment 2: 8', 'OS viva: 12, remind 8 and 12'],
    questions: ['whichDate: OS viva, 8, 12'],
  );

  chat(
    'an answer about something nobody knows',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Priya: Its on friday
''',
    list: ['DBMS assignment 2: 8'],
    questions: ['newOrChange: , 8'],
  );

  chat(
    'a date without an apology corrects nothing',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Arun: 7 Jan
04/01/27, 9:02 am - Arun: Sorry I will come on Thursday
''',
    list: ['DBMS assignment 2: 8'],
  );

  chat(
    'a correction with nothing to correct',
    '''
04/01/27, 9:01 am - Arun: Sorry, due 7 Jan
''',
    list: [],
    questions: ['newOrChange: , 7'],
  );

  for (final said in [
    'Apparently OS record is moved to Monday',
    'Looks like OS record is moved to Monday',
    'OS record Monday ku maathitanga nu soldranga',
    'My friend said OS record is extended to Monday',
  ]) {
    chat(
      'a rumour changes nothing: $said',
      '''
04/01/27, 9:00 am - Arun: OS record due Friday
05/01/27, 9:00 am - Bala: $said
''',
      list: ['OS record: 8'],
    );
  }

  chat(
    'a seminar that moves',
    '''
04/01/27, 9:00 am - Arun: DBMS seminar on Friday
05/01/27, 10:00 am - Priya: DBMS seminar moved to 11 Jan
''',
    list: ['DBMS seminar: 11'],
  );

  chat(
    'a seminar that moves, named without its subject',
    '''
04/01/27, 9:00 am - Arun: DBMS seminar on Friday
05/01/27, 10:00 am - Priya: Seminar moved to Thursday
''',
    list: ['DBMS seminar: 8, remind 7 and 8'],
    questions: ['whichDeadline: DBMS seminar, 7'],
  );

  chat(
    'a seminar that is cancelled',
    '''
04/01/27, 9:00 am - Arun: DBMS seminar on Friday
04/01/27, 9:05 am - Arun: DBMS quiz on Friday
05/01/27, 10:00 am - Priya: DBMS seminar cancelled
''',
    list: ['DBMS seminar: 8, cancelled', 'DBMS quiz: 8'],
  );

  chat(
    'a seminar that gets its hour',
    '''
04/01/27, 9:00 am - Arun: DBMS seminar on Friday
05/01/27, 9:00 am - Priya: DBMS seminar at 11 am
''',
    list: ['DBMS seminar: 8 at 11:00'],
  );

  chat(
    'two internal assessments',
    '''
04/01/27, 9:00 am - Arun: OS IA 1 on Friday
04/01/27, 9:05 am - Arun: OS internal assessment 2 on 20 Jan
05/01/27, 9:00 am - Priya: OS IA 2 moved to 22 Jan
''',
    list: ['OS exam 1: 8', 'OS exam 2: 22'],
  );

  for (final said in [
    'DBMS assignment 2 moved from 6 Jan to 8 Jan is fake',
    'DBMS assignment 2 extended to 8 Jan. That is fake',
    'DBMS assignment 2 extended to 8 Jan. Its wrong',
    'DBMS assignment 2 8 Jan thappu da',
  ]) {
    chat(
      'news called wrong changes nothing: $said',
      '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 6 Jan
04/01/27, 9:05 am - Bala: $said
''',
      list: ['DBMS assignment 2: 6'],
    );
    chat(
      'news called wrong asks after the move: $said',
      '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 6 Jan
04/01/27, 9:02 am - Priya: DBMS assignment 2 extended to 8 Jan
04/01/27, 9:05 am - Bala: $said
''',
      list: ['DBMS assignment 2: 8, remind 6 and 8'],
      questions: ['conflict: DBMS assignment 2, 6, 8'],
    );
  }

  chat(
    'a quiz preponed by some days',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on friday 2 pm
04/01/27, 10:00 am - Priya: DBMS quiz preponed by 2 days
''',
    list: ['DBMS quiz: 6 at 14:00'],
  );

  chat(
    'a quiz advanced by some days',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on friday
04/01/27, 10:00 am - Priya: DBMS quiz advanced by 2 days
''',
    list: ['DBMS quiz: 6'],
  );

  chat(
    'the same prepone passed on by someone else',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 14 Jan
04/01/27, 10:00 am - Priya: DBMS quiz preponed by 2 days
04/01/27, 10:05 am - Bala: DBMS quiz preponed by 2 days
''',
    list: ['DBMS quiz: 12, remind 10 and 12'],
    questions: ['whichDate: DBMS quiz, 10, 12'],
  );

  chat(
    'the same prepone said again by its sender',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 14 Jan
04/01/27, 10:00 am - Priya: DBMS quiz preponed by 2 days
04/01/27, 10:05 am - Priya: DBMS quiz preponed by 2 days
''',
    list: ['DBMS quiz: 12'],
  );

  chat(
    'a quiz preponed to a day that is over asks',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz tomorrow
04/01/27, 10:00 am - Priya: DBMS quiz preponed by 2 days
''',
    list: ['DBMS quiz: 5'],
    questions: ['whichDate: DBMS quiz, 5'],
  );

  chat(
    'a prepone that may be about two quizzes',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on friday
04/01/27, 9:05 am - Arun: OS quiz on 14 Jan
04/01/27, 10:00 am - Priya: Quiz preponed by 2 days
''',
    list: ['DBMS quiz: 8', 'OS quiz: 14'],
    questions: ['whichDeadline: DBMS quiz or OS quiz'],
  );

  for (final said in [
    'DBMS assignment 2 not extended to 14 Jan, Thursday only',
    'DBMS assignment 2 extended to 14 Jan illa, Thursday only',
  ]) {
    chat(
      'a refused move leaves the day that is due: $said',
      '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 7 Jan
05/01/27, 9:00 am - Priya: $said
''',
      list: ['DBMS assignment 2: 7'],
    );
    chat(
      'a refused move that is in the list asks: $said',
      '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 7 Jan
05/01/27, 9:00 am - Bala: DBMS assignment 2 extended to 14 Jan
05/01/27, 9:05 am - Priya: $said
''',
      list: ['DBMS assignment 2: 14, remind 7 and 14'],
      questions: ['conflict: DBMS assignment 2, 7, 14'],
    );
    chat(
      'a refused move of a deadline announced for later asks: $said',
      '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 14 Jan
05/01/27, 9:00 am - Priya: $said
''',
      list: ['DBMS assignment 2: 14, remind 7 and 14'],
      questions: ['conflict: DBMS assignment 2, 7, 14'],
    );
    chat(
      'a refused move of work nobody knows asks: $said',
      '''
05/01/27, 9:00 am - Priya: $said
''',
      list: [],
      questions: ['newOrChange: , 7'],
    );
  }

  chat(
    'a quiz to submit before some time may be meant for today',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 7 Jan
04/01/27, 10:00 am - Priya: Submit DBMS quiz before 3 pm
''',
    list: ['DBMS quiz: 7 at 15:00, remind 4 at 15:00 and 7 at 15:00'],
    questions: ['whichDate: DBMS quiz, 4 at 15:00, 7 at 15:00'],
  );

  chat(
    'someone who only denied a move corrects no date',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 10:00 am - Bala: No extension for DBMS assignment 2
04/01/27, 10:01 am - Bala: Sorry, 7 Jan
''',
    list: ['DBMS assignment 2: 8, remind 7 and 8'],
    questions: ['whichDate: DBMS assignment 2, 7, 8'],
  );

  chat(
    'a time leaves an open question about an earlier date',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 12 Jan
04/01/27, 10:00 am - Priya: DBMS quiz moved to 14 Jan
04/01/27, 10:05 am - Bala: DBMS quiz is not extended to 14 Jan
05/01/27, 8:00 pm - Priya: DBMS quiz is at 3 pm in LH2
''',
    list: ['DBMS quiz: 14, remind 12 and 14 at 15:00 and 14'],
    questions: [
      'conflict: DBMS quiz, 12, 14',
      'whichDate: DBMS quiz, 14 at 15:00, 14',
    ],
  );

  chat(
    'a prepone leaves an open question about an earlier date',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 12 Jan
04/01/27, 10:00 am - Priya: DBMS quiz moved to 14 Jan
04/01/27, 10:05 am - Bala: DBMS quiz is not extended to 14 Jan
05/01/27, 8:00 pm - Priya: DBMS quiz preponed by 1 day
''',
    list: ['DBMS quiz: 14, remind 12 and 13 and 14'],
    // One question holds all three dates.
    questions: ['conflict: DBMS quiz, 12, 14'],
  );

  chat(
    'a correction leaves an open question about an earlier date',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 12 Jan
04/01/27, 10:00 am - Priya: DBMS quiz moved to 14 Jan
04/01/27, 10:05 am - Bala: DBMS quiz is not extended to 14 Jan
05/01/27, 8:00 am - Priya: Sorry, 13 Jan
''',
    list: ['DBMS quiz: 14, remind 12 and 13 and 14'],
    questions: ['conflict: DBMS quiz, 12, 14', 'whichDate: DBMS quiz, 13, 14'],
  );

  chat(
    'a correction leaves an open question about an earlier hour',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 12 Jan
04/01/27, 10:00 am - Bala: Time changed to 3 pm
04/01/27, 10:05 am - Arun: Sorry, 5 pm
''',
    list: ['DBMS quiz: 12, remind 12 at 15:00 and 12 at 17:00 and 12'],
    questions: [
      'whichDeadline: DBMS quiz, 12 at 15:00',
      'whichDate: DBMS quiz, 12 at 17:00, 12',
    ],
  );

  chat(
    'a question about unknown work does not take a correction: Sorry its 7 Jan',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Arun: Sorry its 7 Jan
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'a question about unknown work does not take a correction: *7 Jan',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Arun: *7 Jan
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'a question about unknown work does not take a correction: 7 Jan, not 8 Jan',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Arun: 7 Jan, not 8 Jan
''',
    list: ['DBMS assignment 2: 7'],
  );

  chat(
    'a question about unknown work does not take a denial',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Priya: Wrong da, 6 Jan only
''',
    list: ['DBMS assignment 2: 8, remind 6 and 8'],
    questions: ['whichDate: DBMS assignment 2, 6, 8'],
  );

  chat(
    'a question about known work does not take a correction: Sorry its 7 Jan',
    '''
04/01/27, 8:00 am - Arun: OS viva on 12 Jan
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Arun: Sorry its 7 Jan
''',
    list: ['DBMS assignment 2: 7', 'OS viva: 12'],
  );

  chat(
    'a question about known work does not take a correction: *7 Jan',
    '''
04/01/27, 8:00 am - Arun: OS viva on 12 Jan
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Arun: *7 Jan
''',
    list: ['DBMS assignment 2: 7', 'OS viva: 12'],
  );

  chat(
    'a question about known work does not take a correction: 7 Jan, not 8 Jan',
    '''
04/01/27, 8:00 am - Arun: OS viva on 12 Jan
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Arun: 7 Jan, not 8 Jan
''',
    list: ['DBMS assignment 2: 7', 'OS viva: 12'],
  );

  chat(
    'a question about known work does not take a denial',
    '''
04/01/27, 8:00 am - Arun: OS viva on 12 Jan
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
04/01/27, 9:01 am - Bala: When is OS viva?
04/01/27, 9:02 am - Priya: Wrong da, 6 Jan only
''',
    list: ['DBMS assignment 2: 8, remind 6 and 8', 'OS viva: 12'],
    questions: ['whichDate: DBMS assignment 2, 6, 8'],
  );

  chat(
    'a day put right in its own message, nothing known: DBMS quiz friday. That is wrong. Its on thursday',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz friday. That is wrong. Its on thursday
''',
    list: [],
    questions: ['newOrChange: , 7'],
  );

  chat(
    'a day put right in its own message, the quiz known: DBMS quiz friday. That is wrong. Its on thursday',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on Friday
04/01/27, 9:30 am - Arun: DBMS quiz friday. That is wrong. Its on thursday
''',
    list: ['DBMS quiz: 7'],
  );

  chat(
    'a day put right in its own message, other work known: DBMS quiz friday. That is wrong. Its on thursday',
    '''
04/01/27, 9:00 am - Arun: OS record due 11 Jan
04/01/27, 9:30 am - Arun: DBMS quiz friday. That is wrong. Its on thursday
''',
    list: ['OS record: 11'],
    questions: ['newOrChange: , 7'],
  );

  chat(
    'a day put right in its own message, nothing known: DBMS quiz friday. Wrong, thursday',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz friday. Wrong, thursday
''',
    list: ['DBMS quiz: 7'],
  );

  chat(
    'a day put right in its own message, the quiz known: DBMS quiz friday. Wrong, thursday',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on Friday
04/01/27, 9:30 am - Arun: DBMS quiz friday. Wrong, thursday
''',
    list: ['DBMS quiz: 7'],
  );

  chat(
    'a day put right in its own message, other work known: DBMS quiz friday. Wrong, thursday',
    '''
04/01/27, 9:00 am - Arun: OS record due 11 Jan
04/01/27, 9:30 am - Arun: DBMS quiz friday. Wrong, thursday
''',
    list: ['DBMS quiz: 7', 'OS record: 11'],
  );

  chat(
    'a correction of a deadline that is over already asks',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 4 Jan 2 pm
04/01/27, 8:00 pm - Arun: Sorry its 7 Jan
''',
    list: ['DBMS quiz: 4 at 14:00'],
    questions: ['newOrChange: , 7'],
  );

  chat(
    'a correction of a deadline that is cancelled asks',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz on 8 Jan
04/01/27, 10:00 am - Arun: DBMS quiz cancelled
04/01/27, 8:00 pm - Arun: Sorry its 7 Jan
''',
    list: ['DBMS quiz: 8, cancelled'],
    questions: ['newOrChange: , 7'],
  );

  chat(
    'a correction after a cancellation does not move other work',
    '''
04/01/27, 9:00 am - Arun: OS record due 11 Jan
04/01/27, 10:00 am - Arun: DBMS quiz on 8 Jan
04/01/27, 11:00 am - Arun: DBMS quiz cancelled
04/01/27, 12:00 pm - Arun: Sorry its 7 Jan
''',
    list: [
      'DBMS quiz: 8, cancelled',
      'OS record: 11, remind 7 and 11',
    ],
    questions: ['whichDate: OS record, 7, 11'],
  );

  // "Tuesday" is the 5th.
  for (final (name, stored, said, day) in [
    (
      'changed',
      'DBMS quiz Thursday 2 pm',
      'DBMS quiz time changed to 3 pm',
      '7 at 15:00',
    ),
    (
      'changed to an earlier one',
      'DBMS quiz Thursday 2 pm',
      'DBMS quiz time changed to 1 pm',
      '7 at 13:00',
    ),
    (
      'given later',
      'DBMS quiz Thursday',
      'DBMS quiz is at 3 pm in LH2',
      '7 at 15:00',
    ),
    (
      'given again',
      'DBMS quiz Thursday 3 pm',
      'DBMS quiz is at 3 pm in LH2',
      '7 at 15:00',
    ),
    (
      'later than known',
      'DBMS quiz Thursday 2 pm',
      'DBMS quiz is at 3 pm in LH2',
      '7 at 15:00',
    ),
    (
      'in the morning',
      'DBMS quiz Thursday 10 am',
      'DBMS quiz at 11 am',
      '7 at 11:00',
    ),
    (
      'from one to another',
      'DBMS quiz Thursday 2 pm',
      'DBMS quiz changed from 2 pm to 3 pm',
      '7 at 15:00',
    ),
    (
      'of work to hand in',
      'DBMS quiz due Thursday',
      'DBMS quiz deadline changed to 5 pm',
      '7 at 17:00',
    ),
  ]) {
    chat(
      'a time without a day keeps the day: $name',
      '''
04/01/27, 9:00 am - Arun: $stored
05/01/27, 9:00 am - Priya: $said
05/01/27, 9:01 am - Bala: ok
''',
      list: ['DBMS quiz: $day'],
    );
  }

  for (final (name, stored, said, due) in [
    (
      'changed',
      'DBMS quiz Thursday 2 pm',
      'DBMS quiz time changed to 3 pm',
      '7 at 15:00',
    ),
    (
      'changed to an earlier one',
      'DBMS quiz Thursday 2 pm',
      'DBMS quiz preponed to 11 am',
      '7 at 11:00',
    ),
    (
      'given later',
      'DBMS quiz Thursday',
      'DBMS quiz is at 3 pm in LH2',
      '7 at 15:00',
    ),
    (
      'said with other news',
      'DBMS quiz Thursday 2 pm',
      'Dont forget the fee. DBMS quiz time changed to 11 am',
      '7 at 11:00',
    ),
    ('for tomorrow', 'DBMS quiz tomorrow', 'DBMS quiz at 11 am', '5 at 11:00'),
  ]) {
    chat(
      'a time that is over today keeps the day: $name',
      '''
04/01/27, 9:00 am - Arun: $stored
04/01/27, 9:00 pm - Priya: $said
''',
      list: ['DBMS quiz: $due'],
    );
  }

  chat(
    'a time that is over today to hand something in may mean tomorrow',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
05/01/27, 9:00 pm - Priya: Submit DBMS assignment 2 before 5 pm
''',
    list: ['DBMS assignment 2: 8 at 17:00, remind 6 at 17:00 and 8 at 17:00'],
    questions: ['whichDate: DBMS assignment 2, 6 at 17:00, 8 at 17:00'],
  );

  chat('a time that is over today says nothing when nothing is known', '''
05/01/27, 9:00 pm - Priya: DBMS quiz at 3 pm
''', list: []);

  chat(
    'a viva that only gives its hour',
    '''
04/01/27, 9:00 am - Arun: OS viva on Thursday
05/01/27, 9:00 am - Priya: OS viva at 11 am
''',
    list: ['OS viva: 7 at 11:00'],
  );

  chat(
    'a time without a day to hand something in may mean today',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan
05/01/27, 9:00 am - Priya: Submit DBMS assignment 2 before 5 pm
''',
    list: ['DBMS assignment 2: 8 at 17:00, remind 5 at 17:00 and 8 at 17:00'],
    questions: ['whichDate: DBMS assignment 2, 5 at 17:00, 8 at 17:00'],
  );

  chat(
    'a time without a day never moves the time of work to hand in later',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 2 due 8 Jan 2 pm
05/01/27, 9:00 am - Priya: Submit DBMS assignment 2 before 5 pm
''',
    list: ['DBMS assignment 2: 8 at 14:00, remind 5 at 17:00 and 8 at 14:00'],
    questions: ['whichDate: DBMS assignment 2, 5 at 17:00, 8 at 14:00'],
  );

  chat(
    'a time without a day asks when several deadlines fit',
    '''
04/01/27, 9:00 am - Arun: DBMS assignment 1 due 7 Jan, DBMS assignment 2 due 8 Jan
05/01/27, 9:00 am - Priya: DBMS assignment time changed to 5 pm
''',
    list: [
      'DBMS assignment 1: 7, remind 7 at 17:00 and 7 and 8 at 17:00',
      'DBMS assignment 2: 8, remind 7 at 17:00 and 8 at 17:00 and 8',
    ],
    questions: [
      'whichDeadline: DBMS assignment 1 or DBMS assignment 2, 7 at 17:00, 8 at 17:00',
    ],
  );

  chat(
    'a time without a day and without a subject asks',
    '''
04/01/27, 9:00 am - Arun: DBMS quiz Thursday 2 pm
05/01/27, 9:00 am - Priya: Time changed to 3 pm
''',
    list: ['DBMS quiz: 7 at 14:00, remind 7 at 14:00 and 7 at 15:00'],
    questions: ['whichDeadline: DBMS quiz, 7 at 15:00'],
  );

  chat(
    'a time without a day means today when nothing is known',
    '''
05/01/27, 9:00 am - Priya: DBMS quiz at 3 pm
''',
    list: ['DBMS quiz: 5 at 15:00'],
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
