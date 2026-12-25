/// Finds the deadline that a message like "Sorry, its 7 Jan" is about.
library;

import 'model.dart';
import 'open_questions.dart';
import 'tracked_deadline.dart';

/// How long a sender's own deadline can be put right without naming it.
const _ownWindow = Duration(hours: 24);

/// The deadlines [message] can correct, out of the [current] ones, and whether
/// they are all its sender's own: what the sender announced or changed last.
/// Otherwise it is the one mentioned last by anyone.
({List<TrackedDeadline> about, bool isOwn}) correctedBy(
  ChatMessage message,
  List<TrackedDeadline> current,
  Iterable<AskedQuestion> questions,
) {
  // What the sender said that was about a deadline, also when it only raised a
  // question.
  final own = [
    for (final known in current)
      for (final entry in known.deadline.history)
        if (entry.sender == message.sender)
          (id: entry.messageId, at: entry.at, known: known),
    for (final (:question, message: asked) in questions)
      if (asked.sender == message.sender)
        for (final known in current)
          if (question.deadlineIds.contains(known.deadline.id))
            (id: asked.id, at: asked.sentAt, known: known),
  ];
  final recent = [
    for (final said in own)
      if (message.sentAt.difference(said.at) <= _ownWindow) said,
  ];
  if (recent.isNotEmpty) {
    final last = recent.map((s) => s.at).reduce((a, b) => a.isAfter(b) ? a : b);
    // Nothing says which of two messages in a minute came last, except when
    // one is this message itself.
    final here = {
      for (final s in recent)
        if (s.id == message.id) s.known,
    };
    final about = here.isNotEmpty
        ? here
        : {
            for (final s in recent)
              if (s.at == last) s.known,
          };
    return (about: about.toList(), isOwn: true);
  }
  if (current.isEmpty) return (about: const [], isOwn: false);
  final latest = current
      .map((t) => t.mentionedAt)
      .reduce((a, b) => a > b ? a : b);
  return (
    about: [
      for (final t in current)
        if (t.mentionedAt == latest) t,
    ],
    isOwn: false,
  );
}
