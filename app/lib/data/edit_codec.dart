/// Turns the student's edits and due dates into JSON and back.
library;

import 'package:deadline_engine/deadline_engine.dart';

Map<String, Object?> dueToJson(DueDate due) => {
  'day':
      '${due.day.year}-${'${due.day.month}'.padLeft(2, '0')}-'
      '${'${due.day.day}'.padLeft(2, '0')}',
  'minute': due.minuteOfDay,
};

DueDate dueFromJson(Map<String, Object?> json) {
  final parts = (json['day']! as String).split('-').map(int.parse).toList();
  return DueDate(
    day: DateTime(parts[0], parts[1], parts[2]),
    minuteOfDay: json['minute'] as int?,
  );
}

Map<String, Object?> editToJson(StudentEdit edit) => {
  'at': edit.madeAt.microsecondsSinceEpoch,
  ...switch (edit) {
    Tick(:final deadlineId, :final ticked) => {
      'kind': 'tick',
      'deadline': deadlineId,
      'ticked': ticked,
    },
    SetDate(:final deadlineId, :final due) => {
      'kind': 'setDate',
      'deadline': deadlineId,
      'due': dueToJson(due),
    },
    Dismiss(:final deadlineId) => {'kind': 'dismiss', 'deadline': deadlineId},
    UndoChange(:final deadlineId, :final messageId) => {
      'kind': 'undo',
      'deadline': deadlineId,
      'message': messageId,
    },
    AnswerDeadline(:final questionId, :final deadlineId, :final isNew) => {
      'kind': 'answerDeadline',
      'question': questionId,
      'deadline': deadlineId,
      'isNew': isNew,
    },
    AnswerDate(:final questionId, :final due) => {
      'kind': 'answerDate',
      'question': questionId,
      'due': dueToJson(due),
    },
    AddByHand(:final id, :final groupId, :final title, :final due) => {
      'kind': 'add',
      'id': id,
      'group': groupId,
      'title': title,
      'due': dueToJson(due),
    },
    Rename(:final id, :final title) => {
      'kind': 'rename',
      'id': id,
      'title': title,
    },
    PickSummary() => {
      'kind': 'pickSummary',
      'message': edit.messageId,
      'sender': edit.sender,
      'wanted': edit.wanted,
      'unwanted': edit.unwanted,
    },
  },
};

StudentEdit editFromJson(Map<String, Object?> json) {
  final madeAt = DateTime.fromMicrosecondsSinceEpoch(json['at']! as int);
  String text(String key) => json[key]! as String;
  DueDate due() => dueFromJson((json['due']! as Map).cast<String, Object?>());
  return switch (json['kind']) {
    'tick' => Tick(
      madeAt: madeAt,
      deadlineId: text('deadline'),
      ticked: json['ticked']! as bool,
    ),
    'setDate' => SetDate(
      madeAt: madeAt,
      deadlineId: text('deadline'),
      due: due(),
    ),
    'dismiss' => Dismiss(madeAt: madeAt, deadlineId: text('deadline')),
    'undo' => UndoChange(
      madeAt: madeAt,
      deadlineId: text('deadline'),
      messageId: text('message'),
    ),
    'answerDeadline' => AnswerDeadline(
      madeAt: madeAt,
      questionId: text('question'),
      deadlineId: json['deadline'] as String?,
      isNew: json['isNew']! as bool,
    ),
    'answerDate' => AnswerDate(
      madeAt: madeAt,
      questionId: text('question'),
      due: due(),
    ),
    'add' => AddByHand(
      madeAt: madeAt,
      id: text('id'),
      groupId: text('group'),
      title: text('title'),
      due: due(),
    ),
    'rename' => Rename(madeAt: madeAt, id: text('id'), title: text('title')),
    'pickSummary' => PickSummary(
      madeAt: madeAt,
      messageId: text('message'),
      sender: text('sender'),
      wanted: (json['wanted']! as List).cast<String>(),
      unwanted: (json['unwanted']! as List).cast<String>(),
    ),
    final kind => throw FormatException('Unknown kind of edit: $kind'),
  };
}
