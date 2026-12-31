/// Which part of the home screen each deadline belongs to.
library;

import 'dart:convert';

import 'package:deadline_engine/deadline_engine.dart';

import '../data/edit_codec.dart';
import 'wording.dart';

enum Section { overdue, nextDays, later, earlier, done, cancelled }

/// How long a missed deadline stays in sight, and a question about past dates.
const keptDays = 7;

bool isPast(DueDate due, DateTime now) {
  final days = daysBetween(now, due.day);
  final minute = due.minuteOfDay;
  return days < 0 ||
      days == 0 && minute != null && minute < now.hour * 60 + now.minute;
}

/// Null for what the student said is no deadline.
Section? sectionOf(Deadline d, DateTime now) {
  if (d.status == DeadlineStatus.dismissed) return null;
  if (d.status == DeadlineStatus.cancelled) return Section.cancelled;
  if (d.ticked) return Section.done;
  // It will get a new date, so the old one is not missed.
  if (d.flags.contains(DeadlineFlag.postponedNoDate)) {
    return daysBetween(d.due.day, now) > 60 ? Section.earlier : Section.later;
  }
  if (isPast(d.due, now)) {
    // Nobody missed "See you on Friday".
    if (d.flags.contains(DeadlineFlag.casual)) return null;
    return daysBetween(d.due.day, now) > keptDays
        ? Section.earlier
        : Section.overdue;
  }
  return daysBetween(now, d.due.day) < 7 ? Section.nextDays : Section.later;
}

/// The deadlines by section: the next first, what is over the latest first.
Map<Section, List<Deadline>> sectionsOf(List<Deadline> all, DateTime now) {
  final sections = {for (final s in Section.values) s: <Deadline>[]};
  for (final d in all) {
    sections[sectionOf(d, now)]?.add(d);
  }
  for (final MapEntry(key: section, value: list) in sections.entries) {
    list.sort((a, b) => a.due.compareTo(b.due));
    if (section.index >= Section.earlier.index) {
      sections[section] = list.reversed.toList();
    }
  }
  return sections;
}

/// How many deadlines the widget on the home screen is given. It shows fewer,
/// and leaves out by itself what is over.
const _mostNext = 12;

/// What the widget shows, as JSON. Where the date is not certain it goes by the
/// earliest, like the reminders.
String nextJson(List<Deadline> all, DateTime now) {
  final next = [
    for (final d in all)
      if ((sectionOf(d, now), maybeEarlier(d) ?? d.due)
          case (Section.nextDays || Section.later, final due)
          when !d.flags.contains(DeadlineFlag.postponedNoDate))
        (deadline: d, due: due),
  ]..sort((a, b) => a.due.compareTo(b.due));
  return jsonEncode([
    for (final (deadline: d, :due) in next.take(_mostNext))
      {
        'id': d.id,
        'title': titleInWords(d.title),
        ...dueToJson(due),
        'isSure': isSure(d),
      },
  ]);
}

/// Whether no other date is possible, and the date itself is not odd.
bool isSure(Deadline d) =>
    d.reminderDates.length < 2 && !d.flags.contains(DeadlineFlag.checkDate);

/// The date before the last move, or null when the date never changed.
DueDate? movedFrom(Deadline d) {
  for (final entry in d.history.reversed) {
    if (entry.to != d.due || entry.from == null) continue;
    if (entry.from != entry.to) return entry.from;
  }
  return null;
}

/// The earliest other date that is not ruled out, when it is before the due
/// date: missing it would be worse than being early.
DueDate? maybeEarlier(Deadline d) {
  final first = d.reminderDates.isEmpty ? null : d.reminderDates.first;
  return first != null && first.compareTo(d.due) < 0 ? first : null;
}

/// The message whose change can be undone: the last one that moved the date
/// or cancelled the deadline, unless the student set the date after it.
HistoryEntry? undoable(Deadline d) {
  for (final entry in d.history.reversed) {
    if (entry.from == entry.to) continue;
    return entry.messageId.isEmpty || entry.from == null ? null : entry;
  }
  return null;
}
