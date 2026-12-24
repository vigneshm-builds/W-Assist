/// Turns a WhatsApp chat export into messages.
library;

import 'dart:convert';

import 'package:archive/archive.dart';

import 'model.dart';

/// The messages read from one export.
class ParsedExport {
  final List<ChatMessage> messages;

  /// True when nothing in the file shows whether the day or month comes first.
  final bool dayOrderUnclear;

  const ParsedExport({required this.messages, required this.dayOrderUnclear});
}

/// The file is not a readable WhatsApp export.
class ExportFormatException implements Exception {
  final String message;

  const ExportFormatException(this.message);

  @override
  String toString() => 'ExportFormatException: $message';
}

/// Text of a `.txt` export, or of the first `.txt` inside a `.zip`.
String readExportText(List<int> bytes, String fileName) {
  final content = fileName.toLowerCase().endsWith('.zip')
      ? _firstTextFile(bytes)
      : bytes;
  return utf8.decode(content, allowMalformed: true);
}

List<int> _firstTextFile(List<int> zipBytes) {
  try {
    for (final file in ZipDecoder().decodeBytes(zipBytes)) {
      if (file.isFile && file.name.toLowerCase().endsWith('.txt')) {
        return file.content;
      }
    }
  } catch (_) {
    // The decoder throws errors of many types on damaged input.
    throw const ExportFormatException('The zip file could not be opened.');
  }
  throw const ExportFormatException('The zip file has no chat text in it.');
}

// The same separator, `/`, `.` or `-`, is used twice in one date.
const _date =
    r'(?<first>\d{1,2})(?<sep>[/.-])(?<second>\d{1,2})\k<sep>'
    r'(?<year>\d{4}|\d{2})';
const _time =
    r'(?<hour>\d{1,2}):(?<minute>\d{2})(?::(?<sec>\d{2}))?'
    r'(?:\s*(?<half>[ap])\.?m\.?)?';

/// `04/01/2027, 6:42 pm - rest`
final _androidHeader = RegExp(
  '^$_date,\\s+$_time\\s+-\\s(?<rest>.*)\$',
  caseSensitive: false,
  dotAll: true,
);

/// `[04/01/27, 6:42:05 PM] rest`
final _iosHeader = RegExp(
  '^\\[$_date,\\s+$_time\\]\\s?(?<rest>.*)\$',
  caseSensitive: false,
  dotAll: true,
);

/// Byte order mark and direction marks that WhatsApp adds.
const _marks = r'\u200e\u200f\u202a-\u202e\ufeff';
final _leadingMarks = RegExp('^[$_marks]+');
final _allMarks = RegExp('[$_marks]');

final _editedMarker = RegExp(
  '[\\s$_marks]*<This message was edited>[\\s$_marks]*\$',
);
final _deletedBody = RegExp(
  r'^(This message was deleted|You deleted this message)\.?$',
);
const _mediaBody = '<Media omitted>';

/// A header-shaped line. Its date may be impossible in either order.
class _Header {
  /// What follows the date and time.
  final String rest;

  /// Each is null if the line is not a real date and time in that order.
  final DateTime? dayFirstAt, monthFirstAt;

  /// Whether a number above 12 allows only one order.
  final bool provesDayFirst, provesMonthFirst;

  _Header._(
    this.rest,
    this.dayFirstAt,
    this.monthFirstAt,
    int first,
    int second,
  ) : provesDayFirst = dayFirstAt != null && first > 12,
      provesMonthFirst = monthFirstAt != null && second > 12;

  static _Header? match(String line) {
    final start = line.replaceFirst(_leadingMarks, '');
    final found =
        _androidHeader.firstMatch(start) ?? _iosHeader.firstMatch(start);
    if (found == null) return null;
    int number(String group) => int.parse(found.namedGroup(group) ?? '0');
    final first = number('first');
    final second = number('second');
    var year = number('year');
    if (found.namedGroup('year')!.length == 2) year += 2000;
    final half = found.namedGroup('half')?.toLowerCase();

    DateTime? at({required int day, required int month}) => _dateTime(
      year,
      month,
      day,
      number('hour'),
      number('minute'),
      number('sec'),
      half,
    );

    return _Header._(
      found.namedGroup('rest')!,
      at(day: first, month: second),
      at(day: second, month: first),
      first,
      second,
    );
  }

