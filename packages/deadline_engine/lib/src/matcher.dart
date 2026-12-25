/// Decides which stored deadline a change is about, or that the student must be
/// asked. Moving the wrong deadline later makes a student miss a submission, so
/// doubt means [Ask].
library;

import 'clause.dart';
import 'model.dart';

// Starting weights, kept together for tuning.
const _sameSubjectPoints = 4;
const _sameNumberPoints = 4;
const _sameKindPoints = 2;
const _differentKindPoints = -3;
const _oldDatePoints = 5;
const _onlyCandidatePoints = 1;
const _recentPoints = 1;
const _sameSenderPoints = 1;
const _pastDuePoints = -3;

const _leadToWin = 3;
const _scoreToMoveEarlier = 4;
const _scoreToMoveLater = 5;
const _minimumScore = 1;

const _recentMessages = 10;
const _recentTime = Duration(hours: 6);
const _maxDaysPastDue = 2;

/// A deadline the change might be about, and why.
class Candidate {
  final Deadline deadline;
  final int score;
  final List<String> reasons;

  const Candidate({
    required this.deadline,
    required this.score,
    required this.reasons,
  });

  @override
  String toString() => 'Candidate(${deadline.id}, $score, $reasons)';
}

sealed class MatchOutcome {
  const MatchOutcome();
}

/// One deadline is clearly meant.
class Winner extends MatchOutcome {
  final Candidate candidate;

  const Winner(this.candidate);

  @override
  String toString() => 'Winner($candidate)';
}

/// The student must choose.
class Ask extends MatchOutcome {
  /// Best first.
  final List<Candidate> candidates;

  const Ask(this.candidates);

  @override
  String toString() => 'Ask($candidates)';
}

/// No stored deadline fits.
class NoMatch extends MatchOutcome {
  const NoMatch();

  @override
  String toString() => 'NoMatch()';
}

/// Scores [clause], sent as [message], against [deadlines].
///
/// The caller must pass only the deadlines of the message's group; group ids
/// are not compared here.
MatchOutcome matchChange(
  Clause clause,
  ChatMessage message,
  List<Deadline> deadlines, {
  required int Function(Deadline) messagesSince,
}) {
  final possible = deadlines
      .where((d) => !_ruledOut(clause.topic, d, message.sentAt))
      .toList();
  final onlyOne = _onlyCandidate(clause.topic, possible);

  final candidates = [
    for (final deadline in possible)
      _score(
        clause,
        message,
        deadline,
        messagesSince: messagesSince,
        onlyOne: identical(deadline, onlyOne),
      ),
  ]..sort(_bestFirst);

  if (_namesNothing(clause)) {
    return candidates.isEmpty ? const NoMatch() : Ask(candidates);
  }

  // A word nobody recognises that no deadline shares, or that stands beside a
  // known subject: "DBMS hackathon" is not the DBMS quiz.
  final unknown = clause.topic.unknownSubject;
  if (unknown != null &&
      (clause.topic.subject != null ||
          !possible.any((d) => _sameWord(unknown, _subjectOf(d.topic))))) {
    return Ask(candidates);
  }

  final kept = candidates
      .where(
        (c) =>
            c.score >= _minimumScore ||
            (isPastDue(c.deadline, message.sentAt) &&
                _sharesSubjectOrNumber(clause.topic, c.deadline.topic)),
      )
      .toList();
  if (kept.isEmpty) return const NoMatch();

  // Every candidate is a rival, including those that can never win.
  final best = kept.first;
  final rivals = candidates
      .where((c) => c != best && _isRival(clause, message, best, c))
      .toList();
  final needed = _movesLater(clause, best.deadline)
      ? _scoreToMoveLater
      : _scoreToMoveEarlier;
  if (rivals.isEmpty &&
      best.score >= needed &&
      !_neverWins(clause, best.deadline) &&
      !isPastDue(best.deadline, message.sentAt)) {
    return Winner(best);
  }
  // A rival dropped for its low score is still one of the choices.
  return Ask({...kept, ...rivals}.toList()..sort(_bestFirst));
}

