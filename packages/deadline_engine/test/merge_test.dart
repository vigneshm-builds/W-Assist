import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

DateTime at(int hour, int minute, [int second = 0]) =>
    DateTime(2027, 1, 4, hour, minute, second);

ChatMessage msg(
  String text,
  DateTime sentAt, {
  String? id,
  String groupId = 'g',
  String sender = 'Priya',
  MessageSource source = MessageSource.export,
  bool edited = false,
  bool deleted = false,
}) => ChatMessage(
  id: id ?? messageId(groupId, sentAt, text),
  groupId: groupId,
  sender: sender,
  text: text,
  sentAt: sentAt,
  source: source,
  edited: edited,
  deleted: deleted,
);

List<ChatMessage> parse(String chat) =>
    parseExport(chat, groupId: 'g').messages;

List<String> texts(List<ChatMessage> messages) => [
  for (final m in messages) m.text,
];

const placeholder = 'This message was deleted';

void main() {
  test('importing the same export twice changes nothing', () {
    final a = parse(
      '04/01/2027, 18:42 - Priya: Record due Friday\n'
      '04/01/2027, 18:42 - Priya: ok\n'
      '04/01/2027, 18:42 - Priya: ok\n'
      '04/01/2027, 18:43 - Arun: ok\n'
      '04/01/2027, 18:44 - Arun: Quiz Monday <This message was edited>\n'
      '04/01/2027, 18:45 - Priya: This message was deleted\n',
    );
    final once = mergeMessages([], a);
    expect(once, hasLength(6));
    expect(mergeMessages(once, a), once);
  });

  test('notification and export copy become one', () {
    final notification = msg(
      'Record due Friday',
      at(18, 42, 30),
      id: 'first',
      source: MessageSource.notification,
    );
    final exported = msg('record  due\nfriday', at(18, 42), sender: '~Priya S');
    final merged = mergeMessages([notification], [exported]);
    expect(merged, [notification]);

    final other = mergeMessages([exported], [notification]).single;
    expect(other.id, exported.id);
    expect(other.sender, '~Priya S');
    expect(other.text, exported.text);
    expect(other.sentAt, at(18, 42, 30));
  });

  test('two real copies in one export stay two', () {
    final a = parse(
      '04/01/2027, 18:42 - Priya: ok\n'
      '04/01/2027, 18:42 - Priya: ok\n',
    );
    final merged = mergeMessages([], a);
    expect(merged, hasLength(2));
    expect(merged[0].id, isNot(merged[1].id));
  });

  test('exactly two minutes apart is one', () {
    final merged = mergeMessages(
      [msg('ok', at(18, 42))],
      [msg('ok', at(18, 44))],
    );
    expect(merged, hasLength(1));
  });

  test('three minutes apart stays two', () {
    final merged = mergeMessages(
      [msg('ok', at(18, 42))],
      [msg('ok', at(18, 45))],
    );
    expect(merged, hasLength(2));
  });

  test('the same text in different groups stays two', () {
    final merged = mergeMessages(
      [msg('ok', at(18, 42))],
      [msg('ok', at(18, 42), groupId: 'h')],
    );
    expect(merged, hasLength(2));
  });

  test('nearest time wins over file order', () {
    final stored = [msg('ok', at(18, 43), id: 'kept')];
    final merged = mergeMessages(stored, [
      msg('ok', at(18, 42)),
      msg('ok', at(18, 43)),
    ]);
    expect([for (final m in merged) m.sentAt], [at(18, 42), at(18, 43)]);
    expect(merged.last.id, 'kept');
  });

  test('export minutes pair with notification seconds in order', () {
    final stored = [
      for (var i = 0; i < 3; i++)
        msg('ok', at(18, 42 + i, 55), source: MessageSource.notification),
    ];
    final merged = mergeMessages(stored, [
      for (var i = 0; i < 3; i++) msg('ok', at(18, 42 + i)),
    ]);
    expect(merged, stored);
  });

  test('an edit pairs with the original of its own minute', () {
    final merged = mergeMessages(
      [msg('Quiz Monday', at(18, 42, 55), id: 'kept')],
      [
        msg('Lab Friday', at(18, 43), edited: true),
        msg('Quiz Tuesday', at(18, 42), edited: true),
      ],
    );
    expect(texts(merged), ['Quiz Tuesday', 'Lab Friday']);
    expect(merged.first.id, 'kept');
  });

  test('when both copies have seconds the stored time stays', () {
    final stored = msg('ok', at(18, 42, 10));
    final merged = mergeMessages([stored], [msg('ok', at(18, 42, 20))]);
    expect(merged, [stored]);
  });

  test('milliseconds alone count as seconds', () {
    final precise = DateTime(2027, 1, 4, 18, 42, 0, 5);
    final merged = mergeMessages([msg('ok', at(18, 42))], [msg('ok', precise)]);
    expect(merged.single.sentAt, precise);
  });

  test('same sender wins over file order', () {
    final stored = [msg('ok', at(18, 42), id: 'kept')];
    final merged = mergeMessages(stored, [
      msg('ok', at(18, 42), sender: 'Arun'),
      msg('ok', at(18, 42)),
    ]);
    expect(merged, hasLength(2));
    expect(merged.singleWhere((m) => m.id == 'kept').sender, 'Priya');
    expect(merged.singleWhere((m) => m.id != 'kept').sender, 'Arun');
  });

  test('edited text replaces stored text and keeps id', () {
    final stored = msg('Quiz Monday', at(18, 42), id: 'kept');
    final merged = mergeMessages(
      [stored],
      [msg('Quiz Tuesday', at(18, 42), edited: true)],
    );
    expect(merged.single.id, 'kept');
    expect(merged.single.text, 'Quiz Tuesday');
    expect(merged.single.edited, isTrue);
  });

  test('deleted keeps text and sets flag', () {
    final stored = msg('Quiz Monday', at(18, 42), id: 'kept');
    final merged = mergeMessages(
      [stored],
      [msg(placeholder, at(18, 42), deleted: true)],
    );
    expect(merged.single.id, 'kept');
    expect(merged.single.text, 'Quiz Monday');
    expect(merged.single.deleted, isTrue);
  });

  test('paired copies keep either flag', () {
    final merged = mergeMessages(
      [msg('Quiz Monday', at(18, 42), edited: true)],
      [msg('Quiz Monday', at(18, 42), deleted: true)],
    );
    expect(merged.single.edited, isTrue);
    expect(merged.single.deleted, isTrue);
  });

  test('two possible originals: neither is changed', () {
    final stored = [msg('Quiz Monday', at(18, 42)), msg('ok', at(18, 43))];
    final edit = msg('Quiz Tuesday', at(18, 42), edited: true);
    expect(mergeMessages(stored, [edit]), [stored[0], edit, stored[1]]);
  });

  test('another sender is not edited', () {
    final merged = mergeMessages(
      [msg('Quiz Monday', at(18, 42), sender: 'Arun')],
      [msg('Quiz Tuesday', at(18, 42), edited: true)],
    );
    expect(texts(merged), ['Quiz Monday', 'Quiz Tuesday']);
  });

  test('a second edit cannot overwrite the first', () {
    final merged = mergeMessages(
      [msg('Quiz Monday', at(18, 42), id: 'kept')],
      [
        msg('Lab Friday', at(18, 43), edited: true),
        msg('Quiz Tuesday', at(18, 42), edited: true),
      ],
    );
    expect(texts(merged), ['Quiz Tuesday', 'Lab Friday']);
    expect(merged.first.id, 'kept');
  });

  for (final (name, stored) in [
    ('edited', msg('Quiz Tuesday', at(18, 42), edited: true)),
    ('deleted', msg('Quiz Monday', at(18, 42), deleted: true)),
  ]) {
    test('a live message after their $name one is added', () {
      final live = msg(
        'Bring the record',
        at(18, 43, 10),
        source: MessageSource.notification,
      );
      expect(mergeMessages([stored], [live]), [stored, live]);
    });

    test('an export copy after their $name one is dropped', () {
      final copy = msg('Bring the record', at(18, 43));
      expect(mergeMessages([stored], [copy]), [stored]);
    });
  }

  test('a live message does not fill a deletion placeholder', () {
    final stored = msg(placeholder, at(18, 42), deleted: true);
    final live = msg(
      'Bring the record',
      at(18, 43, 10),
      source: MessageSource.notification,
    );
    expect(mergeMessages([stored], [live]), [stored, live]);
  });

  test('placeholders from two senders stay two', () {
    final priya = msg(placeholder, at(18, 42), deleted: true);
    final arun = msg(placeholder, at(18, 42), sender: 'Arun', deleted: true);
    final merged = mergeMessages(mergeMessages([], [priya]), [arun]);
    expect([for (final m in merged) m.sender], ['Priya', 'Arun']);
  });

  group('arrival order does not matter', () {
    final original = msg(
      'Quiz Monday',
      at(18, 42, 30),
      source: MessageSource.notification,
    );
    // A late original counts as the older copy only when it is from an export.
    final exported = msg('Quiz Monday', at(18, 42));
    ({String text, DateTime sentAt, bool edited, bool deleted}) state(
      ChatMessage m,
    ) => (text: m.text, sentAt: m.sentAt, edited: m.edited, deleted: m.deleted);

    test('for an edit', () {
      final edit = msg('Quiz Tuesday', at(18, 42), edited: true);
      final expected = (
        text: 'Quiz Tuesday',
        sentAt: at(18, 42, 30),
        edited: true,
        deleted: false,
      );
      final forward = mergeMessages([original], [edit]);
      final backward = mergeMessages([edit], [exported]);
      expect(state(forward.single), expected);
      expect(state(backward.single), (
        text: 'Quiz Tuesday',
        sentAt: at(18, 42),
        edited: true,
        deleted: false,
      ));
      expect(backward.single.id, edit.id);
    });

    test('for a deletion', () {
      final deletion = msg(placeholder, at(18, 42), deleted: true);
      final expected = (
        text: 'Quiz Monday',
        sentAt: at(18, 42, 30),
        edited: false,
        deleted: true,
      );
      final forward = mergeMessages([original], [deletion]);
      final backward = mergeMessages([deletion], [exported]);
      expect(state(forward.single), expected);
      expect(state(backward.single), (
        text: 'Quiz Monday',
        sentAt: at(18, 42),
        edited: false,
        deleted: true,
      ));
      expect(backward.single.id, deletion.id);
    });

    test('for a deletion with a direction mark', () {
      final deletion = msg('\u200e$placeholder', at(18, 42), deleted: true);
      final backward = mergeMessages([deletion], [exported]);
      expect(backward.single.text, 'Quiz Monday');
    });
  });

  test('importing an applied change again changes nothing', () {
    final original = [msg('Quiz Monday', at(18, 42, 30))];
    for (final change in [
      msg('Quiz Tuesday', at(18, 42), edited: true),
      msg(placeholder, at(18, 42), deleted: true),
    ]) {
      final once = mergeMessages(original, [change]);
      expect(mergeMessages(once, [change]), once);
    }
  });

  test('an old copy of a deleted message with stored text is dropped', () {
    final stored = [msg('Quiz Monday', at(18, 42), deleted: true)];
    final merged = mergeMessages(stored, [msg('Quiz Sunday', at(18, 42))]);
    expect(merged, stored);
  });

  test('two edited counterparts: the unedited copy is added', () {
    final merged = mergeMessages(
      [
        msg('Quiz Tuesday', at(18, 42), edited: true),
        msg('Lab Friday', at(18, 43), edited: true),
      ],
      [msg('Quiz Monday', at(18, 42))],
    );
    expect(merged, hasLength(3));
  });

  test('a new message with a used id gets the next free suffix', () {
    final base = messageId('g', at(18, 42), 'ok');
    final stored = [
      msg('ok', at(18, 42)),
      msg('moved', at(18, 42), id: '$base-1', sender: 'Arun'),
    ];
    final merged = mergeMessages(stored, [
      msg('ok', at(18, 42)),
      msg('ok', at(18, 42), id: '$base-1'),
    ]);
    expect([for (final m in merged) m.id], [base, '$base-1', '$base-2']);
  });

  test('a new message reusing the id of an edited one gets a suffix', () {
    final base = messageId('g', at(18, 42), 'Quiz Monday');
    final stored = [msg('Quiz Tuesday', at(18, 42), id: base, edited: true)];
    final merged = mergeMessages(stored, [
      msg('Quiz Monday', at(18, 42), sender: 'Arun'),
    ]);
    expect([for (final m in merged) m.id], [base, '$base-1']);
  });

  test('sorted by time, ties in stored then file order', () {
    final stored = [for (var i = 0; i < 40; i++) msg('s$i', at(18, 42))];
    final incoming = [
      for (var i = 0; i < 40; i++) msg('i$i', at(18, 42), sender: 'Arun'),
      msg('early', at(18, 0)),
    ];
    expect(texts(mergeMessages(stored, incoming)), [
      'early',
      ...texts(stored),
      ...texts(incoming.sublist(0, 40)),
    ]);
  });

  test('inputs are not modified', () {
    final stored = [msg('b', at(18, 50)), msg('a', at(18, 42))];
    final incoming = [msg('a2', at(18, 42), edited: true)];
    final storedBefore = [...stored];
    final incomingBefore = [...incoming];
    mergeMessages(stored, incoming);
    expect(stored, storedBefore);
    expect(incoming, incomingBefore);
  });

  test('pieces equal whole', () {
    final first = parse(
      '04/01/2027, 18:00 - Priya: Record due Friday\n'
      '04/01/2027, 18:01 - Arun: ok\n'
      '04/01/2027, 18:01 - Arun: ok\n',
    );
    final second = parse(
      '04/01/2027, 18:10 - Priya: ok\n'
      '04/01/2027, 18:11 - Arun: moved to Monday\n',
    );
    List<(String, DateTime)> view(List<ChatMessage> messages) => [
      for (final m in messages) (m.text, m.sentAt),
    ];
    final whole = view(mergeMessages([], [...first, ...second]));
    expect(view(mergeMessages(mergeMessages([], first), second)), whole);
    expect(view(mergeMessages(mergeMessages([], second), first)), whole);
  });

  test('a year of a busy group merges quickly', () {
    final year = [
      for (var i = 0; i < 50000; i++)
        msg(
          i.isEven ? 'ok' : 'message $i',
          DateTime(2027).add(Duration(minutes: i * 10)),
          id: 'm$i',
        ),
    ];
    final merged = mergeMessages(year, year);
    expect(merged, year);
  }, timeout: const Timeout(Duration(seconds: 10)));
}
