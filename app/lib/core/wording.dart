/// Dates and people in the words the student reads.
library;

import 'package:deadline_engine/deadline_engine.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String weekdayOf(DateTime day) => _weekdays[day.weekday - 1];
String monthOf(DateTime day) => _months[day.month - 1];

/// Whole days from the day of [from] to the day of [to].
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "Fri 8 Jan", with the year when it is not clear which one is meant.
String dayInWords(DateTime day, DateTime now) {
  final year = daysBetween(now, day).abs() > 180 ? ' ${day.year}' : '';
  return '${weekdayOf(day)} ${day.day} ${monthOf(day)}$year';
}

/// "5 pm" or "5:30 pm".
String timeInWords(int minuteOfDay) {
  final hour = minuteOfDay ~/ 60;
  final minute = minuteOfDay % 60;
  final minutes = minute == 0 ? '' : ':${'$minute'.padLeft(2, '0')}';
  return '${hour % 12 == 0 ? 12 : hour % 12}$minutes ${hour < 12 ? 'am' : 'pm'}';
}

String dueInWords(DueDate due, DateTime now) {
  final day = dayInWords(due.day, now);
  final minute = due.minuteOfDay;
  return minute == null ? day : '$day, ${timeInWords(minute)}';
}

/// "Today", "Tomorrow", "In 5 days", "3 days ago".
String howLong(DateTime day, DateTime now) => switch (daysBetween(now, day)) {
  0 => 'Today',
  1 => 'Tomorrow',
  -1 => 'Yesterday',
  final days when days > 0 => 'In $days days',
  final days => '${-days} days ago',
};

/// "today, 6:42 pm" or "Sun 3 Jan".
String momentInWords(DateTime time, DateTime now) {
  final clock = timeInWords(time.hour * 60 + time.minute);
  return switch (daysBetween(time, now)) {
    0 => 'today, $clock',
    1 => 'yesterday, $clock',
    _ => dayInWords(time, now),
  };
}

/// A title as the start of a line: "Maths quiz" for "maths quiz".
String titleInWords(String title) =>
    title.isEmpty ? title : title[0].toUpperCase() + title.substring(1);

String count(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// "tomorrow" stays as it is, "monday" becomes "Monday".
String dayNameInWords(String name) => name.endsWith('day') && name != 'today'
    ? name[0].toUpperCase() + name.substring(1)
    : name;
