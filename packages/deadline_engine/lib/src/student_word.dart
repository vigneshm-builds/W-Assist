/// Where the word of the student stands against what a message says.
library;

import 'announcement.dart';
import 'clause_links.dart';
import 'deadline_book.dart';
import 'model.dart';
import 'tracked_deadline.dart';

extension StudentWord on DeadlineBook {
  /// Whether the student undid what [said] does to [known].
  bool isUndone(TrackedDeadline known, Said said) => edits.undone.any(
    (u) =>
        (u.edit.messageId == said.message.id ||
            u.clauseIds.contains(clauseIdOf(said))) &&
        identical(find(u.deadlineId), known),
  );

  /// As [isUndone], and shows it in the history.
  bool leaveOut(TrackedDeadline known, Said said) {
    if (!isUndone(known, said)) return false;
    final mentionedAt = known.mentionedAt;
    record(known, said, known.deadline.due, const ['undone by you']);
    known
      ..mentionedAt = mentionedAt
      ..datedBy = said.message.id;
    return true;
  }

  /// Whether [said] is about nothing but a change that the student undid.
  bool leaveOutClause(Said said) {
    for (final u in edits.undone) {
      if (!u.onlyAboutIt.contains(clauseIdOf(said))) continue;
      final known = find(u.deadlineId);
      if (known != null) return leaveOut(known, said);
    }
    return false;
  }

  /// Whether the student's own date, or answer, stands against [date]. If that
  /// is news to the student, it becomes a question.
  bool keepsStudentsDate(
    TrackedDeadline known,
    Said said,
    DueDate date,
    List<String> reasons, {
    required bool counted,
  }) {
    if (date == known.deadline.due) return false;
    final sentAt = said.message.sentAt;
    if (known.answered case final answered?) {
      // The student has seen these dates. A plain date is news, though, when
      // the question was only how to read one.
      if (!sentAt.isAfter(answered.until) &&
          (counted || answered.kind != QuestionKind.whichDate) &&
          answered.covers(date, extendByDays: said.clause.extendByDays)) {
        mention(known, said, reasons);
        return true;
      }
      if (!sentAt.isAfter(answered.until.add(conflictWindow))) {
        keepDate(known, said, date, reasons, QuestionKind.ownDateChanged);
        return true;
      }
    }
    if (!known.hasOwnDate) return false;
    keepDate(known, said, date, reasons, QuestionKind.ownDateChanged);
    return true;
  }

  /// Whether [said] moves [known] to a later date than it did, if at all, when
  /// the student undid something else: it was in conflict with that, or counted
  /// from it.
  bool isLaterByUndo(TrackedDeadline known, Said said, DueDate to) =>
      edits.undone.any((u) {
        final left = u.datesLeft[clauseIdOf(said)];
        final isLater = left == null
            ? !said.message.sentAt.isAfter(u.edit.madeAt)
            : to.compareTo(left) > 0;
        return isLater && identical(find(u.deadlineId), known);
      });

  /// Whether [said] would cancel [known] only because the student undid
  /// something: it was seen, and did nothing to [known] then.
  bool isCancelledByUndo(TrackedDeadline known, Said said) {
    final id = clauseIdOf(said);
    return edits.choiceFor(id) == null &&
        edits.undone.any(
          (u) =>
              !said.message.sentAt.isAfter(u.edit.madeAt) &&
              !u.datesLeft.containsKey(id) &&
              identical(find(u.deadlineId), known),
        );
  }

  /// Leaves [known] as it is and asks about [date], with its own date too
  /// unless that is the student's.
  void keepDate(
    TrackedDeadline known,
    Said said,
    DueDate date,
    List<String> reasons,
    QuestionKind kind,
  ) {
    final due = known.deadline.due;
    final others = known.disagreeing(said.message, date);
    record(known, said, due, [
      ...reasons,
      switch (kind) {
        QuestionKind.conflict => 'later than before your undo',
        QuestionKind.whichDate => 'not earlier than the date it has',
        _ => 'your own date stays',
      },
    ]);
    addStep(known, said, ChangeKind.date, date, applied: false);
    known
      ..countChange(said.message)
      ..addStated((message: said.message, before: known.deadline, date: date));
    askDates(known, said, kind, {
      if (kind != QuestionKind.ownDateChanged) due,
      date,
      for (final o in others)
        if (!agree(o.date, due)) o.date,
    });
  }

  /// Whether the student chose between these [dates] after seeing [said].
  bool isAnswered(TrackedDeadline known, Said said, Set<DueDate> dates) {
    final answered = known.answered;
    return answered != null &&
        !said.message.sentAt.isAfter(answered.until) &&
        dates.every(
          (date) =>
              agree(date, known.deadline.due) ||
              answered.dates.any((d) => agree(d, date)),
        );
  }
}