  DateTime? sentAt(bool dayFirst) => dayFirst ? dayFirstAt : monthFirstAt;
}

/// Null when a value is out of range. `DateTime` would roll it over.
DateTime? _dateTime(
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
  String? half,
) {
  final date = DateTime.utc(year, month, day);
  final validDate = date.month == month && date.day == day;
  final validHour = half == null ? hour <= 23 : hour >= 1 && hour <= 12;
  if (!validDate || !validHour || minute > 59 || second > 59) return null;
  final hour24 = half == null ? hour : hour % 12 + (half == 'p' ? 12 : 0);
  return DateTime(year, month, day, hour24, minute, second);
}

/// A message header and the lines that continue it.
class _Entry {
  final DateTime sentAt;
  final List<String> lines;

  _Entry(this.sentAt, String rest) : lines = [rest];
}

/// Reads the text of an export. [dayFirst] overrides the detected date order.
///
/// A header-shaped line with an impossible date or time is ordinary text.
/// Throws [ExportFormatException] if there is no valid message header at all.
ParsedExport parseExport(
  String raw, {
  required String groupId,
  bool? dayFirst,
}) {
  final lines = const LineSplitter().convert(raw);
  final headers = lines.map(_Header.match).toList();

  final dayFirstProven = headers.any((h) => h?.provesDayFirst ?? false);
  final monthFirstProven = headers.any((h) => h?.provesMonthFirst ?? false);
  // Evidence for both orders, or for neither, leaves the order in doubt.
  final unclear = dayFirstProven == monthFirstProven;
  final useDayFirst =
      dayFirst ?? _readDayFirst(headers, dayFirstProven, unclear);

  final entries = <_Entry>[];
  for (var i = 0; i < lines.length; i++) {
    final header = headers[i];
    final sentAt = header?.sentAt(useDayFirst);
    if (sentAt != null) {
      entries.add(_Entry(sentAt, header!.rest));
    } else if (entries.isNotEmpty) {
      entries.last.lines.add(lines[i]);
    }
  }
  if (entries.isEmpty) {
    throw const ExportFormatException('This is not a WhatsApp chat export.');
  }

  final messages = <ChatMessage>[];
  final idCounts = <String, int>{};
  for (final entry in entries) {
    final sentAt = entry.sentAt;
    final full = entry.lines.join('\n');
    // A header without "sender: " is a system line.
    final colon = entry.lines.first.indexOf(': ');
    if (colon < 0) continue;

    final sender = full.substring(0, colon).replaceAll(_allMarks, '').trim();
    final body = full.substring(colon + 2);
    final text = body.replaceFirst(_editedMarker, '');
    final bare = text.replaceAll(_allMarks, '').trim();
    if (bare == _mediaBody) continue;

    final baseId = messageId(groupId, sentAt, text);
    final repeat = idCounts.update(baseId, (n) => n + 1, ifAbsent: () => 0);
    messages.add(
      ChatMessage(
        id: repeat == 0 ? baseId : '$baseId-$repeat',
        groupId: groupId,
        sender: sender,
        text: text,
        sentAt: sentAt,
        source: MessageSource.export,
        edited: text != body,
        deleted: isDeletedPlaceholder(text),
      ),
    );
  }

  return ParsedExport(
    messages: messages,
    dayOrderUnclear: dayFirst == null && unclear,
  );
}

/// The order the file proves. In doubt, the one under which more headers are
/// valid, and day first on a tie.
bool _readDayFirst(List<_Header?> headers, bool dayFirstProven, bool unclear) {
  if (!unclear) return dayFirstProven;
  int valid(bool dayFirst) =>
      headers.where((h) => h?.sentAt(dayFirst) != null).length;
  return valid(true) >= valid(false);
}

/// Whether [text] is only WhatsApp's note that a message was deleted.
bool isDeletedPlaceholder(String text) =>
    _deletedBody.hasMatch(text.replaceAll(_allMarks, '').trim());

/// Id made from the minute a message was sent, its group and its text.
String messageId(String groupId, DateTime sentAt, String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode('$groupId|$text')) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  final minutes = sentAt.millisecondsSinceEpoch ~/ 60000;
  return '$minutes-${hash.toRadixString(16).padLeft(8, '0')}';
}
