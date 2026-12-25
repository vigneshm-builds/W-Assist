/// Plays a chat's messages in order and works out the list of deadlines.
library;

import 'clause.dart';
import 'clause_reader.dart';
import 'export_parser.dart';
import 'group_replay.dart';
import 'lexicon.dart';
import 'model.dart';

typedef _Read = ({ChatMessage message, List<Clause> clauses});

/// The deadlines and open questions after [messages], which may come in any
/// order. A message id repeated within a group counts once.
///
/// [edits] is always empty for now: no kind of edit exists yet.
ReplayResult replay({
  required List<ChatMessage> messages,
  required List<StudentEdit> edits,
  required List<Subject> subjects,
  required Lexicon lexicon,
}) {
  final reader = ClauseReader(lexicon, subjects);
  final groups = <String, List<_Read>>{};
  for (final message in _distinct(messages)) {
    groups.putIfAbsent(message.groupId, () => []).add((
      message: message,
      clauses: reader.read(message),
    ));
  }

  final replays = <GroupReplay>[];
  for (final group in groups.values) {
    final replay = GroupReplay(lexicon);
    for (final (:message, :clauses) in group..sort(_inOrder)) {
      replay.read(message, clauses);
    }
    replays.add(replay);
  }
  final deadlines = [for (final r in replays) ...r.deadlines]..sort(_byDueDate);
  final questions = [for (final r in replays) ...r.questions]
    ..sort(
      (a, b) => _byTime(a.message, b.message, a.question.id, b.question.id),
    );
  return ReplayResult(
    deadlines: deadlines,
    questions: [for (final q in questions) q.question],
  );
}

/// One message for each id in a group. Which copy stays depends on what the
/// copies say, never on their place in the list.
Iterable<ChatMessage> _distinct(List<ChatMessage> messages) {
  final kept = <(String, String), ChatMessage>{};
  for (final message in messages) {
    kept.update(
      (message.groupId, message.id),
      (other) => _preferred(message, other) < 0 ? message : other,
      ifAbsent: () => message,
    );
  }
  return kept.values;
}

/// Readable text comes before a deletion placeholder, and an edit before its
/// original.
int _preferred(ChatMessage a, ChatMessage b) => _firstDifference([
  _falseFirst(isDeletedPlaceholder(a.text), isDeletedPlaceholder(b.text)),
  _falseFirst(!a.edited, !b.edited),
  _falseFirst(!a.deleted, !b.deleted),
  a.sentAt.compareTo(b.sentAt),
  a.text.compareTo(b.text),
  a.sender.compareTo(b.sender),
]);

/// Exports give no seconds, so messages of one minute have no known order.
/// What takes a date away goes first, so that it never hits a date given in the
/// same minute. A change comes after the announcements, as it needs something to
/// change, and a refusal last, as it needs something to deny.
int _inOrder(_Read a, _Read b) => _firstDifference([
  a.message.sentAt.compareTo(b.message.sentAt),
  _rank(a).compareTo(_rank(b)),
  a.message.id.compareTo(b.message.id),
]);

int _rank(_Read read) {
  final types = {for (final c in read.clauses) c.type};
  if (types.contains(MessageClass.cancellation) ||
      types.contains(MessageClass.postponedNoDate)) {
    return 0;
  }
  // A correction needs what it corrects.
  if (read.clauses.every((c) => c.isCorrection)) return 3;
  if (types.contains(MessageClass.newDeadline)) return 1;
  if (types.contains(MessageClass.change)) return 2;
  return types.contains(MessageClass.confirmation) ||
          read.clauses.any((c) => c.disownsDay)
      ? 3
      : 2;
}

int _byDueDate(Deadline a, Deadline b) => _firstDifference([
  a.due.compareTo(b.due),
  a.id.compareTo(b.id),
  a.groupId.compareTo(b.groupId),
]);

int _byTime(ChatMessage a, ChatMessage b, String idA, String idB) =>
    _firstDifference([
      a.sentAt.compareTo(b.sentAt),
      idA.compareTo(idB),
      a.groupId.compareTo(b.groupId),
    ]);

int _falseFirst(bool a, bool b) => a == b ? 0 : (a ? 1 : -1);

int _firstDifference(List<int> orders) =>
    orders.firstWhere((o) => o != 0, orElse: () => 0);
