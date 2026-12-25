/// Lays the student's edits and answers over the deadlines of a replay.
library;

import 'announcement.dart';
import 'clause.dart';
import 'date_reader.dart';
import 'deadline_book.dart';
import 'model.dart';
import 'open_questions.dart';
import 'student_edits.dart';
import 'tracked_deadline.dart';

const _chosen = ['you chose this deadline'];
const _answered = ['your answer'];

extension StudentAnswers on DeadlineBook {
  /// Carries out an edit that does not depend on a place in the chat. Returns
  /// false when its deadline is not known yet.
  bool apply(StudentEdit edit, {required int position}) {
    switch (edit) {
      case AddByHand():
        addByHand(edit, position);
      case Tick(:final deadlineId, :final ticked):
        final known = find(deadlineId);
        if (known == null) return false;
        known
          ..deadline = known.deadline.copyWith(ticked: ticked)
          ..countEdit();
      case SetDate(:final deadlineId):
        final known = find(deadlineId);
        if (known == null) return false;
        _setOwnDate(known, edit);
      case Dismiss(:final deadlineId):
        final known = find(deadlineId);
        if (known == null) return false;
        known.isDismissed = true;
        questions.withdraw(known.deadline.id);
      case UndoChange():
        for (final undone in edits.undone) {
          if (undone.edit != edit) continue;
          final known = find(undone.deadlineId);
          if (known == null) return false;
          known.countEdit(atLeast: undone.revision + 1);
        }
      case AnswerDeadline() || AnswerDate():
        break;
    }
    return true;
  }

  void _setOwnDate(TrackedDeadline known, SetDate edit) {
    final due = edit.due;
    known
      ..forgetStated()
      ..recordEdit(edit.madeAt, due, const ['your own date'])
      ..steps.add((
        messageId: '',
        clauseId: '',
        kind: ChangeKind.date,
        date: due,
        applied: true,
      ))
      ..answered = null
      ..hasOwnDate = true
      ..isDismissed = false
      ..countEdit();
    _settleOn(known, due);
  }

  /// [due] is the student's word: whatever made the date doubtful is over.
  void _settleOn(TrackedDeadline known, DueDate due) {
    known.deadline = known.deadline.copyWith(
      due: due,
      status: DeadlineStatus.open,
      flags: {...known.deadline.flags}
        ..remove(DeadlineFlag.checkDate)
        ..remove(DeadlineFlag.postponedNoDate),
    );
    questions.settleByStudent(known.deadline.id, due);
  }

  /// Whether the student said that [said] is not about [known], or not about
  /// any known deadline when that is null.
  bool isAnsweredOtherwise(Said said, TrackedDeadline? known) {
    final choice = edits.choiceFor(clauseIdOf(said));
    if (choice == null) return false;
    if (choice.isNew) return known != null;
    final id = choice.deadlineId;
    if (id == null) return true;
    final chosen = find(id);
    return chosen != null && !identical(chosen, known);
  }

  /// What undoing [edit] takes away, or null when its message did nothing to
  /// its deadline.
  UndoneChange? undone(UndoChange edit) {
    final known = find(edit.deadlineId);
    if (known == null) return null;
    final id = known.deadline.id;
    final own = clausesAbout(id, inMessage: edit.messageId);
    if (own.isEmpty) return null;
    final clauses = {...own, ...known.sameChange(edit.messageId)};
    return UndoneChange(
      edit: edit,
      deadlineId: id,
      clauseIds: clauses,
      onlyAboutIt: {
        for (final clause in clauses)
          if (isOnlyAbout(clause, id)) clause,
      },
      disputed: {
        for (final step in known.steps)
          if (step.kind == ChangeKind.date &&
              !step.applied &&
              !clauses.contains(step.clauseId))
            step.clauseId,
      },
      revision: known.deadline.revision,
    );
  }

  /// Applies the student's answers to what [said] raised or repeated.
  void answer(Said said) {
    _answerChoice(said);
    if (edits.dateFor(clauseIdOf(said)) case final answer?) {
      _answerDate(said, answer);
    }
  }

  void _answerChoice(Said said) {
    final id = clauseIdOf(said);
    final asked = questions.choiceAskedBy(id, said.clause);
    final choice = edits.choiceFor(id);
    if (asked == null) {
      if (choice != null) _answerCancelled(said, choice);
      return;
    }
    if (choice != null) {
      _choose(said, asked, choice);
    } else if (asked.id != questionId(id)) {
      return;
    } else if (said.clause.type == MessageClass.newDeadline &&
        edits.haveEdited(id) &&
        !tracked.containsKey(id)) {
      // The student knew it as a deadline before an older message made it
      // doubtful whether it is one.
      questions.remove(asked);
      _createFrom(said, asked);
    } else {
      _answerAgain(said, asked);
    }
  }

  /// Carries out [choice], or leaves the question when nothing fits it.
  void _choose(Said said, Question asked, AnswerDeadline choice) {
    TrackedDeadline? known;
    if (choice.isNew) {
      if (asked.proposed == null || tracked.containsKey(clauseIdOf(said))) {
        return;
      }
      questions.remove(asked);
      known = _createFrom(said, asked);
    } else if (choice.deadlineId case final id?) {
      known = find(id);
      if (known == null) return;
      questions.remove(asked);
      _pick(known, said, asked);
    } else {
      questions.remove(asked);
    }
    known?.countEdit();
    answeredChoices.add((
      said: said,
      question: asked,
      until: choice.madeAt,
      chosen: known,
    ));
  }

