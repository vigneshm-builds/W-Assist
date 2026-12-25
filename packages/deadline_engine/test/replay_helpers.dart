import 'dart:io';

import 'package:deadline_engine/src/lexicon.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:deadline_engine/src/replay.dart';

final _lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());

/// A time in January 2027. The 4th is a Monday.
DateTime at(int day, [int hour = 18, int minute = 0]) =>
    DateTime(2027, 1, day, hour, minute);

/// A due date in January 2027.
DueDate jan(int day, [int? hour]) => DueDate(
  day: DateTime(2027, 1, day),
  minuteOfDay: hour == null ? null : hour * 60,
);

/// A message whose id, unless given, is made from its time and text.
ChatMessage say(
  String text,
  DateTime sentAt, {
  String by = 'Arun',
  String? id,
  String group = 'class',
  bool deleted = false,
}) => ChatMessage(
  id: id ?? '${sentAt.toIso8601String()} $text',
  groupId: group,
  sender: by,
  text: text,
  sentAt: sentAt,
  source: MessageSource.export,
  edited: false,
  deleted: deleted,
);

ReplayResult run(
  List<ChatMessage> messages, [
  List<StudentEdit> edits = const [],
]) => replay(
  messages: messages,
  edits: edits,
  subjects: const [
    Subject(name: 'DBMS', aliases: ['database']),
    Subject(name: 'OS', aliases: ['operating systems']),
  ],
  lexicon: _lexicon,
);

/// The deadline with this title.
Deadline titled(ReplayResult result, String title) =>
    result.deadlines.singleWhere((d) => d.title == title);

/// Each deadline as "title: day", with the hour when there is one and the
/// status when it is not open.
List<String> listed(ReplayResult result) => [
  for (final d in result.deadlines)
    [
      '${d.title}: ${d.due.day.day}',
      if (d.due.minuteOfDay case final minute?) 'at ${minute ~/ 60}',
      if (d.status != DeadlineStatus.open) d.status.name,
    ].join(' '),
];

List<QuestionKind> kinds(ReplayResult result) => [
  for (final q in result.questions) q.kind,
];
