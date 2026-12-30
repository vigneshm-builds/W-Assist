/// Lays the student's edits and answers over the deadlines of a replay.
library;

import 'announcement.dart';
import 'clause.dart';
import 'clause_links.dart';
import 'date_reader.dart';
import 'deadline_book.dart';
import 'model.dart';
import 'open_questions.dart';
import 'student_edits.dart';
import 'student_word.dart';
import 'tracked_deadline.dart';

const _chosen = ['you chose this deadline'];
const _byAnswer = ['your answer'];

extension StudentAnswers on DeadlineBook {
  /// Carries out an edit that does not depend on a place in the chat. Returns
  /// false when its deadline is not known yet.
  ///
  /// A deadline that is edited after it was dismissed was still in the list
  /// then, so it was other work, which only now looks the same.
  bool apply(StudentEdit edit, {required int position}) {
    switch (edit) {
      case Remark():
        return true;
      case AddByHand(:final id):
        if (tracked.containsKey(id)) return true;
        _addByHand(edit, position);
      case Tick(:final deadlineId, :final ticked):
        final known = findJoined(deadlineId);
        if (known == null) return false;
        known
          ..deadline = known.deadline.copyWith(ticked: ticked)
          ..isDismissed = false
          ..countEdit();
      case SetDate(:final deadlineId):
        final known = findJoined(deadlineId) ?? find(deadlineId);
        if (known == null) return false;
        // Not surely the same deadline, so its date can only become earlier.
        if (findJoined(deadlineId) == null &&
            edit.due.compareTo(known.deadline.due) >= 0) {
          return false;
        }
        _setOwnDate(known, edit);
      case Dismiss(:final deadlineId):
        final known = findJoined(deadlineId);
        if (known == null) return false;
        known.isDismissed = true;
        questions.withdraw(known.deadline.id);
      case UndoChange():
        final undone = edits.undone.where((u) => u.edit == edit).firstOrNull;
        if (undone == null) return true;
        final known = find(undone.deadlineId);
        if (known == null) return false;
        known
          ..isDismissed = false
          ..countEdit();
        _keepRevisions(undone);
      case AnswerDeadline() || AnswerDate():
        final changed = answered[edit];
        if (changed == null) return true;
        for (final at in changed) {
          at.known
            ..countEdit()
            ..raiseRevision(at.revision + events - at.events + 2);
          if (at.isChosen) at.known.isDismissed = false;
        }
    }
    events++;
    return true;
  }

  /// Adds a deadline as the student wrote it.
  void _addByHand(AddByHand edit, int position) {
    final AddByHand(:id, :due) = edit;
    final topic = topicOf(edit.title);
    tracked[id] = TrackedDeadline(
      Deadline(
        id: id,
        groupId: edit.groupId,
        topic: topic,
        title: edit.title,
        due: due,
        status: DeadlineStatus.open,
        ticked: false,
        flags: const {},
        reminderDates: [due],
        history: [
          HistoryEntry(
            messageId: '',
            sender: '',
            at: edit.madeAt,
            from: null,
            to: due,
            reasons: const ['added by you'],
          ),
        ],
        messageIds: const {},
        revision: 0,
      ),
      position,
      datedBy: '',
    );
    tracked[id]!.announcements.add((
      clauseId: id,
      topic: topic,
      title: titleOf(topic, edit.title),
      due: due,
      alternative: null,
      at: edit.madeAt,
    ));
    if (!namesSubject(topic) && topic.kind == null) return;
    settleDenials(topic, due);
    questions.settleNew(topic, due);
  }

