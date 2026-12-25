import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

void main() {
  final lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());
  final mail = mailGroupId('com.google.android.gm', 'me@gmail.com');

  /// One message on each day of January, named after its day.
  ChatMessage say(int day, String sender, String text, {String? group}) =>
      ChatMessage(
        id: 'd$day',
        groupId: group ?? mail,
        sender: sender,
        text: text,
        sentAt: DateTime(2027, 1, day, 9),
        source: MessageSource.notification,
        edited: false,
        deleted: false,
      );

  // Decided at noon of the same day.
  StudentEdit no(int day) =>
      Dismiss(madeAt: DateTime(2027, 1, day, 12), deadlineId: 'general:d$day');
  StudentEdit yes(int day) => AnswerDeadline(
    madeAt: DateTime(2027, 1, day, 12),
    questionId: 'general:d$day',
    deadlineId: null,
    isNew: true,
  );

  Learned learn(
    List<ChatMessage> all,
    List<StudentEdit> edits, [
    Map<String, DateTime> forgotten = const {},
  ]) => Learned(lessonsFrom(all, edits), forgotten: forgotten);

  /// Where the last of [all] ends up.
  String place(
    List<ChatMessage> all,
    List<StudentEdit> edits, {
    Map<String, SenderRule> senders = const {},
    Map<String, DateTime> forgotten = const {},
  }) {
    final r = replayAll(
      messages: all,
      edits: edits,
      subjects: const [],
      lexicon: lexicon,
      senders: senders,
      learned: learn(all, edits, forgotten),
    );
    bool has(List<Finding> list) => list.any((f) => f.messageId == all.last.id);
    return has(r.unsure)
        ? 'unsure'
        : has(r.leftOut)
        ? 'left out'
        : has(r.notices) ||
              r.deadlines.any((d) => d.messageIds.contains(all.last.id))
        ? 'important'
        : 'nowhere';
  }

  test('a similar mail of the same sender follows the last choice', () {
    final first = say(1, 'Store', 'Your parcel 4411 is on its way\nTrack it');
    final next = say(5, 'Store', 'Your parcel 9020 is on its way\nTrack it');
    expect(place([first, next], []), 'unsure');
    expect(place([first, next], [no(1)]), 'left out');
    expect(place([first, next], [yes(1)]), 'important');
    expect(
      place([first, say(3, 'Store', first.text), next], [no(1), yes(3)]),
      'important',
    );
    // Another sender, or another subject, is not touched.
    expect(place([first, say(5, 'Post', next.text)], [no(1)]), 'unsure');
    expect(
      place([first, say(5, 'Store', 'Hello there friend\nHi')], [no(1)]),
      'unsure',
    );
  });

  test('a choice changes nothing that came before it', () {
    final early = say(1, 'Store', 'Your parcel is on its way\nTrack it');
    final late = say(5, 'Store', 'Your parcel is on its way\nTrack it now');
    final r = replayAll(
      messages: [early, late],
      edits: [no(5)],
      subjects: const [],
      lexicon: lexicon,
      learned: learn([early, late], [no(5)]),
    );
    expect(r.unsure.single.messageId, 'd1');
  });

  test('three choices alike decide for the sender, two do not', () {
    final mails = [
      say(1, 'Club', 'Picnic photographs\nSee them'),
      say(2, 'Club', 'Chess evening\nCome along'),
      say(3, 'Club', 'Garden update\nRead more'),
    ];
    final last = say(6, 'Club', 'Kitchen rota\nHave a look');
    expect(place([...mails, last], [no(1), no(2)]), 'unsure');
    expect(place([...mails, last], [no(1), no(2), no(3)]), 'left out');
    expect(place([...mails, last], [no(1), no(2), yes(3)]), 'unsure');
    expect(place([...mails, last], [yes(1), yes(2), yes(3)]), 'important');
  });

  test('what can be lost for good is never left out', () {
    final fee = [
      say(1, 'College', 'Hostel fee notice\nPay by 9 Jan'),
      say(5, 'College', 'Hostel fee notice\nPay by 19 Jan'),
    ];
    expect(place(fee, [no(1)]), 'unsure');
    final mails = [
      say(1, 'Bank', 'Your monthly summary\nSee it'),
      say(2, 'Bank', 'Branch opening hours\nSee them'),
      say(3, 'Bank', 'Greetings to everyone\nEnjoy'),
      say(6, 'Bank', 'Notice\nYour account will be blocked'),
    ];
    expect(place(mails, [no(1), no(2), no(3)]), 'unsure');
  });

  test('words of many senders move a mail one step, never out', () {
    final mails = [
      for (var i = 1; i <= 4; i++)
        say(i, 'Sender $i', 'Horoscope number $i\nRead it'),
    ];
    final last = say(9, 'Someone', 'Horoscope for Leo\nRead it');
    final all = [...mails, last];
    expect(place(all, [no(1), no(2), no(3), no(4)]), 'unsure');
    expect(place(all, [yes(1), yes(2), yes(3), yes(4)]), 'important');
    expect(place(all, [yes(1), yes(2), yes(3)]), 'unsure');
  });

  test('a rule for the sender and a choice for the mail win', () {
    final mails = [
      say(1, 'Store', 'Your parcel is on its way\nTrack it'),
      say(5, 'Store', 'Your parcel is on its way\nTrack it'),
    ];
    expect(
      place(mails, [no(1)], senders: {'Store': SenderRule.always}),
      'important',
    );
    expect(place(mails, [no(1), yes(5)]), 'important');
    expect(place(mails, [], senders: {'Store': SenderRule.never}), 'nowhere');
  });

  test('a rule can be read and forgotten', () {
    final mails = [
      say(1, 'Store', 'Your parcel is on its way\nTrack it'),
      say(5, 'Store', 'Your parcel is on its way\nTrack it'),
    ];
    final rule = learn(mails, [no(1)]).rules.single;
    expect(
      (rule.kind, rule.sender, rule.isWanted),
      (RuleKind.similar, 'Store', false),
    );
    final forgotten = {rule.key: DateTime(2027, 1, 2)};
    expect(learn(mails, [no(1)], forgotten).rules, isEmpty);
    expect(place(mails, [no(1)], forgotten: forgotten), 'unsure');
  });

  test('a promotion is left out, and can be brought back', () {
    final advert = say(1, 'Store', 'Mega sale\nFlat 50% off, shop now');
    expect(place([advert], []), 'left out');
    expect(place([advert], [yes(1)]), 'important');
    expect(
      place([advert, say(8, 'Store', 'Mega sale\nShop now')], [yes(1)]),
      'important',
    );
  });

  test('general talk in a group, but not class work or room changes', () {
    ChatMessage chat(int day, String text) =>
        say(day, 'Ravi', text, group: 'g');
    String after(String first, String then) =>
        place([chat(1, first), chat(5, then)], [no(1)]);
    expect(
      after('Power cut tomorrow from 9 am', 'Power cut on Friday'),
      'left out',
    );
    expect(
      after('Class shifted to room 204', 'Class shifted to room 301'),
      'important',
    );
    expect(
      after('TCS interview on 8 Jan', 'TCS interview on 18 Jan'),
      'important',
    );
  });

  test('taking back a tick forgets it', () {
    final m = say(1, 'Store', 'Your parcel is on its way');
    Tick tick(int hour, bool ticked) => Tick(
      madeAt: DateTime(2027, 1, 1, hour),
      deadlineId: 'general:d1',
      ticked: ticked,
    );
    expect(lessonsFrom([m], [tick(10, true)]).single.isWanted, isTrue);
    expect(lessonsFrom([m], [tick(10, true), tick(11, false)]), isEmpty);
  });
}
