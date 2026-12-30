import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

void main() {
  final json = File('lib/lexicon.json').readAsStringSync();
  final mails = mailGroupId('com.google.android.gm', 'me@gmail.com');

  // The 4th of January 2027 is a Monday.
  ChatMessage say(int day, String text, {String group = 'cse', String? by}) =>
      ChatMessage(
        id: 'm$day',
        groupId: group,
        sender: by ?? 'Arun',
        text: text,
        sentAt: DateTime(2027, 1, day, 9),
        source: MessageSource.notification,
        edited: false,
        deleted: false,
      );
  DueDate jan(int day) =>
      DueDate(day: DateTime(2027, 1, day), minuteOfDay: null);

  ReplayResult read(
    List<ChatMessage> messages,
    List<StudentEdit> edits, {
    Map<String, String> taught = const {},
  }) => replayAll(
    messages: messages,
    edits: edits,
    subjects: const [Subject(name: 'DBMS', aliases: [])],
    lexicon: Lexicon.fromJson(json, taught: taught),
  );

  group('a name the student gave', () {
    final chat = [
      say(4, 'DBMS assignment 2 due friday'),
      say(5, 'Bonafide forms to be submitted by 8 Jan'),
    ];
    final before = read(chat, const []);
    Rename name(String id, String title, [int day = 5]) =>
        Rename(madeAt: DateTime(2027, 1, day, 12), id: id, title: title);

    test('is shown, and the last one counts', () {
      for (final d in before.deadlines) {
        final after = read(chat, [
          name(d.id, 'Second', 6),
          name(d.id, 'First', 5),
        ]);
        expect(
          after.deadlines.singleWhere((a) => a.id == d.id).title,
          'Second',
        );
        expect(after.deadlines, hasLength(before.deadlines.length));
        expect(after.questions, before.questions);
      }
    });

    test('stays when the deadline moves', () {
      final d = before.deadlines.firstWhere((d) => d.topic.subject == 'DBMS');
      final after = read(
        [...chat, say(6, 'DBMS assignment 2 postponed to 12 Jan')],
        [name(d.id, 'The long one')],
      );
      final moved = after.deadlines.singleWhere((a) => a.id == d.id);
      expect((moved.title, moved.due), ('The long one', jan(12)));
    });

    test('of something that is gone changes nothing', () {
      expect(read(chat, [name('other#0', 'X')]).deadlines, before.deadlines);
    });
  });

  group('sentences the student picked', () {
    final sorter = MailSorter(Lexicon.fromJson(json));
    const first =
        'Weekly update\nYour locker 41 was opened today. The canteen menu has '
        'changed. A new shelf stands in room 12.';
    const second =
        'Weekly update\nYour locker 87 was opened today. The canteen menu has '
        'changed. A new shelf stands in room 30.';
    PickSummary pick(String wanted, {String by = 'Warden'}) => PickSummary(
      madeAt: DateTime(2027, 1, 4, 12),
      messageId: 'm4',
      sender: by,
      wanted: [sentenceKey(wanted)],
      unwanted: [sentenceKey('Your locker 41 was opened today')],
    );
    MailSummary sum(int day, String text, List<PickSummary> picks) =>
        sorter.summary(
          say(day, text, group: mails, by: 'Warden'),
          picks: picks,
        );

    test('are the summary, and lead in the next mail of the sender', () {
      final picks = [pick('A new shelf stands in room 12.')];
      expect(sum(4, first, picks).text, 'A new shelf stands in room 12.');
      final next = sum(5, second, picks).text;
      expect(next, contains('A new shelf stands in room 30.'));
      expect(next, isNot(contains('locker')));
    });

    test('say nothing about another sender', () {
      final other = [pick('A new shelf stands in room 12.', by: 'Bank')];
      expect(sum(5, second, other).text, sum(5, second, const []).text);
    });

    test('can be any that the mail has', () {
      expect(sentencesOf(first), [
        'Your locker 41 was opened today.',
        'The canteen menu has changed.',
        'A new shelf stands in room 12.',
      ]);
    });
  });

  group('a word for a day', () {
    Lexicon knowing(Map<String, String> taught) =>
        Lexicon.fromJson(json, taught: taught);
    const subjects = [Subject(name: 'DBMS', aliases: [])];

    test('is found, and read from then on', () {
      final said = say(4, 'DBMS assignment 2 submit pannanum zindle');
      expect(namesOfDay(jan(5).day, said.sentAt), ['tomorrow', 'tuesday']);
      final words = dayWords(said, jan(5).day, knowing, subjects);
      expect(words, contains('zindle'));
      expect(words, isNot(contains('dbms')));
      expect(words, isNot(contains('submit')));
      final taught = {'zindle': 'tomorrow'};
      expect(
        read([said], const [], taught: taught).deadlines.single.due,
        jan(5),
      );
      expect(
        read(
          [say(6, 'DBMS quiz zindle')],
          const [],
          taught: taught,
        ).deadlines.single.due,
        jan(7),
      );
    });

    test('is not looked for when the day was understood or is far', () {
      expect(
        dayWords(
          say(4, 'DBMS quiz tomorrow zindle'),
          jan(5).day,
          knowing,
          subjects,
        ),
        isEmpty,
      );
      expect(
        dayWords(say(4, 'DBMS quiz zindle'), jan(25).day, knowing, subjects),
        isEmpty,
      );
    });
  });
}