/// Whether [other] is too close to [best] for [best] to win.
bool _isRival(
  Clause clause,
  ChatMessage message,
  Candidate best,
  Candidate other,
) {
  // A deadline just past due may be the one being extended, so it is compared
  // without its penalty.
  final score = isPastDue(other.deadline, message.sentAt)
      ? other.score - _pastDuePoints
      : other.score;
  if (score >= _minimumScore && best.score - score < _leadToWin) return true;

  final number = clause.topic.number;
  if (number == null) return false;
  final kind = clause.topic.kind;

  // [other] has the named number and [best] does not. Deadlines of another
  // known subject or number are already ruled out.
  if (best.deadline.topic.number == null &&
      other.deadline.topic.number == number &&
      (kind == null ||
          other.deadline.topic.kind == null ||
          other.deadline.topic.kind == kind)) {
    return true;
  }

  // Told apart only by a number, which [other] does not have.
  return _subjectOf(clause.topic) == null &&
      best.deadline.topic.number == number &&
      other.deadline.topic.number == null &&
      other.deadline.topic.kind == (kind ?? best.deadline.topic.kind);
}

/// The deadline that gets the point for being the only one that fits.
///
/// A named subject narrows the choice to the deadlines sharing it, so an open
/// deadline with no subject, such as a fee, does not take the point away. With
/// no subject named, or none sharing it, every deadline still possible counts.
Deadline? _onlyCandidate(Topic named, List<Deadline> possible) {
  final open = possible
      .where((d) => !_unknownMismatch(named, d.topic))
      .toList();
  final sharing = open
      .where((d) => _sameWord(_subjectOf(named), _subjectOf(d.topic)))
      .toList();
  final fitting = sharing.isEmpty ? open : sharing;
  return fitting.length == 1 ? fitting.single : null;
}

bool _ruledOut(Topic named, Deadline deadline, DateTime sentAt) {
  final topic = deadline.topic;
  final differentSubject =
      named.subject != null &&
      topic.subject != null &&
      !_sameWord(named.subject, topic.subject);
  final differentNumber =
      named.number != null &&
      topic.number != null &&
      named.number != topic.number;
  return deadline.status != DeadlineStatus.open ||
      differentSubject ||
      differentNumber ||
      (isPastDue(deadline, sentAt) &&
          _calendarDays(deadline.due.day, sentAt) > _maxDaysPastDue);
}

/// Whether an unrecognised subject word on either side disagrees with the other
/// side's subject. Such a deadline can be offered but never wins.
bool _unknownMismatch(Topic named, Topic topic) {
  if (named.unknownSubject == null && topic.unknownSubject == null) {
    return false;
  }
  final a = _subjectOf(named);
  final b = _subjectOf(topic);
  return a != null && b != null && !_sameWord(a, b);
}

Candidate _score(
  Clause clause,
  ChatMessage message,
  Deadline deadline, {
  required int Function(Deadline) messagesSince,
  required bool onlyOne,
}) {
  var score = 0;
  final reasons = <String>[];
  void add(int points, String reason) {
    score += points;
    reasons.add(reason);
  }

  final named = clause.topic;
  final topic = deadline.topic;
  final subject = _subjectOf(named);
  if (_sameWord(subject, _subjectOf(topic))) {
    add(_sameSubjectPoints, 'same subject: $subject');
  }
  if (named.number != null && named.number == topic.number) {
    add(_sameNumberPoints, 'same number: ${named.number}');
  }
  final kind = named.kind;
  if (kind != null && topic.kind != null) {
    if (kind == topic.kind) {
      add(_sameKindPoints, 'same kind: ${kind.name}');
    } else {
      add(_differentKindPoints, 'different kind: ${kind.name}');
    }
  }
  final old = clause.oldDate;
  if (old != null && _fitsOldDate(old, deadline.due)) {
    add(_oldDatePoints, 'names the old date');
  }
  if (onlyOne) {
    score += _onlyCandidatePoints;
    if (!_neverWins(clause, deadline) && !isPastDue(deadline, message.sentAt)) {
      reasons.add('only open deadline that fits');
    }
  }
  final history = deadline.history;
  if (history.isNotEmpty) {
    if (messagesSince(deadline) <= _recentMessages &&
        message.sentAt.difference(history.last.at) <= _recentTime) {
      add(_recentPoints, 'mentioned recently');
    }
    if (history.first.sender == message.sender) {
      add(_sameSenderPoints, 'same sender as the announcement');
    }
  }
  if (isPastDue(deadline, message.sentAt)) {
    add(_pastDuePoints, 'already past due');
  }
  return Candidate(deadline: deadline, score: score, reasons: reasons);
}

