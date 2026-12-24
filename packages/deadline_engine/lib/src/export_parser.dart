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

const _date = r'(\d{1,2})/(\d{1,2})/(\d{4}|\d{2})';
const _time = r'(\d{1,2}):(\d{2})(?::(\d{2}))?(?:\s*([ap])\.?m\.?)?';

/// `04/01/2027, 6:42 pm - rest`
final _androidHeader = RegExp(
  '^$_date,\\s+$_time\\s+-\\s(.*)\$',
  caseSensitive: false,
  dotAll: true,
);

/// `[04/01/27, 6:42:05 PM] rest`
final _iosHeader = RegExp(
  '^\\[$_date,\\s+$_time\\]\\s?(.*)\$',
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

/// A header line and the lines that continue it.
class _Entry {
  final RegExpMatch header;
  final List<String> lines;

  _Entry(this.header) : lines = [header[8]!];

  int get first => int.parse(header[1]!);
  int get second => int.parse(header[2]!);
}

/// Reads the text of an export. [dayFirst] overrides the detected date order.
///
/// Throws [ExportFormatException] if there is no message header at all, or a
/// header holds an impossible date or time.
ParsedExport parseExport(
  String raw, {
  required String groupId,
  bool? dayFirst,
}) {
  final entries = _splitEntries(raw);
  if (entries.isEmpty) {
    throw const ExportFormatException('This is not a WhatsApp chat export.');
  }

  final dayFirstProven = entries.any((e) => e.first > 12);
  final monthFirstProven = entries.any((e) => e.second > 12);
  final useDayFirst = dayFirst ?? (dayFirstProven || !monthFirstProven);

  final messages = <ChatMessage>[];
  final idCounts = <String, int>{};
  for (final entry in entries) {
    final sentAt = _sentAt(entry, useDayFirst);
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
        deleted: _deletedBody.hasMatch(bare),
      ),
    );
  }

  return ParsedExport(
    messages: messages,
    dayOrderUnclear: dayFirst == null && !dayFirstProven && !monthFirstProven,
  );
}

List<_Entry> _splitEntries(String raw) {
  final entries = <_Entry>[];
  for (final line in const LineSplitter().convert(raw)) {
    final start = line.replaceFirst(_leadingMarks, '');
    final header =
        _androidHeader.firstMatch(start) ?? _iosHeader.firstMatch(start);
    if (header != null) {
      entries.add(_Entry(header));
    } else if (entries.isNotEmpty) {
      entries.last.lines.add(line);
    }
  }
  return entries;
}

DateTime _sentAt(_Entry entry, bool dayFirst) {
  final header = entry.header;
  final day = dayFirst ? entry.first : entry.second;
  final month = dayFirst ? entry.second : entry.first;
  var year = int.parse(header[3]!);
  if (header[3]!.length == 2) year += 2000;
  var hour = int.parse(header[4]!);
  final minute = int.parse(header[5]!);
  final second = int.parse(header[6] ?? '0');
  final half = header[7]?.toLowerCase();

  // DateTime rolls impossible values over, so check them first.
  final date = DateTime.utc(year, month, day);
  final validDate = date.month == month && date.day == day;
  final validHour = half == null ? hour <= 23 : hour >= 1 && hour <= 12;
  if (!validDate || !validHour || minute > 59 || second > 59) {
    // No chat text here: the message may end up on screen or in logs.
    throw const ExportFormatException(
      'The export holds an impossible date or time.',
    );
  }
  if (half != null) hour = hour % 12 + (half == 'p' ? 12 : 0);
  return DateTime(year, month, day, hour, minute, second);
}

/// Id made from the minute a message was sent, its group and its text.
String messageId(String groupId, DateTime sentAt, String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode('$groupId|$text')) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  final minutes = sentAt.millisecondsSinceEpoch ~/ 60000;
  return '$minutes-${hash.toRadixString(16).padLeft(8, '0')}';
}
