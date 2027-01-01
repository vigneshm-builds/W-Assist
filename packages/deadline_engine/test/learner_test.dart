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

  group('Tamil filler', () {
    const group = 'class';
    final removed = [
      say(1, 'A', 'Cricket 6 maniku, ellarum venum', group: group),
      say(2, 'B', 'Padam 8 maniku, ellarum venum', group: group),
    ];

    test('is no name, so it hides nothing', () {
      for (final text in [
        'Hackathon ku team venum da, 23 Jan',
        'Quanta la shortlist aanavanga 2 maniku report pannanum 9 Jan',
        'Industry expert pesa varanga 7 Jan, ellarum attend pannunga',
      ]) {
        final all = [...removed, say(4, 'C', text, group: group)];
        expect(place(all, [no(1), no(2)]), 'important', reason: text);
      }
    });

    test('a real name that was removed twice is still left out', () {
      final all = [
        say(1, 'A', 'Cricket 6 Jan ku iruku, vaanga', group: group),
        say(2, 'B', 'Cricket practice 7 Jan, ellarum varanum', group: group),
        say(4, 'C', 'Cricket pakka polam 9 Jan', group: group),
      ];
      expect(place(all, [no(1), no(2)]), 'left out');
      expect(
        learn(all, [
          no(1),
          no(2),
        ]).rules.where((r) => r.kind == RuleKind.name).map((r) => r.example),
        ['cricket'],
      );
    });

    test('a rule forgotten before filler was known stays forgotten', () {
      final all = [
        removed.first,
        say(4, 'C', 'Cricket 7 maniku, ellarum venum', group: group),
      ];
      final learned = learn(
        all,
        [no(1)],
        {'similar\n$group\ncricket maniku ellarum venum': DateTime(2027, 1, 3)},
      );
      expect(learned.rules, isEmpty);
    });
  });

  group('probably not for you', () {
    const group = 'class';
    const sports = ['Cricket match', 'Football trials', 'Cricket practice'];
    const jobs = ['Placement talk', 'Nimbus placement OA', 'Placement drive'];

    /// Eleven removed about sport and eleven wanted about jobs, each in its
    /// own words.
    final said = [
      for (var i = 0; i < 22; i++)
        ChatMessage(
          id: 'd$i',
          groupId: group,
          sender: 'A',
          text:
              '${(i.isEven ? sports : jobs)[i ~/ 2 % 3]} '
              '${String.fromCharCode(97 + i) * 4} on 28 Jan',
          sentAt: DateTime(2027, 1, 1, i),
          source: MessageSource.notification,
          edited: false,
          deleted: false,
        ),
    ];
    final taps = [
      for (var i = 0; i < 22; i++)
        if (i.isEven)
          Dismiss(madeAt: DateTime(2027, 1, 2, i), deadlineId: 'general:d$i')
        else
          Tick(
            madeAt: DateTime(2027, 1, 2, i),
            deadlineId: 'general:d$i',
            ticked: true,
          ),
    ];

    /// What the list holds of [more], said after the lessons.
    List<Deadline> listed(
      List<String> more, [
      List<StudentEdit> own = const [],
    ]) {
      final all = [
        ...said,
        for (final (i, text) in more.indexed)
          ChatMessage(
            id: 'new$i',
            groupId: group,
            sender: 'Z',
            text: text,
            sentAt: DateTime(2027, 1, 5, i),
            source: MessageSource.notification,
            edited: false,
            deleted: false,
          ),
      ];
      final edits = [...taps, ...own];
      return replayAll(
        messages: all,
        edits: edits,
        subjects: const [],
        lexicon: lexicon,
        senders: const {},
        learned: learn(all, edits),
      ).deadlines.where((d) => d.id.startsWith('general:new')).toList();
    }

    test('a marked item stays listed, and one tap takes the mark away', () {
      // The heading names nothing that was removed, so no rule speaks.
      const text = 'Zeta group\nCricket practice trials on 9 Jan';
      final marked = listed([text]).single;
      expect(marked.flags, contains(DeadlineFlag.unlikely));
      expect(marked.status, DeadlineStatus.open);
      expect(marked.reminderDates, isNotEmpty);
      final kept = listed(
        [text],
        [
          AnswerDeadline(
            madeAt: DateTime(2027, 1, 6),
            questionId: marked.id,
            deadlineId: null,
            isNew: true,
          ),
        ],
      ).single;
      expect(kept.flags, isNot(contains(DeadlineFlag.unlikely)));
    });

    bool isUnlikely(String text, List<StudentEdit> edits) =>
        learn(said, edits).isUnlikely(say(5, 'Z', text, group: group));

    test('what is like the removed is marked, the rest is not', () {
      expect(isUnlikely('Trials and practice, 9 Jan', taps), isTrue);
      expect(isUnlikely('Placement OA on 9 Jan', taps), isFalse);
      expect(isUnlikely('Something else on 9 Jan', taps), isFalse);
    });

    test('keeping one takes the mark off others like it, sent before', () {
      const texts = [
        'Zeta group\nCricket practice trials on 9 Jan',
        'Zeta group\nCricket practice trials on 28 Jan',
      ];
      final marked = listed(texts);
      expect(marked, hasLength(2));
      for (final d in marked) {
        expect(d.flags, contains(DeadlineFlag.unlikely));
      }
      final kept = listed(texts, [
        AnswerDeadline(
          madeAt: DateTime(2027, 1, 6),
          questionId: marked.first.id,
          deadlineId: null,
          isNew: true,
        ),
      ]);
      expect(kept, hasLength(2));
      for (final d in kept) {
        expect(d.flags, isNot(contains(DeadlineFlag.unlikely)));
      }
    });

    test('a later message moves a marked item, and a day off unmarks it', () {
      const first = 'Zeta group\nCricket practice trials on 9 Jan';
      final moved = listed([first, 'Cricket practice trials moved to 12 Jan']);
      expect(moved.single.due.day, DateTime(2027, 1, 12));
      expect(moved.single.flags, contains(DeadlineFlag.unlikely));
      final off = listed([
        first,
        'Cricket practice trials moved to 12 Jan. It is a holiday',
      ]);
      expect(off.single.due.day, DateTime(2027, 1, 12));
      expect(off.single.flags, isNot(contains(DeadlineFlag.unlikely)));
    });

    test('a name kept later counts for what was sent before', () {
      // All else in it speaks against it.
      const text = 'Zeta group\nCricket match, football trials, practice';
      final kept = say(5, 'Z', 'Zeta visit on 9 Jan', group: group);
      final before = say(4, 'Z', text, group: group);
      Learned after(List<StudentEdit> own) =>
          learn([...said, kept], [...taps, ...own]);
      expect(after(const []).isUnlikely(before), isTrue);
      expect(after([yes(5)]).isUnlikely(before), isFalse);
    });

    test('not before twenty choices, nor from one sort of choice', () {
      const text = 'Trials and practice, 9 Jan';
      expect(isUnlikely(text, taps.take(19).toList()), isFalse);
      expect(isUnlikely(text, taps.whereType<Dismiss>().toList()), isFalse);
      expect(isUnlikely(text, const []), isFalse);
    });

    test('who removes nearly all does not get the unknown marked', () {
      // Everything about sport, and only two about jobs.
      final mostly = [...taps.whereType<Dismiss>(), ...taps.whereType<Tick>()];
      final removed = [
        for (final (i, e) in mostly.indexed)
          i < 20
              ? Dismiss(
                  madeAt: e.madeAt,
                  deadlineId: e is Tick
                      ? e.deadlineId
                      : (e as Dismiss).deadlineId,
                )
              : e,
      ];
      expect(isUnlikely('Library tour on 9 Jan', removed), isFalse);
      expect(isUnlikely('Cricket trials on 9 Jan', removed), isTrue);
    });

    test('never a fee, a form, class work or a day off', () {
      for (final text in [
        'Cricket trials fee to be paid by 9 Jan',
        'Football trials practice form by 9 Jan',
        'Practice exam on 9 Jan',
        'Trials practice, holiday on 9 Jan',
      ]) {
        expect(isUnlikely(text, taps), isFalse, reason: text);
      }
    });

    test('a mail is never marked', () {
      expect(
        learn(said, taps).isUnlikely(say(5, 'Z', 'Trials and practice')),
        isFalse,
      );
    });
  });
}