/// Whether the message names another subject word, kind of work or old date.
/// Such a deadline keeps its points, so a near one still forces a question.
bool _neverWins(Clause clause, Deadline deadline) {
  final kind = clause.topic.kind;
  final otherKind =
      kind != null &&
      deadline.topic.kind != null &&
      kind != deadline.topic.kind;
  final old = clause.oldDate;
  return _unknownMismatch(clause.topic, deadline.topic) ||
      otherKind ||
      (old != null && !_fitsOldDate(old, deadline.due));
}

/// The times are compared only when the message gives one.
bool _fitsOldDate(DueDate old, DueDate due) =>
    old.day == due.day &&
    (old.minuteOfDay == null || old.minuteOfDay == due.minuteOfDay);

/// A change that does not say what it is about.
bool _namesNothing(Clause clause) {
  final topic = clause.topic;
  return (clause.type == MessageClass.change ||
          clause.type == MessageClass.cancellation ||
          clause.type == MessageClass.postponedNoDate) &&
      _subjectOf(topic) == null &&
      topic.kind == null &&
      topic.number == null &&
      clause.oldDate == null;
}

int _bestFirst(Candidate a, Candidate b) {
  if (a.score != b.score) return b.score.compareTo(a.score);
  final byDue = a.deadline.due.compareTo(b.deadline.due);
  return byDue != 0 ? byDue : a.deadline.id.compareTo(b.deadline.id);
}

bool _movesLater(Clause clause, Deadline deadline) {
  // Neither sets a new date, whatever date the message mentions.
  if (clause.type == MessageClass.cancellation ||
      clause.type == MessageClass.postponedNoDate) {
    return false;
  }
  final to = clause.date?.due;
  return (to != null && to.compareTo(deadline.due) > 0) ||
      (clause.extendByDays ?? 0) > 0;
}

/// Whether [deadline] passed so long before [at] that [matchChange] surely
/// ignores it. Much quicker than [isPastDue], for skipping the old deadlines of
/// a long chat.
bool isLongPast(Deadline deadline, DateTime at) =>
    !deadline.flags.contains(DeadlineFlag.postponedNoDate) &&
    at.difference(deadline.due.day) > const Duration(days: _maxDaysPastDue + 2);

/// Whether [deadline] has passed at [at]. No time means the end of the day. A
/// postponed deadline is waiting for its new date, so its old one never counts
/// as past.
bool isPastDue(Deadline deadline, DateTime at) {
  if (deadline.flags.contains(DeadlineFlag.postponedNoDate)) return false;
  final due = deadline.due;
  final day = due.day;
  final minute = due.minuteOfDay;
  return minute == null
      ? !at.isBefore(DateTime(day.year, day.month, day.day + 1))
      : at.isAfter(DateTime(day.year, day.month, day.day, 0, minute));
}

/// Days from [from] to [to] on the calendar, unaffected by clock changes.
int _calendarDays(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String? _subjectOf(Topic topic) => topic.subject ?? topic.unknownSubject;

bool _sameWord(String? a, String? b) =>
    a != null && b != null && a.toLowerCase() == b.toLowerCase();

bool _sharesSubjectOrNumber(Topic named, Topic topic) =>
    _sameWord(_subjectOf(named), _subjectOf(topic)) ||
    (named.number != null && named.number == topic.number);
