/// Compares what an announcement names with the deadlines already known.
library;

import 'model.dart';

/// Whether an announcement of [named] can be about a deadline of [known]: the
/// same subject and kind, and the same number unless it names none.
bool fitsAnnouncement(Topic named, Topic known) =>
    _subjectWord(named) == _subjectWord(known) &&
    named.kind == known.kind &&
    (named.number == null || named.number == known.number);

/// Whether both can be the same work: one may leave out the number.
bool sameWork(Topic a, Topic b) =>
    _subjectWord(a) == _subjectWord(b) &&
    a.kind == b.kind &&
    (a.number == null || b.number == null || a.number == b.number);

/// Whether nothing in [named] speaks against [known].
bool couldName(Topic named, Topic known) =>
    (!namesSubject(named) || _subjectWord(named) == _subjectWord(known)) &&
    (named.kind == null || named.kind == known.kind) &&
    (named.number == null || named.number == known.number);

bool namesSubject(Topic topic) => _subjectWord(topic) != null;

Topic withNumber(Topic topic, int? number) => Topic(
  subject: topic.subject,
  kind: topic.kind,
  number: number,
  unknownSubject: topic.unknownSubject,
);

String? _subjectWord(Topic topic) =>
    (topic.subject ?? topic.unknownSubject)?.toLowerCase();

/// "DBMS assignment 2", or [text] when the topic says too little.
String titleOf(Topic topic, String text) {
  final subject = topic.subject ?? topic.unknownSubject;
  final kind = topic.kind == TaskKind.other ? null : topic.kind;
  if (subject == null && kind == null) return text.trim();
  return [?subject, ?kind?.name, ?topic.number].join(' ');
}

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
