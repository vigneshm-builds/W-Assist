/// Plays a chat's messages in order and works out the list of deadlines.
library;

import 'announcement.dart';
import 'clause.dart';
import 'clause_reader.dart';
import 'clause_topic.dart';
import 'export_parser.dart';
import 'group_replay.dart';
import 'lexicon.dart';
import 'model.dart';
import 'student_edits.dart';

typedef _Read = ({ChatMessage message, List<Clause> clauses});

/// The deadlines and open questions after [messages], which may come in any
/// order. A message id repeated within a group counts once.
///
/// [edits] may come in any order too. They are laid over what the messages say,
/// so they hold however often and in whatever pieces the chat is imported. One
/// that fits nothing is ignored.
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

  final ordered = StudentEdits.inOrder(edits.where((e) => e is! Remark));
  for (final edit in ordered) {
    if (edit is AddByHand) groups.putIfAbsent(edit.groupId, () => []);
  }

  final topicOf = _titleReader(lexicon, subjects);
  final replays = [
    for (final MapEntry(key: id, value: chat) in groups.entries)
      _replayGroup(_inOrder(chat), [
        for (final edit in ordered)
          if (edit is! AddByHand || edit.groupId == id) edit,
      ], (edits) => GroupReplay(lexicon, edits, topicOf: topicOf)),
  ];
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

/// Replays one group. What an undo takes away depends on the list the student
/// saw, so each needs a replay of its own up to then.
GroupReplay _replayGroup(
  List<_Read> chat,
  List<StudentEdit> edits,
  GroupReplay Function(StudentEdits) start,
) {
  final sentAt = {for (final r in chat) r.message.id: r.message.sentAt};
  final undone = <UndoneChange>[];
  for (final (count, edit) in edits.indexed) {
    if (edit is! UndoChange) continue;
    final changedAt = sentAt[edit.messageId];
    if (changedAt == null) continue;
    final until = changedAt.isAfter(edit.madeAt) ? changedAt : edit.madeAt;
    final before = _play(
      chat.takeWhile((r) => !r.message.sentAt.isAfter(until)),
      StudentEdits(edits, [...undone], count: count),
      start,
    );
    if (before.undone(edit) case final change?) undone.add(change);
  }
  return _play(chat, StudentEdits(edits, undone), start);
}

GroupReplay _play(
  Iterable<_Read> chat,
  StudentEdits edits,
  GroupReplay Function(StudentEdits) start,
) {
  final replay = start(edits);
  var next = 0;
  for (final (:message, :clauses) in chat) {
    while (next < edits.timed.length &&
        _mayFollow(message, edits.timed[next].madeAt)) {
      replay.apply(edits.timed[next++]);
    }
    replay.read(message, clauses);
  }
  edits.timed.skip(next).forEach(replay.apply);
  return replay;
}

/// Whether [message] can be newer than an edit made at [madeAt]. In an export
/// it has no seconds, so in the same minute nobody knows.
bool _mayFollow(ChatMessage message, DateTime madeAt) {
  final sentAt = message.sentAt;
  return sentAt.isAfter(madeAt) ||
      sentAt ==
          DateTime(
            madeAt.year,
            madeAt.month,
            madeAt.day,
            madeAt.hour,
            madeAt.minute,
          );
}

/// Reads what the title of a deadline added by hand is about, as it would be
/// read in a message.
Topic Function(String) _titleReader(Lexicon lexicon, List<Subject> subjects) {
  final topics = TopicReader(lexicon, [
    for (final s in subjects)
      for (final alias in [s.name, ...s.aliases])
        if (alias.trim().isNotEmpty)
          (TopicReader.aliasPattern(lexicon, alias.trim()), s.name),
  ]);
  return (title) => topics.topic((
    text: title,
    normalised: lexicon.normalise(title),
    dates: const [],
  ));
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
/// change, and a refusal last, as it needs something to deny. The other news in
/// its message waits with it only if it may deny something of that minute.
List<_Read> _inOrder(List<_Read> chat) {
  final ranked = [for (final read in chat) (read, _rank(read, chat))]
    ..sort(
      (a, b) => _firstDifference([
        a.$1.message.sentAt.compareTo(b.$1.message.sentAt),
        a.$2.compareTo(b.$2),
        a.$1.message.id.compareTo(b.$1.message.id),
      ]),
    );
  return [for (final (read, _) in ranked) read];
}

int _rank(_Read read, List<_Read> chat) {
  final types = {for (final c in read.clauses) c.type};
  if (types.contains(MessageClass.cancellation) ||
      types.contains(MessageClass.postponedNoDate)) {
    return 0;
  }
  // A correction needs what it corrects.
  if (types.isNotEmpty && read.clauses.every((c) => c.isCorrection)) return 6;
  // "DBMS quiz is at 3 pm" may be about work announced in the same minute.
  final first =
      read.clauses.any(
        (c) =>
            c.type == MessageClass.newDeadline &&
            !(c.date?.dayAssumed ?? false),
      )
      ? 1
      : 2;
  final announces = types.contains(MessageClass.newDeadline);
  final changes = types.contains(MessageClass.change);
  final refusals = [
    for (final c in read.clauses)
      if (c.disownsDay || c.type == MessageClass.confirmation) c,
  ];
  final isNews = announces || changes;
  if (refusals.isNotEmpty && !isNews) return 5;
  if (!refusals.any((c) => _mayDenyInMinute(c, read, chat))) {
    return announces ? first : 3;
  }
  if (refusals.any((c) => c.date != null)) return 5;

  bool isAbout(MessageClass type) => refusals.every(
    (refusal) => read.clauses.any(
      (c) => c.type == type && sameWork(c.topic, refusal.topic),
    ),
  );
  // "Not cancelled, just moved to 8 Jan" can itself be refused, and "OS record
  // due 11 Jan. No extension" changed, unless it only repeats an old date.
  if (isAbout(MessageClass.change)) return 3;
  final isFirst = !read.clauses.any(
    (c) =>
        c.type == MessageClass.newDeadline &&
        _wasAnnounced(c.topic, read.message.sentAt, chat),
  );
  return isAbout(MessageClass.newDeadline) && isFirst ? first : 4;
}

/// Whether another message in the minute of [read] may have moved what
/// [refusal] is about.
bool _mayDenyInMinute(Clause refusal, _Read read, List<_Read> chat) {
  final sentAt = read.message.sentAt;
  return chat.any(
    (r) =>
        r.message.sentAt == sentAt &&
        r.message.id != read.message.id &&
        r.clauses.any(
          (c) =>
              (couldName(c.topic, refusal.topic) ||
                  couldName(refusal.topic, c.topic)) &&
              (c.type == MessageClass.change ||
                  c.type == MessageClass.newDeadline &&
                      _wasAnnounced(c.topic, sentAt, chat)),
        ),
  );
}

/// Whether a message before [time] announced the work [topic] is about.
bool _wasAnnounced(Topic topic, DateTime time, List<_Read> chat) => chat.any(
  (r) =>
      r.message.sentAt.isBefore(time) &&
      r.clauses.any(
        (c) => c.type == MessageClass.newDeadline && sameWork(topic, c.topic),
      ),
);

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
