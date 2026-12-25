/// A deadline during the replay, with the changes that can still conflict.
library;

import 'announcement.dart';
import 'model.dart';

/// How long a stated date can be contradicted.
const conflictWindow = Duration(hours: 6);
const _echoWindow = Duration(hours: 24);
const _repeatWindow = Duration(hours: 1);

/// A new date someone gave, and the deadline as it was before.
typedef StatedDate = ({ChatMessage message, Deadline before, DueDate date});

class TrackedDeadline {
  Deadline deadline;

  /// Position in the chat of the last message in its history.
  int mentionedAt;

  /// The change that set the current date, if one did.
  StatedDate? lastMove;

  /// The message that last gave this deadline a date.
  String datedBy;

  final _stated = <StatedDate>[];

  /// Who gave the current date themselves since it was set, each with the last
  /// message that did.
  final _confirmedBy = <String, String>{};

  TrackedDeadline(this.deadline, this.mentionedAt, {required this.datedBy});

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

  void addStated(StatedDate stated) {
    _stated.add(stated);
    _confirmedBy.remove(stated.message.sender);
  }

  /// The date is now the one [move] gives.
  void moveTo(StatedDate move) {
    lastMove = move;
    _confirmedBy.clear();
  }

  /// The sender of [message] gave the date the deadline already has, or passed
  /// on the move that set it.
  void confirmDate(ChatMessage message) =>
      _confirmedBy[message.sender] = message.id;

  /// What was said before no longer counts, as after a cancellation.
  void forgetStated() {
    _stated.clear();
    _confirmedBy.clear();
    lastMove = null;
  }

  /// Whether [message] names [date] only because its sender has not heard of a
  /// recent move: it is a later date that was done away with.
  bool isOldNews(ChatMessage message, DueDate date) =>
      date.compareTo(deadline.due) > 0 && wasJustDue(message, date);

  /// Whether a change shortly before [message] moved this deadline from [date].
  bool wasJustDue(ChatMessage message, DueDate date) =>
      _stated.any((s) => _isSoonAfter(s, message) && agree(date, s.before.due));

  /// Whether the current date comes from a move shortly before [message].
  bool justMoved(ChatMessage message) => switch (lastMove) {
    final move? => _isSoonAfter(move, message),
    null => false,
  };

  /// Whether the last move was to a later date.
  bool get movedLater => switch (lastMove) {
    final move? => move.date.compareTo(move.before.due) > 0,
    null => false,
  };

  /// The date [message] goes back to by denying a recent move to a later date
  /// without naming one. Null when nothing was moved.
  ///
  /// Also null when its sender made the move or gave the new date too, unless
  /// the message [retracts] that. One that gives the date itself does not. One
  /// that names the date it denies can deny the last move at [anyTime].
  DueDate? dateBeforeMove(
    ChatMessage message, {
    required bool retracts,
    bool anyTime = false,
  }) {
    final move = lastMove;
    if (move == null) return null;
    final own = {
      if (move.message.sender == message.sender) move.message.id,
      ?_confirmedBy[message.sender],
    };
    if (own.isNotEmpty && (!retracts || own.contains(message.id))) return null;
    final earlier = [
      for (final s in _stated)
        if (_isSoonAfter(s, message) &&
            (retracts || s.message.sender != message.sender) &&
            s.before.due.compareTo(deadline.due) < 0)
          s.before.due,
    ]..sort();
    return earlier.firstOrNull ??
        (anyTime && movedLater ? move.before.due : null);
  }

  /// The date to go back to when [message] calls the current one wrong, however
  /// long ago the move to it was. Null when it did not move to a later date.
  DueDate? dateBeforeDisowned(ChatMessage message) =>
      dateBeforeMove(message, retracts: true) ??
      (movedLater ? lastMove!.before.due : null);

  /// Whether this deadline was cancelled shortly before [message].
  bool wasJustCancelled(ChatMessage message) =>
      deadline.status == DeadlineStatus.cancelled &&
      message.sentAt.difference(deadline.history.last.at) <= _echoWindow;

  /// Whether an extension by [days] is most likely the last move, passed on by
  /// someone else.
  bool isEcho(ChatMessage message, int days) {
    final move = lastMove;
    return move != null &&
        _isSoonAfter(move, message) &&
        move.message.sender != message.sender &&
        _movedBy(move, days);
  }

  /// Takes in [message] if it is the last move, an extension by [days], said
  /// again by its sender within the hour. The hour then starts anew.
  bool absorbRepeat(ChatMessage message, int days) {
    final move = lastMove;
    if (move == null ||
        move.message.sender != message.sender ||
        message.sentAt.difference(move.message.sentAt) > _repeatWindow ||
        !_movedBy(move, days)) {
      return false;
    }
    lastMove = (message: message, before: move.before, date: move.date);
    return true;
  }

  bool _movedBy(StatedDate move, int days) =>
      addDays(move.before.due, days).day == deadline.due.day;

  bool _isSoonAfter(StatedDate move, ChatMessage message) =>
      message.sentAt.difference(move.message.sentAt) <= _echoWindow;

  /// Whether the sender of [message] gave [date] before and nobody else stands
  /// by it.
  bool isWithdrawn(ChatMessage message, DueDate date) {
    final last = {for (final s in _stated) s.message.sender: s.date};
    return _stated.any(
          (s) => s.message.sender == message.sender && agree(s.date, date),
        ) &&
        !last.entries.any(
          (e) => e.key != message.sender && agree(e.value, date),
        );
  }

  /// The deadline before every date given recently as [message] was sent, also
  /// those their own sender took back.
  Deadline beforeRecent(ChatMessage message) => _stated
      .firstWhere((s) => _isRecent(s, message), orElse: () => _stated.last)
      .before;

  bool _isRecent(StatedDate stated, ChatMessage message) =>
      message.sentAt.difference(stated.message.sentAt) <= conflictWindow;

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
