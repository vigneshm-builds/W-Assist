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

  test('talk in a chat is left out', () {
    for (final text in [
      'When is the interview?',
      'I have an interview tomorrow',
      'my bus leaves at 5 pm',
      'I think there is a workshop on 6 Jan',
      'Sale ends 31 Jan! 50% off',
      'See you on Friday',
      'the meeting was good yesterday',
      'lets have a meeting tomorrow',
      'if the trip is on 9 Jan I will come',
      'good morning everyone',
      'Is tomorrow a holiday',
      'interview went well',
    ]) {
      expect(list(read([text])), isEmpty, reason: text);
    }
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
    for (final text in [
      'Ravi birthday on 9 Jan',
      'I will come on Friday',
      'My flight is on 12 Jan',
      'Treat on Friday',
      'Lunch at 1 pm tomorrow',
      'Meet me tomorrow',
      'Upload it in google drive by tomorrow',
      'Interview went well today',
      'She has an interview on Friday',
      'Train is late today',
    ]) {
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
