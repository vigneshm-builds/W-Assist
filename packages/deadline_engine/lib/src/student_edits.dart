/// The student's edits in a fixed order, ready to be laid over a replay.
library;

import 'model.dart';

/// What an [UndoChange] takes away, worked out from the chat as it was when
/// the student made it.
class UndoneChange {
  final UndoChange edit;

  /// The deadline's id at that time.
  final String deadlineId;

  /// The clauses that made this change or repeated it. None of them counts for
  /// the deadline any more, nor does anything else in the message itself.
  final Set<String> clauseIds;

  /// Those of [clauseIds] that were about no other deadline.
  final Set<String> onlyAboutIt;

  /// The date that each other clause left the deadline at. Without the undone
  /// change it must not become a later one unasked.
  final Map<String, DueDate> datesLeft;

  /// Every deadline by id as it was just before the undo.
  final Map<String, Deadline> before;

  const UndoneChange({
    required this.edit,
    required this.deadlineId,
    required this.clauseIds,
    required this.onlyAboutIt,
    required this.datesLeft,
    required this.before,
  });
}

/// Edits for one replay. Their order in the list given never matters.
class StudentEdits {
  /// The edits that take effect, oldest first.
  final List<StudentEdit> timed;
  final List<UndoneChange> undone;

  /// Every deadline id that the student ever edited.
  final Set<String> _edited;

  /// The edits by deadline id that must reach nothing but what the student saw
  /// as that deadline.
  final _marks = <String, List<StudentEdit>>{};
  final _choices = <String, AnswerDeadline>{};
  final _dates = <String, AnswerDate>{};

  /// Of [edits], which must be [inOrder], only the first [count] take effect.
  StudentEdits(List<StudentEdit> edits, this.undone, {int? count})
    : timed = [...edits.take(count ?? edits.length)],
      _edited = {for (final edit in edits) ?_deadlineOf(edit)} {
    for (final edit in edits) {
      if (edit
          case Tick(:final String? deadlineId, ticked: true) ||
              SetDate(:final String? deadlineId) ||
              Dismiss(:final String? deadlineId) ||
              AnswerDeadline(:final deadlineId)
          when deadlineId != null) {
        _marks.putIfAbsent(deadlineId, () => []).add(edit);
      }
    }
    for (final edit in timed) {
      if (edit is AnswerDeadline) _choices[_clauseOf(edit.questionId)] = edit;
      if (edit is AnswerDate) _dates[_clauseOf(edit.questionId)] = edit;
    }
  }

  /// The last answer to the question that the clause with [clauseId] raised.
  AnswerDeadline? choiceFor(String clauseId) => _choices[clauseId];

  /// Whether the student said that the clause with [clauseId] is new work.
  bool isAnsweredNew(String clauseId) => choiceFor(clauseId)?.isNew ?? false;

  AnswerDate? dateFor(String clauseId) => _dates[clauseId];

  bool haveEdited(String deadlineId) => _edited.contains(deadlineId);

  /// The edits that ticked, dated, dismissed or chose the deadline [id].
  List<StudentEdit> marksOn(String id) => _marks[id] ?? const [];

  /// Whether the clause with [clauseId] was undone before [time].
  bool wasUndone(String clauseId, {required DateTime before}) => undone.any(
    (u) => u.edit.madeAt.isBefore(before) && u.clauseIds.contains(clauseId),
  );

  /// Whether an undo after [mark] would join the listed deadline with [id] to
  /// the marked one with [other], and so mark both.
  bool undoWouldJoin(String id, String other, {required StudentEdit mark}) =>
      undone.any(
        (u) =>
            u.deadlineId == other &&
            u.before.containsKey(id) &&
            !mark.madeAt.isAfter(u.edit.madeAt),
      );

  /// Each edit once, oldest first. Of edits made at the same time the one that
  /// can never cause a missed deadline comes last, and so counts.
  static List<StudentEdit> inOrder(Iterable<StudentEdit> edits) =>
      {...edits}.toList()..sort((a, b) {
        final byTime = a.madeAt.compareTo(b.madeAt);
        if (byTime != 0) return byTime;
        final byRank = _rank(a).compareTo(_rank(b));
        if (byRank != 0) return byRank;
        final byDate = switch ((a, b)) {
          (SetDate(due: final a), SetDate(due: final b)) ||
          (
            AnswerDate(due: final a),
            AnswerDate(due: final b),
          ) => b.compareTo(a),
          // Of two with the same id the first counts.
          (AddByHand(due: final a), AddByHand(due: final b)) => a.compareTo(b),
          _ => 0,
        };
        return byDate != 0 ? byDate : '$a'.compareTo('$b');
      });
}

int _rank(StudentEdit edit) => switch (edit) {
  AddByHand() => 0,
  Dismiss() => 1,
  UndoChange() => 2,
  SetDate() => 3,
  Tick(ticked: true) => 4,
  Tick() => 5,
  AnswerDate() => 6,
  AnswerDeadline(isNew: false, deadlineId: null) => 7,
  AnswerDeadline(isNew: false) => 8,
  AnswerDeadline() => 9,
  Remark() => 10,
};

String? _deadlineOf(StudentEdit edit) => switch (edit) {
  Tick(:final deadlineId) ||
  SetDate(:final deadlineId) ||
  Dismiss(:final deadlineId) ||
  UndoChange(:final deadlineId) => deadlineId,
  AnswerDeadline(:final deadlineId) => deadlineId,
  AnswerDate() || AddByHand() || Remark() => null,
};

/// The id of the clause that raised the question with [questionId].
String _clauseOf(String questionId) => questionId.endsWith('?')
    ? questionId.substring(0, questionId.length - 1)
    : questionId;
