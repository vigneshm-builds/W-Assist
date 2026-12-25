/// Keeps the list of deadlines in step with the messages and the edits.
library;

import 'dart:isolate';

import 'package:deadline_engine/deadline_engine.dart';

import '../data/radar_store.dart';
import 'changes.dart';

typedef ReplayInput = ({
  List<ChatMessage> messages,
  List<StudentEdit> edits,
  List<Subject> subjects,
  String lexicon,
});

typedef Replayer = Future<ReplayResult> Function(ReplayInput input);

ReplayResult replayNow(ReplayInput input) => replay(
  messages: input.messages,
  edits: input.edits,
  subjects: input.subjects,
  lexicon: Lexicon.fromJson(input.lexicon),
);

/// Off the thread that draws the screen: a long chat takes seconds.
Future<ReplayResult> replayInIsolate(ReplayInput input) =>
    Isolate.run(() => replayNow(input));

class Update {
  final ReplayResult result;
  final List<ChatMessage> messages;
  final List<Change> changes;

  /// How many messages were new.
  final int added;

  const Update({
    required this.result,
    required this.messages,
    required this.changes,
    required this.added,
  });
}

class UpdateService {
  final RadarStore store;
  final String lexicon;
  final Replayer replayer;
  Future<void> _last = Future.value();

  UpdateService({
    required this.store,
    required this.lexicon,
    this.replayer = replayInIsolate,
  });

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
    ));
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
      added: messages.length - stored.length,
    );
  }
}
