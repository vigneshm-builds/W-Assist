/// The words of a question and the answers the engine can carry out.
library;

import 'package:deadline_engine/deadline_engine.dart';

import 'home_list.dart';
import 'wording.dart';

/// A question with what is needed to show it.
class Asked {
  final String groupId;
  final Question question;

  /// Null when the message is no longer stored.
  final ChatMessage? message;

  /// The deadlines it may be about.
  final List<Deadline> about;

  const Asked({
    required this.groupId,
    required this.question,
    required this.message,
    required this.about,
  });
}

class Choice {
  final String label;
  final String? detail;

  /// The edit that carries it out, or null when it adds [newSubject].
  final StudentEdit Function(DateTime madeAt)? edit;
  final String? newSubject;

  const Choice(this.label, {this.detail, this.edit, this.newSubject});
}

const _aboutDates = {
  QuestionKind.whichDate,
  QuestionKind.conflict,
  QuestionKind.ownDateChanged,
};

/// Every date a question is about, the earliest first.
List<DueDate> datesOf(Asked asked) => {
  ?asked.question.proposed,
  ?asked.question.alternative,
  if (_aboutDates.contains(asked.question.kind))
    for (final d in asked.about) ...[d.due, ...d.reminderDates],
}.toList()..sort();

/// Whether every date it is about is so long over that nobody needs to answer.
bool isLongPast(Asked asked, DateTime now) {
  final days = [
    for (final due in datesOf(asked)) due.day,
    for (final d in asked.about) d.due.day,
  ];
  if (days.isEmpty) {
    final sentAt = asked.message?.sentAt;
    return sentAt != null && daysBetween(sentAt, now) > 2 * keptDays;
  }
  return days.every((day) => daysBetween(day, now) > keptDays);
}

String questionInWords(Asked asked, DateTime now) {
  final d = asked.about.firstOrNull;
  final isCancelled = d?.status == DeadlineStatus.cancelled;
  final word = asked.question.subjectWord;
  final title = titleInWords(d?.title ?? '');
  return switch (asked.question.kind) {
    QuestionKind.whichDate => 'Which date is right for $title?',
    QuestionKind.conflict when isCancelled => 'Is $title still on?',
    QuestionKind.conflict =>
      'The group gave different dates for $title. Which is right?',
    QuestionKind.ownDateChanged when d != null =>
      'You set $title to ${dueInWords(d.due, now)}. '
          'This message says otherwise.',
    QuestionKind.ownDateChanged => 'This message says something else.',
    QuestionKind.newOrChange when asked.about.isEmpty =>
      'Is this a new deadline?',
    QuestionKind.newOrChange => 'Is this new, or about one you have?',
    QuestionKind.lateExtension => 'Which deadline got more time?',
    QuestionKind.unknownSubject when word != null => 'What is “$word”?',
    QuestionKind.unknownSubject ||
    QuestionKind.whichDeadline => 'Which deadline is this about?',
  };
}

List<Choice> choicesFor(Asked asked, DateTime now) {
  final q = asked.question;
  final proposed = q.proposed;
  Choice pick(String label, String? id, {bool isNew = false, String? detail}) =>
      Choice(
        label,
        detail: detail,
        edit: (at) => AnswerDeadline(
          madeAt: at,
          questionId: q.id,
          deadlineId: id,
          isNew: isNew,
        ),
      );

  if (_aboutDates.contains(q.kind)) {
    final d = asked.about.firstOrNull;
    if (d == null) return const [];
    final isOwn = q.kind == QuestionKind.ownDateChanged;
    final isCancelled = d.status == DeadlineStatus.cancelled;
    return [
      for (final due in datesOf(asked))
        if (isOwn && due == d.due)
          pick('Keep ${dueInWords(due, now)}', null, detail: 'Your date')
        else
          Choice(
            isCancelled
                ? 'Yes, on ${dueInWords(due, now)}'
                : dueInWords(due, now),
            detail: !isCancelled && due == d.due ? 'The date it has now' : null,
            edit: (at) => AnswerDate(madeAt: at, questionId: q.id, due: due),
          ),
      if (isCancelled) pick('No, it is cancelled', null),
      if (isOwn && proposed == null) pick('It is cancelled', d.id),
    ];
  }

  final word = q.subjectWord;
  return [
    for (final d in asked.about)
      pick(
        titleInWords(d.title),
        d.id,
        detail: proposed == null || proposed == d.due
            ? 'Due ${dueInWords(d.due, now)}'
            : 'Moves from ${dueInWords(d.due, now)} '
                  'to ${dueInWords(proposed, now)}',
      ),
    if (q.canBeNew && proposed != null && q.kind != QuestionKind.lateExtension)
      pick(
        'A new deadline',
        null,
        isNew: true,
        detail: 'Due ${dueInWords(proposed, now)}',
      ),
    if (word != null)
      Choice(
        'Add $word to my subjects',
        detail: 'The app will know it from now on',
        newSubject: word,
      ),
    pick(asked.about.isEmpty ? 'Not a deadline' : 'None of these', null),
  ];
}
