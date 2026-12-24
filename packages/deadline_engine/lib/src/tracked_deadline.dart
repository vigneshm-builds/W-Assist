/// A deadline during the replay, with the changes that can still conflict.
library;

import 'announcement.dart';
import 'model.dart';

const _conflictWindow = Duration(hours: 6);

/// A new date someone gave, and the deadline as it was before.
typedef StatedDate = ({ChatMessage message, Deadline before, DueDate date});

class TrackedDeadline {
  Deadline deadline;

  /// Position in the chat of the last message in its history.
  int mentionedAt;

  /// The date before the last move, if the current date comes from one.
  DueDate? movedFrom;

  final _stated = <StatedDate>[];

  TrackedDeadline(this.deadline, this.mentionedAt);

  /// Adds [message] to the history as having left the deadline at [to].
  void record(
    ChatMessage message,
    int position,
    DueDate? to,
    List<String> reasons,
  ) {
    mentionedAt = position;
    deadline = deadline.copyWith(
      history: [
        ...deadline.history,
        HistoryEntry(
          messageId: message.id,
          sender: message.sender,
          at: message.sentAt,
          from: deadline.due,
          to: to,
          reasons: reasons,
        ),
      ],
      messageIds: {...deadline.messageIds, message.id},
    );
  }

  /// Counts [message] as a change to this deadline.
  void countChange(ChatMessage message) {
    deadline = deadline.copyWith(
      revision: deadline.revision + 1,
      flags: {
        ...deadline.flags,
        if (message.deleted) DeadlineFlag.sourceDeleted,
      },
    );
  }

  void addStated(StatedDate stated) => _stated.add(stated);

  /// What was said before no longer counts, as after a cancellation.
  void forgetStated() {
    _stated.clear();
    movedFrom = null;
  }

  /// The deadline before every date given recently as [message] was sent, also
  /// those their own sender took back.
  Deadline beforeRecent(ChatMessage message) => _stated
      .firstWhere((s) => _isRecent(s, message), orElse: () => _stated.last)
      .before;

  bool _isRecent(StatedDate stated, ChatMessage message) =>
      message.sentAt.difference(stated.message.sentAt) <= _conflictWindow;

  /// The recent dates that disagree with [date] from [message], oldest first.
  /// Only the last word of each other sender counts. The sender's own earlier
  /// word is corrected, not contradicted, unless both have the same time: then
  /// nobody knows which came last.
  List<StatedDate> disagreeing(ChatMessage message, DueDate date) {
    final heard = <String>{};
    final found = <StatedDate>[];
    for (final stated in _stated.reversed) {
      final other = stated.message;
      if (!_isRecent(stated, message)) break;
      final own = other.sender == message.sender;
      if (own && (other.sentAt != message.sentAt || other.id == message.id)) {
        continue;
      }
      if (!own && !heard.add(other.sender)) continue;
      if (!agree(stated.date, date)) found.add(stated);
    }
    return found.reversed.toList();
  }
}
