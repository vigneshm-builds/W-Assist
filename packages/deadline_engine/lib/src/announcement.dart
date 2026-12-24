/// Compares what an announcement names with the deadlines already known.
library;

import 'model.dart';

/// Whether an announcement of [named] can be about a deadline of [known]: the
/// same subject and kind, and the same number unless it names none.
bool fitsAnnouncement(Topic named, Topic known) =>
    _subjectWord(named) == _subjectWord(known) &&
    named.kind == known.kind &&
    (named.number == null || named.number == known.number);

/// Whether nothing in [named] speaks against [known].
bool couldName(Topic named, Topic known) =>
    (!namesSubject(named) || _subjectWord(named) == _subjectWord(known)) &&
    (named.kind == null || named.kind == known.kind) &&
    (named.number == null || named.number == known.number);

bool namesSubject(Topic topic) => _subjectWord(topic) != null;

String? _subjectWord(Topic topic) =>
    (topic.subject ?? topic.unknownSubject)?.toLowerCase();

/// "DBMS assignment 2", or [text] when the topic says too little.
String titleOf(Topic topic, String text) {
  final subject = topic.subject ?? topic.unknownSubject;
  final kind = topic.kind == TaskKind.other ? null : topic.kind;
  if (subject == null && kind == null) return text.trim();
  return [?subject, ?kind?.name, ?topic.number].join(' ');
}

/// Whether [deadline] has passed at [at]. No time means the end of the day, and
/// a postponed deadline waiting for its new date never passes. The matcher
/// counts the same way.
bool isPastDue(Deadline deadline, DateTime at) {
  if (deadline.flags.contains(DeadlineFlag.postponedNoDate)) return false;
  if (isLongPast(deadline, at)) return true;
  final DueDate(:day, :minuteOfDay) = deadline.due;
  return minuteOfDay == null
      ? !at.isBefore(DateTime(day.year, day.month, day.day + 1))
      : at.isAfter(DateTime(day.year, day.month, day.day, 0, minuteOfDay));
}

/// Whether [deadline] passed so long ago that the matcher, which looks back two
/// days, surely ignores it. A quick check, so that old deadlines do not slow
/// down a long chat.
bool isLongPast(Deadline deadline, DateTime at) =>
    !deadline.flags.contains(DeadlineFlag.postponedNoDate) &&
    at.difference(deadline.due.day) > const Duration(days: 5);

/// Whether two dates can be the same one: a date without a time agrees with any
/// time that day.
bool agree(DueDate a, DueDate b) =>
    a.day == b.day &&
    (a.minuteOfDay == null ||
        b.minuteOfDay == null ||
        a.minuteOfDay == b.minuteOfDay);

/// [said] as a new date for a deadline due at [due]. A message that gives no
/// time leaves the known one, because the end of the day would be later.
DueDate keepingTime(DueDate said, DueDate due) =>
    DueDate(day: said.day, minuteOfDay: said.minuteOfDay ?? due.minuteOfDay);

DueDate addDays(DueDate due, int days) => DueDate(
  day: DateTime(due.day.year, due.day.month, due.day.day + days),
  minuteOfDay: due.minuteOfDay,
);
