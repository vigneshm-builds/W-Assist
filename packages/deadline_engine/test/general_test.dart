import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

void main() {
  final lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());

  ReplayResult read(
    List<String> texts, {
    List<StudentEdit> edits = const [],
    String group = 'g',
    List<String>? from,
    Map<String, SenderRule> senders = const {},
    Learned learned = Learned.nothing,
  }) => replayAll(
    messages: [
      for (final (i, text) in texts.indexed)
        ChatMessage(
          id: 'm$i',
          groupId: group,
          sender: from?[i] ?? 'College',
          text: text,
          sentAt: DateTime(2027, 1, 4, 9 + i),
          source: MessageSource.notification,
          edited: false,
          deleted: false,
        ),
    ],
    edits: edits,
    subjects: const [],
    lexicon: lexicon,
    senders: senders,
    learned: learned,
  );

  String line(Deadline d) => [
    d.title,
    d.due.day.day,
    if (d.due.minuteOfDay case final m?) m ~/ 60,
    if (d.status != DeadlineStatus.open) d.status.name,
  ].join(' | ');

  /// The dated ones, then "!" and those without a date, then "?" and unsure.
  List<String> list(ReplayResult r) => [
    ...r.deadlines.map(line),
    for (final n in r.notices) '! ${n.title}',
    for (final n in r.unsure) '? ${n.title}',
  ];

  test('general things in a chat', () {
    for (final (text, expected) in [
      ('The exam fee must be paid before 30 Jan 5 pm', ['exam fee | 30 | 17']),
      ('Exam registration closes on 12 Jan', ['Exam registration | 12']),
      ('Your interview is scheduled on 5 Jan at 10 am', ['interview | 5 | 10']),
      ('TCS interview on 15 Jan 9 am', ['TCS interview | 15 | 9']),
      (
        'Electricity bill of Rs 840 is due on 13 Jan',
        ['Electricity bill | 13'],
      ),
      ('Hostel fee last date 14 Jan', ['Hostel fee | 14']),
      ('Workshop on robotics on 6 Jan 2 pm', ['Workshop on robotics | 6 | 14']),
      ('College is closed on 15 Jan', ['College is closed | 15']),
      ('Tomorrow class will be in room 204', ['class will be in room 204 | 5']),
      ('Class shifted to room 204', ['! Class shifted to room 204']),
      ('Results are out', ['! Results are out']),
      (
        'Passport appointment on 8 Jan 11 am',
        ['Passport appointment | 8 | 11'],
      ),
      ('The bus leaves on 9 Jan 6 am', ['bus | 9 | 6']),
      ('Tomorrow meeting at 4 pm with HOD', ['meeting | 5 | 16']),
      ('Tomorrow is a holiday', ['holiday | 5']),
      ('Hackathon registration ends tonight', ['Hackathon registration | 4']),
      ('NPTEL registration last date 12 Jan', ['NPTEL registration | 12']),
      ('Placement drive on 20 Jan', ['Placement drive | 20']),
    ]) {
      expect(list(read([text])), expected, reason: text);
    }
  });

  test('a question, and what is over or has no day, is no deadline', () {
    for (final text in [
      'When is the interview?',
      'Is tomorrow a holiday',
      'the meeting was good yesterday',
      'good morning everyone',
      'interview went well',
      'Interview went well today',
      'OA was hard',
      'Score was 10:30',
      'See https://x.example/14-01-2027/a',
    ]) {
      expect(list(read([text])), isEmpty, reason: text);
    }
  });

  test('whatever names a coming day or time is a deadline', () {
    for (final (text, expected) in [
      ('See you on Friday', 'See you | 8'),
      ('Treat on Friday', 'Treat | 8'),
      ('Ravi birthday on 9 Jan', 'Ravi birthday | 9'),
      ('Dance practice 14 Jan', 'Dance practice | 14'),
      ('I have an interview tomorrow', 'I have an interview | 5'),
      ('Lunch at 1 pm tomorrow', 'Lunch | 5 | 13'),
      ('Lunch at 1 pm', 'Lunch | 4 | 13'),
      ('Sale ends 31 Jan! 50% off', 'Sale ends! 50% off | 31'),
      ('Apply for Nimbus before 14 Jan 5 pm', 'Apply for Nimbus | 14 | 17'),
      ('Trip photos\n14 Jan', 'Trip photos | 14'),
    ]) {
      expect(list(read([text])), [expected], reason: text);
    }
  });

  test('a guess, and a time that is over today, ask to check the date', () {
    for (final (text, day) in [
      ('I think there is a workshop on 6 Jan', 6),
      ('Lunch at 8 am', 5),
    ]) {
      final d = read([text]).deadlines.single;
      expect(d.due.day.day, day, reason: text);
      expect(d.flags, contains(DeadlineFlag.checkDate), reason: text);
    }
  });

  test('a notice over several lines is one deadline', () {
    for (final (text, expected) in [
      (
        'Nimbus Controls update\nOA date 14th Jan 2027\n'
            'Reporting time 9:00 AM sharp\nPlease bring your charger.',
        'Nimbus Controls OA | 14 | 9',
      ),
      (
        'Nimbus Controls recruitment\nDate: 14 Jan 2027\nTime: 9:30 AM\n'
            'Venue: Main auditorium',
        'Nimbus Controls recruitment | 14 | 9',
      ),
      (
        'Placement drive - Nimbus Controls\n\nDate: 14.01.2027\n'
            'Time: 10 am\nReporting time: 8:30 am\nVenue: Seminar hall',
        'Placement drive - Nimbus Controls | 14 | 8',
      ),
      (
        'Workshop on robotics\nDate: 14 Jan\nTime: 2 pm\nVenue: Lab 2',
        'Workshop on robotics | 14 | 14',
      ),
      (
        'Nimbus Controls\nVenue: Block 2\nTime: 9:30 AM\nDate: 14 Jan',
        'Nimbus Controls | 14 | 9',
      ),
      (
        'Guest lecture by Dr Rao\n14 Jan\n11 am\nSeminar hall',
        'Guest lecture by Dr Rao | 14 | 11',
      ),
      (
        'Blood donation camp\nWhen: 14 Jan, 10 am\nWhere: Main block',
        'Blood donation camp | 14 | 10',
      ),
      (
        'Nimbus shortlist\nInterview date 14 Jan\nReport by 8:45 AM',
        'Nimbus Interview | 14 | 8',
      ),
      (
        'Nimbus Controls\nCTC 6 LPA\nEligibility: 7 CGPA\n'
            'Apply before 14 Jan 5 pm',
        'Nimbus Controls: Apply | 14 | 17',
      ),
      (
        'Dear students,\nNimbus Controls is visiting our campus on 14 Jan.\n'
            'Reporting time 8 am',
        'Nimbus Controls is visiting our campus | 14 | 8',
      ),
      ('Model exam\nDate: 14 Jan\nTime: 10 am', 'exam | 14 | 10'),
    ]) {
      final r = read([text]);
      expect(list(r), [expected], reason: text);
      expect(r.questions, isEmpty, reason: text);
    }
    expect(
      list(
        read(['Hackathon\nLast date: 10 Jan\nEvent date: 14 Jan\nTime: 9 am']),
      ),
      ['Hackathon: last date | 10', 'Hackathon | 14 | 9'],
    );
  });

  test('the notice that was missed', () {
    final r = replayAll(
      messages: [
        ChatMessage(
          id: 'm',
          groupId: 'g',
          sender: 'Ravi',
          text:
              'Nimbus Instrumentation update\nOA date 4th Jan 2027\n'
              'Reporting time 9:00 AM sharp\n'
              "Please bring your Laptop with charger. Please don't use \n"
              'Mac model Laptop.',
          sentAt: DateTime(2026, 12, 31, 16, 16),
          source: MessageSource.notification,
          edited: false,
          deleted: false,
        ),
      ],
      edits: const [],
      subjects: const [],
      lexicon: lexicon,
    );
    expect(list(r), ['Nimbus Instrumentation OA | 4 | 9']);
    expect(r.questions, isEmpty);
  });

  test('only talk is marked as such', () {
    DeadlineFlag? flag(String text) =>
        read([text]).deadlines.single.flags.firstOrNull;
    expect(flag('See you on Friday'), DeadlineFlag.casual);
    expect(flag('Apply for Nimbus before 14 Jan'), isNull);
    expect(flag('Nimbus OA on 14 Jan'), isNull);
    expect(
      flag(
        'Dear students,\nNimbus is visiting us on 14 Jan.\nReporting time 8 am',
      ),
      isNull,
    );
    expect(flag('I have an interview on 14 Jan'), isNull);
    expect(flag('Workshop on robotics\nDate: 14 Jan\nTime: 2 pm'), isNull);
    expect(flag('Nimbus Controls\nDate: 14 Jan\nTime: 2 pm'), isNull);
  });

  test('talk about class work that is listed adds nothing', () {
    for (final text in [
      'I think they may postpone DBMS assignment 2 to 15 Jan',
      'Sir will not extend DBMS assignment 2 to 15 Jan',
      'Not extended to 15 Jan',
      'No extension, 15 Jan only',
      '15 Jan is wrong',
      'Class is not cancelled tomorrow',
    ]) {
      expect(list(read(['DBMS assignment 2 due 12 Jan', text])), [
        'DBMS assignment 2 | 12',
      ], reason: text);
    }
  });

  test('class work that the student removed stays away', () {
    const texts = ['DBMS quiz on 12 Jan', 'DBMS quiz on 12 Jan at 9 am'];
    final id = read(texts).deadlines.single.id;
    final r = read(
      texts,
      edits: [Dismiss(madeAt: DateTime(2027, 1, 4, 12), deadlineId: id)],
    );
    expect(r.deadlines.where((d) => d.status == DeadlineStatus.open), isEmpty);
  });

  test('what is listed for its day moves and goes like the rest', () {
    for (final (then, day, status, flag) in [
      ('Dance practice postponed', 9, 'open', DeadlineFlag.postponedNoDate),
      ('Dance practice moved to 12 Jan', 12, 'open', null),
      ('Dance practice cancelled', 9, 'cancelled', null),
    ]) {
      final d = read(['Dance practice on 9 Jan', then]).deadlines.single;
      expect((d.due.day.day, d.status.name), (day, status), reason: then);
      if (flag != null) expect(d.flags, contains(flag), reason: then);
    }
    final r = read(['Physics seminar on 9 Jan', 'Physics seminar postponed']);
    expect(r.deadlines.single.flags, contains(DeadlineFlag.postponedNoDate));
    expect(r.questions, isEmpty);
    expect(list(read(['Dance practice postponed'])), isEmpty);
  });

  test('an online test stays class work', () {
    final r = read([
      'DBMS online test on 14 Jan',
      'DBMS online test postponed',
    ]);
    expect(r.deadlines, hasLength(1));
    expect(r.notices, isEmpty);
  });

  test('a notice that moves is found again', () {
    expect(
      list(
        read([
          'Nimbus Controls update\nOA date 14 Jan\nReporting time 9 am',
          'Nimbus Controls OA rescheduled to 16 Jan',
        ]),
      ),
      ['Nimbus Controls OA | 16 | 9'],
    );
    // The first message named a day that no longer counts.
    expect(list(read(['exam on 12 Jan', 'exam postponed to 15 Jan'])), [
      'exam | 15',
    ]);
  });

  /// What [then] gives once [texts] were decided on as [decide] says.
  ReplayResult after(
    List<String> texts,
    StudentEdit Function(String id) decide,
    String then, {
    Map<String, DateTime> forgotten = const {},
  }) {
    final said = [
      for (final (i, t) in texts.indexed)
        ChatMessage(
          id: 'old$i',
          groupId: 'other',
          sender: 'S',
          text: t,
          sentAt: DateTime(2027, 1, 2, 9 + i),
          source: MessageSource.notification,
          edited: false,
          deleted: false,
        ),
    ];
    return read(
      [then],
      learned: Learned(
        lessonsFrom(said, [for (final m in said) decide('general:${m.id}')]),
        forgotten: forgotten,
      ),
    );
  }

  final decided = DateTime(2027, 1, 3, 12);
  StudentEdit no(String id) => Dismiss(madeAt: decided, deadlineId: id);
  StudentEdit yes(String id) => AnswerDeadline(
    madeAt: decided,
    questionId: id,
    deadlineId: null,
    isNew: true,
  );

  test('a name removed twice is left out, in every group', () {
    const treats = ['Treat on Friday', 'Treat at Ravi house tomorrow'];
    final r = after(treats, no, 'Treat in the canteen on 14 Jan');
    expect(r.deadlines, isEmpty);
    expect(r.leftOut.single.title, startsWith('Treat'));
    // Once is not enough for another group, and other things stay.
    for (final (texts, then) in [
      (treats.take(1).toList(), 'Treat in the canteen on 14 Jan'),
      (treats, 'Nimbus OA on 14 Jan'),
      (
        ['Nimbus interview on 5 Jan', 'Zeta interview on 6 Jan'],
        'Orion interview on 14 Jan',
      ),
      (
        ['Please bring the forms tomorrow', 'Please bring the forms on 5 Jan'],
        'Please bring your laptop on 14 Jan',
      ),
    ]) {
      expect(after(texts, no, then).deadlines, hasLength(1), reason: then);
    }
    // A name inside does not take a fee with it.
    expect(
      after(
        ['Ravi birthday on 9 Jan', 'Ravi treat on Friday'],
        no,
        'Pay the exam fee to Ravi before 12 Jan',
      ).deadlines,
      hasLength(1),
    );
    // A student who got a job wants no more of one company.
    expect(
      after(
        ['Nimbus Controls update\nOA date 5 Jan', 'Nimbus Controls\nPPT 6 Jan'],
        no,
        'Nimbus Controls interview on 14 Jan',
      ).leftOut,
      hasLength(1),
    );
  });

  test('a name that matters is listed without a day too', () {
    const first = ['Nimbus Controls update\nShortlist is with the office'];
    expect(list(after(first, yes, 'Nimbus shortlist is with Ravi')), [
      '! Nimbus shortlist is with Ravi',
    ]);
    expect(
      list(after(first, yes, 'Nimbus update\nOA date 14 Jan\nTime: 9 am')),
      ['Nimbus OA | 14 | 9'],
    );
    expect(list(after(first, yes, 'did Nimbus reply?')), isEmpty);
    expect(list(after(first, yes, 'Zeta shortlist is with Ravi')), isEmpty);
    // Forgotten again.
    expect(
      list(
        after(
          first,
          yes,
          'Nimbus shortlist is with Ravi',
          forgotten: {'name\n\nnimbus': DateTime(2027, 1, 3, 13)},
        ),
      ),
      isEmpty,
    );
  });

  test('class work stays as it was', () {
    expect(list(read(['DBMS assignment due 13 Jan', 'os test tomorrow'])), [
      'os quiz | 5',
      'DBMS assignment | 13',
    ]);
    // A fee for an exam does not move the exam.
    expect(list(read(['exam on 20 Jan', 'exam fee due 12 Jan'])), [
      'exam fee | 12',
      'exam | 20',
    ]);
  });

  test('a later message changes a general item, and undo takes it back', () {
    const texts = [
      'Workshop on robotics on 6 Jan 2 pm',
      'TCS interview on 15 Jan 9 am',
      'Workshop is postponed to 8 Jan',
      'TCS interview cancelled',
    ];
    final r = read(texts);
    expect(r.questions, isEmpty);
    expect(list(r), [
      'Workshop on robotics | 8 | 14',
      'TCS interview | 15 | 9 | cancelled',
    ]);
    final workshop = r.deadlines.first;
    expect(workshop.history, hasLength(2));
    final at = DateTime(2027, 1, 4, 20);
    expect(
      list(
        read(
          texts,
          edits: [
            UndoChange(madeAt: at, deadlineId: workshop.id, messageId: 'm2'),
            Dismiss(madeAt: at, deadlineId: r.deadlines.last.id),
          ],
        ),
      ),
      ['Workshop on robotics | 6 | 14', 'TCS interview | 15 | 9 | dismissed'],
    );
  });

  final mail = mailGroupId('com.google.android.gm', 'a');

  test('mails are listed by their subject, on the day to act by', () {
    for (final (text, expected) in [
      (
        'Exam fee payment\nThe exam begins on 25 Jan. Pay the fee before '
            '12 Jan 5 pm.',
        'Exam fee payment | 12 | 17',
      ),
      (
        'Re: Your interview with Infosys\nIt is scheduled on 8 Jan at 10 am.',
        'Your interview with Infosys | 8 | 10',
      ),
      (
        'New assignment: DBMS record\nDue 13 Jan, 11:59 pm',
        'New assignment: DBMS record | 13 | 23',
      ),
      (
        'Hall ticket available\nDownload it from the portal.',
        '! Hall ticket available',
      ),
    ]) {
      expect(list(read([text], group: mail)), [expected], reason: text);
    }
  });

  test('only the same sender changes a mail', () {
    const texts = [
      'Interview schedule\nYour interview is on 8 Jan at 10 am.',
      'Interview postponed\nYour interview is rescheduled to 11 Jan.',
    ];
    expect(list(read(texts, group: mail, from: ['Infosys', 'Infosys'])), [
      'Interview schedule | 11 | 10',
    ]);
    expect(list(read(texts, group: mail, from: ['Infosys', 'TCS'])), [
      'Interview schedule | 8 | 10',
      'Interview postponed | 11',
    ]);
  });

  test('everyday college and home messages', () {
    for (final (text, expected) in [
      ('Bus pass renewal last date 8 Jan', 'Bus pass renewal | 8'),
      (
        'TCS drive on 12 Jan, register before 8 Jan 5 pm in the portal',
        'TCS drive | 8 | 17',
      ),
      (
        'Sports day on 28 Jan, give your names before 20 Jan',
        'Sports day | 20',
      ),
      ('NSS camp from 20 Jan to 26 Jan', 'NSS camp | 20'),
      (
        'Tomorrow is a working day, follow Monday timetable',
        'working day, follow Monday timetable | 5',
      ),
      ('ID card photo session on Wednesday at 11 am', 'ID card photo | 6 | 11'),
      ('Class shifted to LH 204 today', 'Class shifted to LH 204 | 4'),
      ('Maths class tomorrow at 8 am sharp', 'Maths class | 5 | 8'),
      ('Library books must be returned by 20 Jan', 'Library books | 20'),
      ('Semester starts from 18 Jan', 'Semester starts | 18'),
      ('Dress code formals tomorrow', 'Dress code formals | 5'),
      ('Wifi will be down on Sunday', 'Wifi will be down | 10'),
      ('Power cut tomorrow from 9 am to 5 pm', 'Power cut | 5'),
      ('Vaccination drive on 11 Jan', 'Vaccination drive | 11'),
      ('Alumni meet on 24 Jan', 'Alumni meet | 24'),
      (
        'IV to Chennai on 22 Jan, reach college by 5 am',
        'IV to Chennai | 22 | 5',
      ),
      ('Nalaiku college leave', 'Nalaiku college leave | 5'),
      ('Bring your certificates tomorrow', 'certificates | 5'),
      ('Classes start at 06:30 tomorrow', 'Classes start at 06:30 | 5 | 6'),
      ('Meet the HOD before Thursday', 'Meet the HOD | 7'),
      ('Todays 2nd hour is cancelled', '! Todays 2nd hour is cancelled'),
    ]) {
      expect(list(read([text])), [expected], reason: text);
    }
    for (final text in ['Meeting super ah irundhuchu', 'Bus is late']) {
      expect(list(read([text])), isEmpty, reason: text);
    }
  });

  test('an event is reminded for besides the day to register', () {
    final d = read(['TCS drive on 12 Jan, register before 8 Jan 5 pm'])
        .deadlines
        .single;
    expect(d.reminderDates.map((r) => r.day.day), [8, 12]);
    expect(d.flags, isEmpty);
  });

  test('everyday mails', () {
    for (final (text, expected) in [
      (
        'Flight confirmation\nChennai to Delhi 12 Jan 06:10',
        'Flight confirmation | 12 | 6',
      ),
      (
        'Internship offer from Zoho\nJoin on 1 Feb. Reply by 10 Jan',
        'Internship offer from Zoho | 10',
      ),
      ('Library: book due\nReturn by 8 Jan', 'Library: book due | 8'),
      (
        'Policy renewal reminder\nExpires on 25 Jan',
        'Policy renewal reminder | 25',
      ),
      ('Attendance below 75%\nMeet your mentor', '! Attendance below 75%'),
    ]) {
      expect(list(read([text], group: mail)), [expected], reason: text);
    }
  });

  test('what a text is about', () {
    expect(generalKindOf('Hostel fee'), GeneralKind.payment);
    expect(generalKindOf('No classes tomorrow'), GeneralKind.dayOff);
    expect(generalKindOf('Workshop on robotics'), GeneralKind.event);
    expect(generalKindOf('Good morning'), isNull);
  });

  test('a warning about cancelling does not cancel', () {
    for (final text in [
      'Pay the exam fee by 8 Jan, otherwise your registration will be '
          'cancelled.',
      'Pay the exam fee by 8 Jan. Unpaid registrations will be cancelled.',
    ]) {
      expect(list(read(['Exam fee\n$text'], group: mail)), [
        'Exam fee | 8',
      ], reason: text);
    }
    expect(list(read(['Interview on 8 Jan', 'Interview is cancelled'])), [
      'Interview | 8 | cancelled',
    ]);
  });

  test('the bill of the next month is another one', () {
    List<String> bills(List<StudentEdit> edits) => list(
      replayAll(
        messages: [
          for (final (id, month) in [('a', 1), ('b', 2)])
            ChatMessage(
              id: id,
              groupId: mail,
              sender: 'Power',
              text: 'Electricity bill\nYour bill is due on 15/0$month/2027',
              sentAt: DateTime(2027, month, 4),
              source: MessageSource.notification,
              edited: false,
              deleted: false,
            ),
        ],
        edits: edits,
        subjects: const [],
        lexicon: lexicon,
      ),
    );
    expect(bills([]), hasLength(2));
    final paid = Tick(
      madeAt: DateTime(2027, 1, 10),
      deadlineId: 'general:a',
      ticked: true,
    );
    expect(bills([paid]), hasLength(2));
  });

  test('a done thing stays done when it is said again', () {
    const texts = ['Exam fee\nPay by 8 Jan', 'Exam fee\nPay by 8 Jan please'];
    final done = Tick(
      madeAt: DateTime(2027, 1, 4, 9, 30),
      deadlineId: 'general:m0',
      ticked: true,
    );
    expect(
      read(texts, group: mail, edits: [done]).deadlines.single.ticked,
      isTrue,
    );
  });

  test('things that only look alike stay apart', () {
    expect(
      list(
        read([
          'Assignment 1 posted\nDue 8 Jan',
          'Assignment 2 posted\nDue 13 Jan',
        ], group: mail),
      ),
      ['Assignment 1 posted | 8', 'Assignment 2 posted | 13'],
    );
    expect(list(read(['Holiday on 15 Jan', 'Holiday on 26 Jan'])), [
      'Holiday | 15',
      'Holiday | 26',
    ]);
    expect(
      read([
        'Circular\nThe library opens late',
        'Circular\nThe hostel has a new warden',
        'Circular\nThe hostel has a new warden, Mr Rao',
      ], group: mail).unsure,
      hasLength(2),
    );
  });

  test('the new date counts, not the old one', () {
    for (final text in [
      'Interview rescheduled from 5 Jan to 8 Jan',
      'Interview postponed to 8 Jan from 5 Jan',
    ]) {
      expect(list(read([text])), [endsWith('| 8')], reason: text);
      expect(list(read(['Interview on 5 Jan at 10 am', text])), [
        'Interview | 8 | 10',
      ], reason: text);
      expect(list(read(['Your interview\n$text'], group: mail)), [
        'Your interview | 8',
      ]);
    }
  });

  test('every date of a mail is reminded for', () {
    final d = read([
      'Your interview\nIt is on 12 Jan at 10 am. Please confirm by 8 Jan.',
    ], group: mail).deadlines.single;
    expect(line(d), startsWith('Your interview | 8'));
    expect(d.reminderDates.map((r) => r.day.day), [8, 12]);
    expect(d.flags, {DeadlineFlag.checkDate});
  });

  test('a general sentence does not settle a class question', () {
    const said = 'Workshop is postponed to 9 Jan.';
    final before = read(['Assignment shifted to 7 Jan']).questions;
    final r = read([
      'Workshop on robotics on 6 Jan',
      '$said\nAssignment shifted to 7 Jan',
    ]);
    expect(r.questions, hasLength(before.length));
    expect(list(r), contains('Workshop on robotics | 9'));
  });

  test('what the student decides about a mail and its sender', () {
    const texts = ['Hello from the club\nWe did many things this month.'];
    final r = read(texts, group: mail);
    expect(list(r), ['? Hello from the club']);
    final id = r.unsure.single.id, at = DateTime(2027, 1, 4, 20);
    List<String> after(StudentEdit edit) =>
        list(read(texts, group: mail, edits: [edit]));
    expect(
      after(
        AnswerDeadline(
          madeAt: at,
          questionId: id,
          deadlineId: null,
          isNew: true,
        ),
      ),
      ['! Hello from the club'],
    );
    expect(after(Dismiss(madeAt: at, deadlineId: id)), isEmpty);
    for (final (rule, expected) in [
      (SenderRule.always, ['! Hello from the club']),
      (SenderRule.never, <String>[]),
    ]) {
      expect(
        list(read(texts, group: mail, senders: {'College': rule})),
        expected,
      );
    }
  });

  test('sorting of mails', () {
    final wrong = <String>[];
    void check(MailSort expected, List<String> mails) {
      for (final text in mails) {
        final r = read([text], group: mail);
        final got = r.unsure.isNotEmpty
            ? MailSort.unsure
            : r.deadlines.isEmpty && r.notices.isEmpty
            ? MailSort.promotion
            : MailSort.important;
        if (got != expected) wrong.add('${got.name}: $text');
      }
    }

    check(MailSort.important, [
      'Semester fee reminder\nThe last date to pay is 12 Jan.',
      'Hall tickets issued\nCollect your hall ticket from the office.',
      'Your exam timetable\nThe end semester timetable is attached.',
      'Results published\nThe results of the November exams are out.',
      'Placement: Zoho drive\nRegister on the portal by 9 Jan 6 pm.',
      'You have been shortlisted\nCongratulations! The next round is on 8 Jan.',
      'Interview invitation\nWe would like to invite you for an interview.',
      'Offer letter\nPlease find your offer letter attached.',
      'Your application status\nWe regret to inform you.',
      'Electricity bill generated\nAmount Rs 1,240 due on 15 Jan.',
      'Credit card statement\nYour payment is due on 18 Jan.',
      'Payment failed\nYour EMI could not be processed.',
      'Your account will be suspended\nComplete your KYC before 20 Jan.',
      'Flight details\nYour flight departs at 6 am on 14 Jan.',
      'Your train ticket\nTrain 12621 departs on 16 Jan at 10 pm.',
      'Appointment confirmed\nDr Rao, 7 Jan at 11 am.',
      'Meeting tomorrow at 10 am\nPlease join with the link.',
      'Scholarship application\nSubmit the documents before 30 Jan.',
      'Class cancelled\nThe class at 2 pm is cancelled.',
      'College closed\nThe college will remain closed on 15 Jan.',
      'Library book overdue\nPlease return the book.',
      'Project review\nThe second review is scheduled on 11 Jan.',
      'Assignment 2 posted\nDue 13 Jan',
      'Internship offer\nConfirm by 10 Jan.',
      'Rent reminder\nRent for January is due.',
      'Workshop registration\nThe registration closes on 9 Jan.',
      'Passport appointment\nReport at 9 am on 12 Jan.',
      'Action required\nVerify your documents on the portal.',
      'Insurance premium\nYour premium is due on 20 Jan. Unsubscribe',
      'Netflix\nYour payment was declined.',
      'Booking confirmation\nPNR 4512345678, 12 Jan 21:10',
      'Exam centre changed\nYour exam is now at block B on 19 Jan.',
    ]);
    check(MailSort.promotion, [
      'Flat 50% off on shoes\nShop now',
      'The big sale is live\nUp to 70% off',
      'Your weekly digest\nTop stories for you',
      'New arrivals\nExplore our winter collection',
      'Get cashback on your next order',
      'Upgrade to Premium\nGo premium for less',
      'Jobs for you\n30 new jobs match your profile',
      'Arun liked your post',
      'You have 3 new followers',
      'Items left in your cart\nStill thinking about it?',
      'Black Friday deals',
      'Pre-approved personal loan for you',
      'Refer a friend\nEarn Rs 500',
      'Win exciting prizes',
      'Our newsletter\nWhat is new this month',
      'People you may know',
      'Free delivery on all orders today',
      'Recommended for you: 5 new shows',
      'Use code SAVE20\nOffer ends tonight',
      'Gift cards for everyone',
    ]);
    check(MailSort.unsure, [
      'Semester fee: last chance',
      'Last date to register\nGet 50% off, register before 12 Jan',
      'Webinar on AI on 9 Jan\nEarly bird discounts inside',
      'Your order has been shipped\nIt is on the way.',
      'Hello\nHow are you?',
      'Notes from today',
      'Rs 500 debited from your account',
      'Course enrolment closes on 9 Jan\nEnroll now and save big',
      'Thank you for visiting us',
      'Documents\nPlease see the attachment.',
      'Welcome to the portal',
    ]);
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });
}
