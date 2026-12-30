import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/update_service.dart';
import 'package:deadline_radar/data/edit_codec.dart';
import 'package:deadline_radar/data/radar_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late RadarStore store;
  late UpdateService service;
  final quiz = say('DBMS quiz on 8 Jan', at(4));
  final earlier = say('DBMS quiz preponed to 7 Jan', at(5), by: 'Priya');

  setUp(() async {
    store = await openStore();
    service = serviceFor(store);
  });
  tearDown(() => store.close());

  Future<Update> import(List<ChatMessage> messages) =>
      service.update(classGroup.id, imported: messages);

  List<String> seen(Update update) => [
    for (final c in update.changes)
      '${c.kind.name} ${c.title} ${c.before?.day.day}->${c.after?.day.day}',
  ];

  test('importing twice changes nothing', () async {
    final first = await import([quiz, earlier]);
    expect(seen(first), ['added DBMS quiz null->7']);
    expect(first.added, 2);
    final second = await import([quiz, earlier]);
    expect(second.changes, isEmpty);
    expect(second.added, 0);
    expect(second.result.deadlines, first.result.deadlines);
  });

  test('a notification and its copy in an export are one message', () async {
    await store.enqueue(
      say('DBMS quiz on 8 Jan', at(4, 9).add(const Duration(seconds: 40))),
    );
    expect((await service.update(classGroup.id)).added, 1);
    expect(await store.queued(classGroup.id), isEmpty);
    expect((await import([quiz])).added, 0);
  });

  test('edits survive a new import', () async {
    final id = (await import([quiz])).result.deadlines.single.id;
    await store.addEdit(
      classGroup.id,
      Tick(madeAt: at(4, 12), deadlineId: id, ticked: true),
    );
    await store.addEdit(
      classGroup.id,
      SetDate(madeAt: at(4, 13), deadlineId: id, due: jan(6)),
    );
    final d = (await import([quiz, earlier])).result.deadlines.single;
    expect((d.ticked, d.due), (true, jan(6)));
  });

  test(
    'an older message found later that changes a date is reported',
    () async {
      await import([quiz]);
      final update = await import([
        say('DBMS quiz on 6 Jan', at(3)),
        quiz,
        say('DBMS quiz preponed to 7 Jan', at(4, 10), by: 'Priya'),
      ]);
      expect(seen(update), ['earlier DBMS quiz 8->6']);
      // The later dates are not taken over silently.
      expect(update.result.questions, isNotEmpty);
    },
  );

  test('an earlier date comes before all other changes', () async {
    await import([quiz, say('OS record due 11 Jan', at(4, 10))]);
    final update = await import([
      say('Maths assignment due 6 Jan', at(4, 11)),
      say('OS record cancelled', at(4, 12)),
      earlier,
    ]);
    expect(seen(update), [
      'earlier DBMS quiz 8->7',
      'added Maths assignment null->6',
      'cancelled OS record 11->11',
    ]);
  });

  test('stopping halfway loses nothing', () async {
    await store.enqueue(quiz);
    final broken = UpdateService(
      store: store,
      lexicon: lexiconJson,
      replayer: (_) async => throw StateError('stopped'),
    );
    await expectLater(broken.update(classGroup.id), throwsStateError);
    expect(await store.queued(classGroup.id), hasLength(1));
    expect(await store.messages(classGroup.id), isEmpty);
    // The next one still runs.
    expect(seen(await service.update(classGroup.id)), [
      'added DBMS quiz null->8',
    ]);
  });

  test('updates run one after another', () async {
    final both = await Future.wait([
      import([quiz]),
      import([earlier]),
    ]);
    expect(both.last.result.deadlines.single.due, jan(7));
    expect(await store.messages(classGroup.id), hasLength(2));
  });

  test('says how far the messages were seen and checked', () async {
    await import([quiz]);
    await store.enqueue(say('ok', at(9), source: MessageSource.notification));
    await service.update(classGroup.id);
    var group = (await store.groups()).firstWhere((g) => g.id == classGroup.id);
    expect((group.lastSeen, group.checkedTo), (at(9), at(4)));
    // An old export does not turn it back.
    await import([say('hi', at(2))]);
    group = (await store.groups()).firstWhere((g) => g.id == classGroup.id);
    expect((group.lastSeen, group.checkedTo), (at(9), at(4)));
  });

  test('everything is still there after opening the file again', () async {
    final folder = Directory.systemTemp.createTempSync('radar');
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/radar.db';
    final first = await openStore(path);
    await serviceFor(first).update(classGroup.id, imported: [quiz]);
    final messages = await first.messages(classGroup.id);
    await first.close();
    final again = await openStore(path);
    expect(await again.messages(classGroup.id), messages);
    expect(await again.shown(classGroup.id), hasLength(1));
    expect(await again.subjects(), hasLength(3));
    await again.deleteAll();
    expect(await again.messages(classGroup.id), isEmpty);
    expect((await again.groups()).single.id, ownGroup.id);
    await again.close();
  });

  test('every kind of edit is stored and read back', () {
    for (final edit in <StudentEdit>[
      Tick(madeAt: at(4), deadlineId: 'a', ticked: false),
      SetDate(madeAt: at(4), deadlineId: 'a', due: jan(6, 17)),
      Dismiss(madeAt: at(4), deadlineId: 'a'),
      UndoChange(madeAt: at(4), deadlineId: 'a', messageId: 'm'),
      AnswerDeadline(
        madeAt: at(4),
        questionId: 'q',
        deadlineId: null,
        isNew: true,
      ),
      AnswerDate(madeAt: at(4), questionId: 'q', due: jan(6)),
      AddByHand(
        madeAt: at(4),
        id: 'h',
        groupId: 'own',
        title: 'Fees',
        due: jan(9),
      ),
    ]) {
      expect(editFromJson(editToJson(edit)), edit);
    }
  });

  test('a real isolate gives the same list', () async {
    final input = (
      messages: [quiz, earlier],
      edits: const <StudentEdit>[],
      subjects: await store.subjects(),
      lexicon: lexiconJson,
      words: const <String, String>{},
      senders: const <String, SenderRule>{},
      learned: Learned.nothing,
    );
    expect(
      (await replayInIsolate(input)).deadlines,
      replayNow(input).deadlines,
    );
  });
}
