import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

void main() {
  final sorter = MailSorter(
    Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync()),
  );
  MailSummary read(String text) => sorter.summary(
    ChatMessage(
      id: 'a',
      groupId: mailGroupId('com.google.android.gm', 'me@gmail.com'),
      sender: 'Office',
      text: text,
      sentAt: DateTime(2027, 1, 4, 9),
      source: MessageSource.notification,
      edited: false,
      deleted: false,
    ),
  );

  test('the sentence that matters is left', () {
    for (final (mail, expected) in [
      (
        'Semester fee\nDear Student, Greetings from the accounts office. We '
            'hope this mail finds you well. This is to inform you that the '
            'semester fee of Rs. 45,000 must be paid by 12 Jan 2027, 5 pm. '
            'Thank you for your cooperation. Regards, Accounts Office',
        'The semester fee of Rs. 45,000 must be paid by 12 Jan 2027, 5 pm.',
      ),
      (
        'Interview call\nHi Asha,\nThank you for applying to Zoho.\nWe are '
            'pleased to inform you that your interview is scheduled on 8 Jan '
            'at 10 am.\nPlease confirm by 6 Jan.\nUnsubscribe',
        'Your interview is scheduled on 8 Jan at 10 am. '
            'Please confirm by 6 Jan.',
      ),
      (
        'Your order has shipped\nHello, Your parcel 8841 has left our store. '
            'View this email in your browser. © 2027 Store, all rights '
            'reserved.',
        'Your parcel 8841 has left our store.',
      ),
      ('Exam fee\nPay before 8 Jan', 'Pay before 8 Jan.'),
      ('Results published\nResults published', ''),
      ('Only a subject', ''),
      ('Hello\nHow are you?', 'How are you?'),
    ]) {
      expect(read(mail).text, expected, reason: mail);
    }
  });

  test('it is short however long the mail is', () {
    final long = read(
      'Workshop\nThe department, together with the alumni association, the '
      'robotics club, the college library and several partners from industry '
      'in the city, conducts a workshop on robotics, register before 9 Jan, '
      'and bring your own laptop with the needed programs already installed '
      'on it so that no time is lost during the morning session.',
    );
    expect(long.text.length, lessThan(150));
    expect(long.text, contains('register before 9 Jan'));
    expect(long.text, contains('…'));
    expect(long.isPart, isTrue);
    expect(read('A\n${'word ' * 400}').text.length, lessThan(150));
    expect(read('A\n${'x' * 3000}').text.length, lessThan(150));
  });

  test('it follows how a sentence is built, not what it is about', () {
    for (final (mail, expected) in [
      (
        'Attendance\nDear parent, Our school believes in discipline. Asha was '
            'not in class for the first two periods. Call the office if you '
            'were not aware. Warm regards, Principal',
        'Asha was not in class for the first two periods. '
            'Call the office if you were not aware.',
      ),
      (
        'Meter reading\nDear customer, We are committed to serving you. Our '
            'staff could not enter your house as the gate was locked. Send a '
            'photo of your meter by WhatsApp. Go green, save paper.',
        'Our staff could not enter your house as the gate was locked. '
            'Send a photo of your meter by WhatsApp.',
      ),
      (
        'Your playlist\nHi Asha, What a year for music! Karthik added nine '
            'songs to Road Trip. You are receiving this because you follow '
            'Karthik.',
        'Karthik added nine songs to Road Trip.',
      ),
    ]) {
      expect(read(mail).text, expected, reason: mail);
    }
  });

  // Made-up mails about anything: subject, text, then what has to be in the
  // summary. No rule may be written for one of them.
  test('most mails of any kind keep what matters', () {
    final lines = File('test/summary_mails.txt').readAsLinesSync();
    final missed = [
      for (var i = 0; i + 2 < lines.length; i += 3)
        if (read('${lines[i]}\n${lines[i + 1]}').text case final text
            when !lines[i + 2].substring(3).split('|').any(text.contains))
          '${lines[i]}: $text',
    ];
    expect(lines.length, 64 * 3);
    expect(missed.length, lessThanOrEqualTo(8), reason: missed.join('\n'));
  });

  test('what a sender says in every mail is left aside', () {
    ChatMessage mail(int day, String text) => ChatMessage(
      id: 'd$day',
      groupId: mailGroupId('com.google.android.gm', 'me@gmail.com'),
      sender: 'Store',
      text: text,
      sentAt: DateTime(2027, 1, day, 9),
      source: MessageSource.notification,
      edited: false,
      deleted: false,
    );
    const always = 'Download our app to track your points.';
    final last = mail(9, 'Blue shoes\n$always The blue pair is in the shop.');
    expect(sorter.summary(last).text, startsWith('Download'));
    expect(
      sorter
          .summary(
            last,
            others: [
              mail(1, 'Red shoes\n$always Red is back.'),
              mail(2, 'Green shoes\n$always Green is sold out.'),
              last,
            ],
          )
          .text,
      'The blue pair is in the shop.',
    );
  });

  test('the days and the amount stand by themselves', () {
    final s = read(
      'Interview\nYour interview is on 8 Jan at 10 am. Confirm by 6 Jan and '
      'pay ₹500.',
    );
    expect(s.days.map((d) => (d.day.day, d.minuteOfDay)), [
      (6, null),
      (8, 600),
    ]);
    expect(s.amount, '₹500');
    expect(read('Exam fee\nPay before 8 Jan').isPart, isFalse);
  });
}
