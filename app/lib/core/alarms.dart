/// The alarms the student sets: the phone rings or vibrates until it is
/// stopped. Never set by the app itself.
library;

import 'package:deadline_engine/deadline_engine.dart';

import 'home_list.dart';
import 'reminders.dart';
import 'wording.dart';

enum AlarmHow { vibrate, ring }

/// Told from the due date, so that it moves with it.
class AlarmChoice {
  final AlarmHow how;
  final int daysBefore;
  final int minute;

  const AlarmChoice({
    required this.how,
    required this.daysBefore,
    required this.minute,
  });

  factory AlarmChoice.fromJson(Map<String, Object?> json) => AlarmChoice(
    how: AlarmHow.values.byName(json['how']! as String),
    daysBefore: json['days']! as int,
    minute: json['minute']! as int,
  );

  Map<String, Object?> toJson() => {
    'how': how.name,
    'days': daysBefore,
    'minute': minute,
  };

  AlarmChoice copyWith({AlarmHow? how}) =>
      AlarmChoice(how: how ?? this.how, daysBefore: daysBefore, minute: minute);

  /// An hour before when [due] is over by the time that was chosen.
  DateTime at(DueDate due) {
    final day = due.day;
    final at = DateTime(day.year, day.month, day.day - daysBefore, 0, minute);
    final end = endOf(due);
    return at.isBefore(end) ? at : end.subtract(const Duration(hours: 1));
  }

  bool isSameTime(AlarmChoice other) =>
      other.daysBefore == daysBefore && other.minute == minute;
}

/// By the id of the deadline.
typedef AlarmChoices = Map<String, AlarmChoice>;

/// The one of [d], whose id an older message can have changed.
AlarmChoice? alarmOf(Deadline d, AlarmChoices all) {
  final own = all[d.id];
  if (own != null) return own;
  for (final MapEntry(:key, :value) in all.entries) {
    if (d.messageIds.any(key.startsWith)) return value;
  }
  return null;
}

/// What the phone has to know to ring without the app.
class AlarmCall {
  final String deadlineId;
  final String groupId;
  final String title;
  final String body;
  final DateTime at;
  final bool rings;
  final bool vibrates;

  const AlarmCall({
    required this.deadlineId,
    required this.groupId,
    required this.title,
    required this.body,
    required this.at,
    required this.rings,
    this.vibrates = true,
  });

  AlarmCall.of(Deadline d, AlarmChoice choice, {DateTime? at})
    : this(
        deadlineId: d.id,
        groupId: d.groupId,
        title: titleInWords(d.title),
        body: 'Due ${dueSoonInWords(d.due, at ?? choice.at(d.due))}',
        at: at ?? choice.at(d.due),
        rings: choice.how == AlarmHow.ring,
      );

  Map<String, Object?> toJson() => {
    'deadline': deadlineId,
    'group': groupId,
    'title': title,
    'body': body,
    'at': at.millisecondsSinceEpoch,
    'rings': rings,
    'vibrates': vibrates,
  };

  @override
  String toString() =>
      'AlarmCall($title, $at, ${rings ? 'rings' : 'vibrates'})';
}

/// The deadlines that can still ring, with their choice.
Map<Deadline, AlarmChoice> alarmsIn(
  Iterable<Deadline> deadlines,
  AlarmChoices all,
  DateTime now,
) => {
  for (final d in deadlines)
    if (!d.ticked &&
        d.status == DeadlineStatus.open &&
        sectionOf(d, now) != null &&
        endOf(d.due).isAfter(now))
      d: ?alarmOf(d, all),
};
