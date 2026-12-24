/// Writes deadlines as a calendar file (RFC 5545).
library;

import 'dart:convert';

import 'model.dart';

/// A calendar of the open, unticked deadlines.
///
/// Exporting again updates events: the UID stays with the deadline and SEQUENCE
/// follows its revision. Times are the phone's local time; only [generatedAt]
/// is written in UTC.
String writeIcs(List<Deadline> deadlines, {required DateTime generatedAt}) {
  final open = [
    for (final d in deadlines)
      if (d.status == DeadlineStatus.open && !d.ticked) d,
  ]..sort(_byDueThenId);
  final utc = generatedAt.toUtc();
  final stamp = '${_date(utc)}T${_time(utc.hour, utc.minute, utc.second)}Z';
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Deadline Radar//EN',
    'CALSCALE:GREGORIAN',
    for (final d in open) ..._event(d, stamp),
    'END:VCALENDAR',
  ];
  return [for (final line in lines) '${_fold(line)}\r\n'].join();
}

int _byDueThenId(Deadline a, Deadline b) {
  final byDue = a.due.compareTo(b.due);
  return byDue != 0 ? byDue : a.id.compareTo(b.id);
}

List<String> _event(Deadline deadline, String stamp) {
  final day = deadline.due.day;
  final minute = deadline.due.minuteOfDay;
  return [
    'BEGIN:VEVENT',
    'UID:${_escape('${deadline.id}@deadline-radar')}',
    'DTSTAMP:$stamp',
    'SEQUENCE:${deadline.revision}',
    if (minute == null) ...[
      'DTSTART;VALUE=DATE:${_date(day)}',
      // Not add(Duration), which can miss a day when the clocks change.
      'DTEND;VALUE=DATE:${_date(DateTime(day.year, day.month, day.day + 1))}',
    ] else
      'DTSTART:${_date(day)}T${_time(minute ~/ 60, minute % 60, 0)}',
    'SUMMARY:${_escape(deadline.title)}',
    'END:VEVENT',
  ];
}

String _pad(int value, [int width = 2]) => '$value'.padLeft(width, '0');

String _date(DateTime d) => '${_pad(d.year, 4)}${_pad(d.month)}${_pad(d.day)}';

String _time(int hour, int minute, int second) =>
    '${_pad(hour)}${_pad(minute)}${_pad(second)}';

final _newLine = RegExp(r'\r\n?|\n');

/// Every control character except the line feed.
final _control = RegExp(r'[\x00-\x09\x0B-\x1F\x7F-\x9F]');

/// A value as RFC 5545 text.
String _escape(String text) => text
    .replaceAll(_newLine, '\n')
    .replaceAll(_control, '')
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\n', r'\n');

/// Breaks a line so that no part is over 75 bytes of UTF-8, counting the space
/// that starts each continuation. Characters are never split.
String _fold(String line) {
  final folded = StringBuffer();
  var bytes = 0;
  for (final rune in line.runes) {
    final character = String.fromCharCode(rune);
    final size = utf8.encode(character).length;
    if (bytes + size > 75) {
      folded.write('\r\n ');
      bytes = 1;
    }
    folded.write(character);
    bytes += size;
  }
  return folded.toString();
}