  void _setOwnDate(TrackedDeadline known, SetDate edit) {
    // An answer given later is the student's last word, though it took effect
    // at its message, before this.
    bool isLater(DateTime? answeredAt) =>
        answeredAt?.isAfter(edit.madeAt) ?? false;
    final chosenLater = [
      for (final a in answeredChoices)
        if (identical(a.chosen, known) && isLater(a.until)) a,
    ];
    bool isChange(AnsweredChoice a) =>
        a.said.clause.type == MessageClass.change ||
        a.said.clause.type == MessageClass.newDeadline;
    if (known.deadline.status == DeadlineStatus.cancelled &&
        chosenLater.any(
          (a) => a.said.clause.type == MessageClass.cancellation,
        )) {
      return known.countEdit();
    }
    // The earliest counts. An own date from before the message may have kept
    // the chosen one from becoming the deadline's date.
    final possible = [
      edit.due,
      if (isLater(known.answered?.until) || chosenLater.any(isChange))
        known.deadline.due,
      for (final a in chosenLater.where(isChange)) ?a.question.proposed,
    ]..sort();
    final due = possible.first;
    known
      ..forgetStated()
      ..recordEdit(edit.madeAt, due, const ['your own date'])
      ..steps.add((
        messageId: '',
        clauseId: '',
        kind: ChangeKind.date,
        date: due,
        due: due,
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

  /// Whether [known] is only a deadline since the student, who had seen [said],
  /// answered that it is new.
  bool wasMadeAfter(TrackedDeadline known, Said said) => answeredChoices.any(
    (a) =>
        identical(a.chosen, known) &&
        clauseIdOf(a.said) == known.deadline.id &&
        !said.message.sentAt.isAfter(a.until),
  );

  /// Whether the student chose what [said] is about.
  bool hasChoice(Said said) => edits.choiceFor(clauseIdOf(said)) != null;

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
    final own = links.about(id, messageId: edit.messageId);
    if (own.isEmpty) return null;
    final clauses = {...own, ...known.sameChange(edit.messageId)};
    return UndoneChange(
      edit: edit,
      deadlineId: id,
      clauseIds: clauses,
      onlyAboutIt: {
        for (final clause in clauses)
          if (links.only(clause) == id) clause,
      },
      datesLeft: {
        for (final step in known.steps)
          if (!clauses.contains(step.clauseId)) step.clauseId: step.due,
      },
      before: {
        for (final MapEntry(key: id, value: known) in tracked.entries)
          id: known.deadline,
      },
    );
  }

  /// Without the messages that [undone] took away the revisions start lower.
  /// A calendar would take the deadlines as they are now for old ones.
  void _keepRevisions(UndoneChange undone) {
    for (final MapEntry(key: id, value: before) in undone.before.entries) {
      final known = find(id);
      if (known == null) continue;
      final now = known.deadline;
      final isChanged =
          id == undone.deadlineId ||
          now.due != before.due ||
          now.status != before.status;
      known.raiseRevision(before.revision + (isChanged ? 1 : 0));
    }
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
      if (choice == null) return;
      if (choice.isNew) return _createNew(said, choice);
      _answerCancelled(said, choice);
    } else if (choice != null) {
      _choose(said, asked, choice);
    } else if (said.clause.type == MessageClass.newDeadline &&
        edits.haveEdited(id) &&
        !tracked.containsKey(id)) {
      // The student knew it as a deadline before an older message made it
      // doubtful whether it is one.
      questions.removeChoice(clauseIdOf(said), said.clause);
      _createFrom(said, asked);
    } else if (asked.id == questionId(id)) {
      _answerAgain(said, asked);
    }
  }

  /// The student knew the announcement in [said] as new work before an older
  /// message made it look like a known deadline.
  void _createNew(Said said, AnswerDeadline choice) {
    final id = clauseIdOf(said);
    final reading = said.clause.date;
    if (said.clause.type != MessageClass.newDeadline ||
        reading == null ||
        tracked.containsKey(id)) {
      return;
    }
    create(said, reading);
    _countAnswer(choice, tracked[id]!, 0);
  }

  /// Carries out [choice], or leaves the question when nothing fits it.
  void _choose(Said said, Question asked, AnswerDeadline choice) {
    TrackedDeadline? known;
    int? revision;
    if (choice.isNew) {
      // An extension without a date was counted from other work.
      if (said.clause.date == null ||
          asked.proposed == null ||
          tracked.containsKey(clauseIdOf(said))) {
        return;
      }
      questions.removeChoice(clauseIdOf(said), said.clause);
      known = _createFrom(said, asked);
    } else if (choice.deadlineId case final id?) {
      known = find(id);
      if (known == null) return;
      revision = known.deadline.revision;
      questions.removeChoice(clauseIdOf(said), said.clause);
      _pick(known, said, asked);
    } else {
      questions.removeChoice(clauseIdOf(said), said.clause);
    }
    if (known != null) {
      _countAnswer(choice, known, revision ?? 0, others: asked.deadlineIds);
    }
    answeredChoices.add((
      said: said,
      question: asked,
      until: choice.madeAt,
      chosen: known,
    ));
  }

  /// Counts [answer] now and again when it was made. Without it, the messages
  /// since then may each have raised the revision of [known], which was
  /// [revision], and of the [others] that it could have been.
  void _countAnswer(
    StudentEdit answer,
    TrackedDeadline known,
    int revision, {
    List<String> others = const [],
  }) {
    known.countEdit();
    answered[answer] = [
      (known: known, revision: revision, events: events, isChosen: true),
      for (final id in others)
        if (tracked[id] case final other? when !identical(other, known))
          (
            known: other,
            revision: other.deadline.revision,
            events: events,
            isChosen: false,
          ),
    ];
  }

  TrackedDeadline _createFrom(Said said, Question asked) {
    // The other dates that a time can mean are those of known work.
    final isTime = said.clause.date?.dayAssumed ?? false;
    create(
      said,
      DateReading(
        due: isTime ? nextTime(said) : asked.proposed!,
        alternative: isTime ? null : asked.alternative,
        start: 0,
        end: 0,
      ),
    );
    return tracked[clauseIdOf(said)]!;
  }

  /// Does to [known] what [said] says.
  void _pick(TrackedDeadline known, Said said, Question asked) {
    if (said.clause.disownsDay) {
      // The question named the date that is wrong, not the one that is right.
      return askDates(known, said, QuestionKind.conflict, {
        ?known.dateBeforeDisowned(said.message),
        known.deadline.due,
      });
    }
    switch (said.clause.type) {
      case MessageClass.cancellation:
        // Chosen after the student gave the date, so it is no news.
        known.hasOwnDate = false;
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
    if (said.clause.date!.dayAssumed) return setTime(known, said, _chosen);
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
      final isSame =
          isSameStatement(a.said.clause, said.clause) ||
          a.said.clause.topic == said.clause.topic &&
              asksTheSame(a.question, asked);
      if (!isSame) continue;
      final wasSeen = !said.message.sentAt.isAfter(a.until);
      final due = a.chosen?.deadline.due;
      // A later "extended by 2 days" can be a second extension.
      final isKnown =
          said.clause.extendByDays == null &&
          asked.alternative == null &&
          asked.proposed != null &&
          asked.proposed == due;
      if (!wasSeen && !isKnown) return;
      questions.removeChoice(clauseIdOf(said), said.clause);
      if (a.chosen case final known?) mention(known, said, _chosen);
      return;
    }
  }

  /// Answers without a date to a question about dates: the message was wrong
  /// about a cancellation, or right against the student's own date.
  void _answerCancelled(Said said, AnswerDeadline choice) {
    final known = find(clauseIdOf(said));
    final asked = questions.datesAskedBy(clauseIdOf(said), known?.deadline.id);
    if (asked == null) return;
    final about = tracked[asked.question.deadlineIds.single]!;
    final revision = about.deadline.revision;
    final isOwn = asked.question.kind == QuestionKind.ownDateChanged;
    final isCancelled = about.deadline.status == DeadlineStatus.cancelled;
    if (choice.deadlineId case final id?) {
      if (isOwn &&
          identical(find(id), about) &&
          asked.clause.type == MessageClass.cancellation) {
        about.hasOwnDate = false;
        questions.remove(asked.question);
        cancel(about, said, _chosen);
        _countAnswer(choice, about, revision);
      }
    } else if (isOwn || isCancelled) {
      questions.remove(asked.question);
      about.answered = (
        until: choice.madeAt,
        kind: asked.question.kind,
        dates: asked.dates,
        before: about.deadline.due,
        reopened: !isCancelled,
      );
      _countAnswer(choice, about, revision);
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
    // still counts, for the student may know better, and so does the same one:
    // then the other date that the words can mean is no other work.
    final deadline = known.deadline;
    final other = questions.choiceAskedBy(id, said.clause);
    final isAnswered =
        other != null &&
        other.kind == QuestionKind.newOrChange &&
        answer.due == deadline.due;
    if (asked == null &&
        (deadline.status == DeadlineStatus.cancelled ||
            answer.due.compareTo(deadline.due) >= 0 && !isAnswered)) {
      return;
    }
    if (asked != null) questions.remove(asked.question);
    if (asked == null && isAnswered) questions.removeChoice(id, said.clause);
    final answeredDates = (
      until: answer.madeAt,
      kind:
          asked?.question.kind ??
          (isAnswered ? QuestionKind.whichDate : QuestionKind.conflict),
      dates: asked?.dates ?? {deadline.due, if (isAnswered) ?other.proposed},
      before: deadline.due,
      reopened: deadline.status == DeadlineStatus.cancelled,
    );
    known.hasOwnDate = known.hasOwnDate && answer.due == deadline.due;
    _setAnswered(known, said, answer.due, _byAnswer);
    known.answered = answeredDates;
    _countAnswer(answer, known, deadline.revision);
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
