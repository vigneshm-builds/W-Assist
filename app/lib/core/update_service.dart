/// Keeps the list of deadlines in step with the messages and the edits.
library;

import 'dart:isolate';

import 'package:deadline_engine/deadline_engine.dart';

import '../data/radar_store.dart';
import 'changes.dart';
import 'mail.dart';

typedef ReplayInput = ({
  List<ChatMessage> messages,
  List<StudentEdit> edits,
  List<Subject> subjects,
  String lexicon,
  Map<String, String> words,
  Map<String, SenderRule> senders,
  Learned learned,
});

typedef Replayer = Future<ReplayResult> Function(ReplayInput input);

ReplayResult replayNow(ReplayInput input) => replayAll(
  messages: input.messages,
  edits: input.edits,
  subjects: input.subjects,
  lexicon: Lexicon.fromJson(input.lexicon, taught: input.words),
  senders: input.senders,
  learned: input.learned,
);

/// Off the thread that draws the screen: a long chat takes seconds.
Future<ReplayResult> replayInIsolate(ReplayInput input) =>
    Isolate.run(() => replayNow(input));

class Update {
  final ReplayResult result;
  final List<ChatMessage> messages;
  final List<Change> changes;

  /// What matters without a date and was not known before.
  final List<Finding> found;

  /// How many messages were new.
  final int added;

  const Update({
    required this.result,
    required this.messages,
    required this.changes,
    required this.found,
    required this.added,
  });
}

class UpdateService {
  final RadarStore store;
  final String lexicon;
  final Replayer replayer;
  final DateTime Function() clock;
  Future<void> _last = Future.value();

  late MailSorter sorter = MailSorter(lexiconWith(const {}));

  Lexicon lexiconWith(Map<String, String> words) =>
      Lexicon.fromJson(lexicon, taught: words);

  /// Makes [sorter] read with the words the student taught.
  Future<void> readWords() async =>
      sorter = MailSorter(lexiconWith(await store.words()));

  UpdateService({
    required this.store,
    required this.lexicon,
    this.replayer = replayInIsolate,
    this.clock = DateTime.now,
  });

  /// What the student's choices teach: those about every mail account, and
  /// those about [groupId] when it is a chat.
  Future<Learned> learned([String? groupId]) async {
    final lessons = <Lesson>[];
    for (final group in await store.groups()) {
      if (!isMailGroup(group.id) && groupId != null && group.id != groupId) {
        continue;
      }
      final edits = await store.edits(group.id);
      if (edits.isEmpty) continue;
      lessons.addAll(lessonsFrom(await store.messages(group.id), edits));
    }
    return Learned(lessons, forgotten: await store.forgotten());
  }

  /// Reads what is waiting, then [imported], and works out the list again.
  /// Updates run one after another.
  Future<Update> update(String groupId, {List<ChatMessage>? imported}) {
    final next = _last.then((_) => _update(groupId, imported));
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<Update> _update(String groupId, List<ChatMessage>? imported) async {
    final stored = await store.messages(groupId);
    final waiting = await store.queued(groupId);
    // The queue goes first: an export may hold an edited copy of what is in it.
    var messages = waiting.isEmpty
        ? stored
        : mergeMessages(stored, [for (final q in waiting) q.message]);
    if (imported != null) messages = mergeMessages(messages, imported);
    final result = await replayer((
      messages: messages,
      edits: await store.edits(groupId),
      subjects: await store.subjects(),
      lexicon: lexicon,
      words: await store.words(),
      senders: await store.senders(),
      learned: await learned(groupId),
    ));
    // A mail nobody decided on is not kept for ever.
    final limit = clock().subtract(const Duration(days: keptFindingDays));
    final leftOutLimit = clock().subtract(
      const Duration(days: keptLeftOutDays),
    );
    final old = {
      for (final f in result.unsure)
        if (f.at.isBefore(limit)) f.messageId,
      // What was said in a chat stays: the chat is read again from the start.
      for (final f in result.leftOut)
        if (isMailGroup(f.groupId) && f.at.isBefore(leftOutLimit)) f.messageId,
    };
    if (old.isNotEmpty) {
      messages = [
        for (final m in messages)
          if (!old.contains(m.id)) m,
      ];
    }
    final changes = changesBetween(
      await store.shown(groupId),
      result.deadlines,
    );
    await store.saveUpdate(
      groupId: groupId,
      messages: messages,
      shown: [for (final d in result.deadlines) Shown.of(d)],
      handledTo: waiting.lastOrNull?.seq,
      checkedTo: imported == null || imported.isEmpty
          ? null
          : imported
                .map((m) => m.sentAt)
                .reduce((a, b) => a.isAfter(b) ? a : b),
    );
    return Update(
      result: result,
      messages: messages,
      changes: changes,
      found: [
        for (final f in result.notices)
          if (!f.ticked && waiting.any((q) => q.message.id == f.messageId)) f,
      ],
      added: messages.length - stored.length,
    );
  }
}