  TrackedDeadline _createFrom(Said said, Question asked) {
    create(
      said,
      DateReading(
        due: asked.proposed!,
        alternative: asked.alternative,
        start: 0,
        end: 0,
      ),
    );
    return tracked[clauseIdOf(said)]!;
  }

  /// Does to [known] what [said] says.
  void _pick(TrackedDeadline known, Said said, Question asked) {
    switch (said.clause.type) {
      case MessageClass.cancellation:
        return cancel(known, said, _chosen);
      case MessageClass.postponedNoDate:
        return postpone(known, said, _chosen);
      case MessageClass.confirmation:
        return _pickDenied(known, said, asked);
      default:
        break;
    }
    if (known.deadline.status == DeadlineStatus.cancelled) {
      known.deadline = known.deadline.copyWith(status: DeadlineStatus.open);
    }
    final proposed = asked.proposed;
    if (said.clause.date == null) return move(known, said, _chosen);
    if (proposed == null) return;
    if (asked.alternative case final alternative?) {
      known.countChange(said.message);
      return askDates(known, said, QuestionKind.whichDate, {
        proposed,
        alternative,
      });
    }
    setDate(known, said, proposed, _chosen);
  }

  /// "No extension" or "not cancelled" was about [known].
  void _pickDenied(TrackedDeadline known, Said said, Question asked) {
    final due = known.deadline.due;
    final DueDate? date;
    if (known.deadline.status == DeadlineStatus.cancelled) {
      date = keepingTime(said.clause.date?.due ?? due, due);
    } else if (asked.alternative == null) {
      date = asked.proposed;
    } else {
      date =
          known.dateBeforeMove(said.message, retracts: true) ?? asked.proposed;
    }
    if (date == null || isUndone(known, said)) return;
    _setAnswered(known, said, keepingTime(date, due), _chosen);
  }

  /// [said] raised a question that was answered at an earlier message. The
  /// answer covers it if the student had seen it, or if it tells nothing new.
  void _answerAgain(Said said, Question asked) {
    for (final a in answeredChoices.reversed) {
      if (!saysTheSame(a.said.clause, said.clause)) continue;
      final sentAt = said.message.sentAt;
      // A later "extended by 2 days" can be a second extension.
      final canCountTwice = said.clause.extendByDays != null;
      final wasSeen =
          !sentAt.isAfter(a.until) &&
          !(canCountTwice &&
              sentAt.difference(a.said.message.sentAt) > echoWindow);
      final due = a.chosen?.deadline.due;
      final isKnown =
          !canCountTwice &&
          asked.alternative == null &&
          asked.proposed != null &&
          asked.proposed == due;
      if (!wasSeen && !isKnown) return;
      questions.remove(asked);
      if (a.chosen case final known?) mention(known, said, _chosen);
      return;
    }
  }

  /// Answers without a date to a question about dates: the message was wrong
  /// about a cancellation, or right against the student's own date.
  void _answerCancelled(Said said, AnswerDeadline choice) {
    final known = find(clauseIdOf(said));
    final asked = questions.datesAskedBy(clauseIdOf(said), known?.deadline.id);
    if (asked == null || choice.isNew) return;
    final about = tracked[asked.question.deadlineIds.single]!;
    final isOwn = asked.question.kind == QuestionKind.ownDateChanged;
    final isCancelled = about.deadline.status == DeadlineStatus.cancelled;
    if (choice.deadlineId case final id?) {
      if (isOwn &&
          identical(find(id), about) &&
          asked.clause.type == MessageClass.cancellation) {
        about.hasOwnDate = false;
        questions.remove(asked.question);
        cancel(about, said, _chosen);
        about.countEdit();
      }
    } else if (isOwn || isCancelled) {
      questions.remove(asked.question);
      about
        ..countEdit()
        ..answered = (
          until: choice.madeAt,
          kind: asked.question.kind,
          dates: asked.dates,
          reopened: !isCancelled,
        );
    }
  }

  void _answerDate(Said said, AnswerDate answer) {
    final id = clauseIdOf(said);
    final asked = questions.datesAskedBy(id, find(id)?.deadline.id);
    final known = asked == null
        ? find(id)
        : tracked[asked.question.deadlineIds.single];
    if (known == null || known.isDismissed || isUndone(known, said)) return;
    // The question is gone, as an older message settled it. An earlier date
    // still counts, for the student may know better.
    final deadline = known.deadline;
    if (asked == null &&
        (deadline.status == DeadlineStatus.cancelled ||
            answer.due.compareTo(deadline.due) >= 0)) {
      return;
    }
    final answered = (
      until: answer.madeAt,
      kind: asked?.question.kind ?? QuestionKind.conflict,
      dates: asked?.dates ?? {deadline.due},
      reopened: deadline.status == DeadlineStatus.cancelled,
    );
    known.hasOwnDate = known.hasOwnDate && answer.due == deadline.due;
    _setAnswered(known, said, answer.due, _answered);
    known
      ..answered = answered
      ..countEdit();
  }

  void _setAnswered(
    TrackedDeadline known,
    Said said,
    DueDate due,
    List<String> reasons,
  ) {
    final deadline = known.deadline;
    if (deadline.status == DeadlineStatus.cancelled) {
      addStep(known, said, ChangeKind.cancellation, due, applied: true);
    }
    known.forgetStated();
    record(known, said, due, reasons);
    addStep(known, said, ChangeKind.date, due, applied: due != deadline.due);
    _settleOn(known, due);
  }
}
