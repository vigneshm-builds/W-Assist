/// What can happen to the deadlines of a group, and the questions about them.
library;

import 'announcement.dart';
import 'clause.dart';
import 'clause_action.dart';
import 'clause_links.dart';
import 'date_reader.dart';
import 'matcher.dart';
import 'model.dart';
import 'open_questions.dart';
import 'student_edits.dart';
import 'student_word.dart';
import 'tracked_deadline.dart';

/// A question the student answered, and the deadline that came of it.
typedef AnsweredChoice = ({
  Said said,
  Question question,
  DateTime until,
  TrackedDeadline? chosen,
});

/// A deadline as an answer found it: its revision, and how many clauses and
/// edits had come until then.
typedef AnsweredAt = ({
  TrackedDeadline known,
  int revision,
  int events,
  bool isChosen,
});

/// The deadlines and open questions of one group. It carries out what
/// `GroupReplay` decides, and keeps dates, history and questions in step.
class DeadlineBook {
  /// By deadline id, in the order they were announced.
  final tracked = <String, TrackedDeadline>{};
  final questions = OpenQuestions();
  final StudentEdits edits;

  /// Reads what a title given by the student is about.
  final Topic Function(String title) topicOf;

  /// Whether a text says that something moved to an earlier date.
  final bool Function(String text) saysEarlier;

  /// Whether a text tells the class to submit something.
  final bool Function(String text) saysSubmit;

  final links = ClauseLinks();

  /// The questions about which work was meant that the student answered.
  final answeredChoices = <AnsweredChoice>[];

  /// The answers that changed something, with the deadlines they were about.
  final answered = <StudentEdit, List<AnsweredAt>>{};

  /// How many clauses and edits came so far.
  var events = 0;

  DeadlineBook(
    this.edits, {
    required this.topicOf,
    required this.saysEarlier,
    required this.saysSubmit,
  });

  /// The deadlines so far, each with its [Deadline.reminderDates].
  List<Deadline> get deadlines {
    final possible = questions.possibleDates;
    return [
      for (final MapEntry(key: id, value: known) in tracked.entries)
        if (!known.isDismissed)
          known.deadline.copyWith(
            reminderDates: {known.deadline.due, ...?possible[id]}.toList()
              ..sort(),
          ),
    ];
  }

  /// The deadline that an edit naming [id] belongs to: the one with this id, or
  /// else the only one that this clause was about.
  TrackedDeadline? find(String id) => tracked[id] ?? tracked[links.only(id)];

  /// The deadline that the student sees as the one with [id]. A deadline that
  /// this clause only raised a question about is not, for it can be other work.
  TrackedDeadline? findJoined(String id) =>
      tracked[id] ?? tracked[links.joined(id)];

  /// Adds [said] to the history of [known] as having left it at [to].
  void record(
    TrackedDeadline known,
    Said said,
    DueDate? to,
    List<String> reasons,
  ) {
    links.add(said, known.deadline.id, isJoined: true);
    if (said.clause case Clause(
      type: MessageClass.newDeadline,
      date: final reading?,
    )) {
      _addAnnouncement(known, said, reading);
    }
    known.record(said.message, said.position, to, reasons);
  }

  void _addAnnouncement(TrackedDeadline known, Said said, DateReading reading) {
    final Clause(:topic, :text) = said.clause;
    known.announcements.add((
      clauseId: clauseIdOf(said),
      topic: topic,
      title: titleOf(topic, text),
      due: reading.due,
      alternative: reading.alternative,
      at: said.message.sentAt,
    ));
  }

  void addStep(
    TrackedDeadline known,
    Said said,
    ChangeKind kind,
    DueDate? date, {
    required bool applied,
  }) => known.steps.add((
    messageId: said.message.id,
    clauseId: clauseIdOf(said),
    kind: kind,
    date: date,
    due: applied && kind == ChangeKind.date ? date! : known.deadline.due,
    applied: applied,
  ));

  void create(Said said, DateReading reading) {
    final (:message, :clause, index: _, :position) = said;
    final id = clauseIdOf(said);
    final alternative = reading.alternative;
    tracked[id] = TrackedDeadline(
      Deadline(
        id: id,
        groupId: message.groupId,
        topic: clause.topic,
        title: titleOf(clause.topic, clause.text),
        due: reading.due,
        status: DeadlineStatus.open,
        ticked: false,
        flags: {
          if (alternative != null) DeadlineFlag.checkDate,
          if (message.deleted) DeadlineFlag.sourceDeleted,
        },
        reminderDates: [reading.due],
        history: [
          HistoryEntry(
            messageId: message.id,
            sender: message.sender,
            at: message.sentAt,
            from: null,
            to: reading.due,
            reasons: const [],
          ),
        ],
        messageIds: {message.id},
        revision: 0,
      ),
      position,
      datedBy: message.id,
    );
    links.add(said, id, isJoined: true);
    _addAnnouncement(tracked[id]!, said, reading);
    addStep(tracked[id]!, said, ChangeKind.date, reading.due, applied: true);
    // A day said of another task answers no question about this one.
    final answers = !clause.dayBorrowed;
    if (answers) settleDenials(clause.topic, reading.due);
    if (alternative == null) {
      if (answers) questions.settleNew(clause.topic, reading.due);
    } else {
      ask(
        said,
        QuestionKind.whichDate,
        [id],
        proposed: reading.due,
        alternative: alternative,
      );
    }
  }

  /// Work about [topic] was announced for [date], which ends any doubt whether
  /// it is cancelled. On a date that was never named for the cancelled one the
  /// number must be the same, or it can be other work.
  void settleDenials(Topic topic, DueDate date) {
    for (final MapEntry(key: id, value: known) in tracked.entries) {
      final deadline = known.deadline;
      if (deadline.status == DeadlineStatus.cancelled &&
          sameWork(topic, deadline.topic) &&
          (topic.number == deadline.topic.number ||
              agree(deadline.due, date) ||
              questions.offers(id, date))) {
        questions.settle(id, date);
      }
    }
  }

  /// [said] gives [date] for [known]: a repeat, a change, or a conflict with
  /// what someone else just said. [counted] when it was counted from the
  /// current date.
  void setDate(
    TrackedDeadline known,
    Said said,
    DueDate date,
    List<String> reasons, {
    bool counted = false,
  }) {
    if (leaveOut(known, said)) return;
    final (:message, :clause, index: _, position: _) = said;
    final before = known.deadline;
    final to = keepingTime(date, before.due);
    known.datedBy = message.id;
    if (keepsStudentsDate(known, said, to, reasons, counted: counted)) return;
    final others = known.disagreeing(message, to);
    // "Preponed to 14 Jan" is wrong about a deadline on 8 Jan.
    final isWrongWay = to.compareTo(before.due) > 0 && saysEarlier(clause.text);
    if (others.isNotEmpty &&
        !(isWrongWay &&
            known.beforeRecent(message).due.compareTo(before.due) > 0)) {
      return _conflict(known, said, to, others, reasons);
    }
    if (isWrongWay) {
      return keepDate(known, said, to, reasons, QuestionKind.whichDate);
    }
    // Whoever deletes a move to a later date may be taking it back.
    if (to.compareTo(before.due) > 0 &&
        (message.deleted || isLaterByUndo(known, said, to))) {
      return keepDate(known, said, to, reasons, QuestionKind.conflict);
    }
    if (clause.type == MessageClass.newDeadline) {
      settleDenials(before.topic, to);
    }

    final isChange = to != before.due || clause.type == MessageClass.change;
    record(known, said, to, reasons);
    addStep(known, said, ChangeKind.date, to, applied: to != before.due);
    if (!isChange) {
      known
        ..confirmDate(message)
        ..deadline = _without(known.deadline, DeadlineFlag.checkDate);
      return questions.confirm(before.id, to);
    }
    final stated = (message: message, before: before, date: to);
    known
      ..countChange(message)
      ..addStated(stated);
    if (to != before.due) {
      known.moveTo(stated);
    } else {
      known.confirmDate(message);
    }
    if (before.flags.contains(DeadlineFlag.postponedNoDate)) {
      addStep(known, said, ChangeKind.postponement, to, applied: true);
    }
    var after = _without(known.deadline, DeadlineFlag.postponedNoDate);
    // Two days after an unsure date is still unsure.
    final unsure = counted && before.flags.contains(DeadlineFlag.checkDate);
    if (!unsure) {
      after = _without(after, DeadlineFlag.checkDate);
      questions
        ..settle(before.id, to, counted: counted)
        ..settleNew(
          before.topic,
          to,
          isOther: (id) {
            final other = tracked[id]!.deadline;
            return id != before.id &&
                other.status == DeadlineStatus.open &&
                !isPastDue(other, message.sentAt);
          },
        );
    }
    known.deadline = after.copyWith(due: to);
  }

  /// Whether a question still offers a date for [known] before [date].
  bool hasEarlierAsked(TrackedDeadline known, DueDate date) =>
      questions.possibleDates[known.deadline.id]?.any(
        (d) => d.compareTo(date) < 0,
      ) ??
      false;

  /// Sets [date], unless that would settle a question about an earlier one.
  void setOrAsk(
    TrackedDeadline known,
    Said said,
    DueDate date,
    List<String> reasons,
  ) => hasEarlierAsked(known, date)
      ? askInstead(known, said, {date})
      : setDate(known, said, date, reasons);

  /// Gives [known] the time in [said], which names no day.
  void setTime(TrackedDeadline known, Said said, List<String> reasons) {
    final Deadline(topic: about, :due, :flags) = known.deadline;
    final next = nextTime(said);
    final date = DueDate(day: due.day, minuteOfDay: next.minuteOfDay);
    if (flags.contains(DeadlineFlag.postponedNoDate)) {
      return askInstead(known, said, {next, date});
    }
    // "Submit before 5 pm" may mean today, and must not move a time later.
    final isSure =
        said.clause.type != MessageClass.newDeadline ||
        date == due ||
        date.day == next.day ||
        ActionReader.isEvent(about.kind) && !saysSubmit(said.clause.text);
    final isEarlier = date.compareTo(due) < 0;
    if (isSure || isEarlier) setOrAsk(known, said, date, reasons);
    if (isSure) return;
    // One message raises one question.
    final id = clauseIdOf(said);
    final asked = questions.datesAskedBy(id, null);
    if (asked != null && asked.question.id == questionId(id)) {
      askDates(known, said, asked.question.kind, {...asked.dates, next});
    } else {
      askInstead(known, said, {next});
    }
  }

  /// Applies a change with a new date or a number of days, unless its date, or
  /// the one it counts from, is unsure.
  void move(TrackedDeadline known, Said said, List<String> reasons) {
    if (leaveOut(known, said)) return;
    final deadline = known.deadline;
    final reading = said.clause.date;
    final days = said.clause.extendByDays;
    if (reading != null) {
      final alternative = reading.alternative;
      if (alternative == null) {
        return setDate(known, said, reading.due, reasons);
      }
      known.countChange(said.message);
      askDates(known, said, QuestionKind.whichDate, {reading.due, alternative});
    } else if (days != null) {
      if (known.absorbRepeat(said.message, days)) {
        mention(known, said, reasons);
        addStep(known, said, ChangeKind.date, deadline.due, applied: false);
        return known.countChange(said.message);
      }
      final extended = addDays(deadline.due, days);
      final isEcho = known.isEcho(said.message, days);
      final DateTime(:year, :month, :day) = said.message.sentAt;
      // "Preponed by 2 days" cannot lead to a day that is over.
      final isOver =
          days < 0 && extended.day.isBefore(DateTime(year, month, day));
      // Counted from a date in doubt it decides nothing, whoever says it.
      for (final kind in datesInDoubt) {
        final open = questions.datesOf(deadline.id, kind);
        if (open == null) continue;
        mention(known, said, [...reasons, 'the date is still in doubt']);
        known.countChange(said.message);
        if (isEcho) {
          known.confirmDate(said.message);
        } else if (!isOver) {
          known.addStated((
            message: said.message,
            before: deadline,
            date: extended,
          ));
        }
        final given = isEcho ? deadline.due : extended;
        addStep(known, said, ChangeKind.date, given, applied: false);
        return askDates(known, said, kind, {...open, if (!isOver) extended});
      }
      if (isOver || days < 0 && hasEarlierAsked(known, extended)) {
        known.countChange(said.message);
        addStep(known, said, ChangeKind.date, extended, applied: false);
        return askInstead(known, said, {if (!isOver) extended});
      }
      if (!isEcho) {
        return setDate(known, said, extended, reasons, counted: true);
      }
      known
        ..countChange(said.message)
        ..confirmDate(said.message);
      addStep(known, said, ChangeKind.date, deadline.due, applied: false);
      askDates(known, said, QuestionKind.whichDate, {deadline.due, extended});
    }
  }

  /// Goes back to the date from before both messages and asks.
  void _conflict(
    TrackedDeadline known,
    Said said,
    DueDate date,
    List<StatedDate> others,
    List<String> reasons,
  ) {
    final before = known.beforeRecent(said.message);
    record(known, said, before.due, [
      ...reasons,
      'disagrees with another recent change',
    ]);
    known
      ..countChange(said.message)
      ..lastMove = null;
    known.deadline = known.deadline.copyWith(
      due: before.due,
      flags: {
        ...before.flags,
        if (known.deadline.flags.contains(DeadlineFlag.sourceDeleted))
          DeadlineFlag.sourceDeleted,
      },
    );
    addStep(known, said, ChangeKind.date, date, applied: false);
    known.addStated((
      message: said.message,
      before: known.deadline,
      date: date,
    ));
    askDates(known, said, QuestionKind.conflict, {
      date,
      for (final o in others) o.date,
    });
  }

  /// Announced with another date in the minute it was first announced. Nobody
  /// knows which came last, so the earlier date counts.
  void setEarlier(TrackedDeadline known, Said said, DueDate date) {
    if (leaveOut(known, said)) return;
    final (:message, :clause, index: _, position: _) = said;
    final due = known.deadline.due;
    final dates = [due, keepingTime(date, due)]..sort();
    if (dates.first != due) {
      record(known, said, dates.first, announcedAgain);
      addStep(known, said, ChangeKind.date, dates.first, applied: true);
      known
        ..countChange(message)
        ..datedBy = message.id;
      known.deadline = known.deadline.copyWith(due: dates.first);
    }
    // Without a number or subject the later one can be other work.
    if (clause.topic.number == null || !namesSubject(clause.topic)) {
      ask(said, QuestionKind.newOrChange, [
        known.deadline.id,
      ], proposed: dates.last);
    } else {
      askDates(known, said, QuestionKind.whichDate, {...dates});
    }
  }

  void cancel(TrackedDeadline known, Said said, List<String> reasons) {
    if (leaveOut(known, said)) return;
    if (isCancelledByUndo(known, said)) return mention(known, said, reasons);
    if (known.answered case final answered?
        when answered.reopened &&
            !said.message.sentAt.isAfter(answered.until)) {
      return mention(known, said, reasons);
    }
    if (known.hasOwnDate) {
      mention(known, said, [...reasons, 'your own date stays']);
      known.countChange(said.message);
      return askDates(known, said, QuestionKind.ownDateChanged, const {});
    }
    record(known, said, null, reasons);
    addStep(known, said, ChangeKind.cancellation, null, applied: true);
    known
      ..countChange(said.message)
      ..forgetStated();
    known.deadline = known.deadline.copyWith(status: DeadlineStatus.cancelled);
    questions.settleCancelled(known.deadline.id);
    // Whoever deletes "quiz cancelled" may be taking it back.
    if (said.message.deleted) {
      askDates(known, said, QuestionKind.conflict, {known.deadline.due});
    }
  }

  /// [known] is cancelled already, and [said] says so again.
  void cancelAgain(TrackedDeadline known, Said said) {
    if (leaveOut(known, said)) return;
    record(known, said, null, const ['cancelled again']);
    addStep(known, said, ChangeKind.cancellation, null, applied: false);
  }

  void postpone(TrackedDeadline known, Said said, List<String> reasons) {
    if (leaveOut(known, said)) return;
    mention(known, said, reasons);
    addStep(
      known,
      said,
      ChangeKind.postponement,
      null,
      applied: !known.deadline.flags.contains(DeadlineFlag.postponedNoDate),
    );
    known
      ..countChange(said.message)
      ..forgetStated();
    known.deadline = known.deadline.copyWith(
      flags: {...known.deadline.flags, DeadlineFlag.postponedNoDate},
    );
  }

  /// Adds to the history without changing anything.
  void mention(TrackedDeadline known, Said said, List<String> reasons) {
    if (leaveOut(known, said)) return;
    record(known, said, known.deadline.due, reasons);
  }

  /// Gives [known] the number that came with a later announcement.
  void addNumber(TrackedDeadline known, Said said, int number) {
    if (isUndone(known, said)) return;
    final deadline = known.deadline;
    final topic = withNumber(deadline.topic, number);
    known.deadline = deadline.copyWith(
      topic: topic,
      title: titleOf(topic, deadline.title),
    );
  }

  /// Asks whether [known] has one of [dates] instead of its own date. One that
  /// the student gave stays, and is not in question.
  void askInstead(TrackedDeadline known, Said said, Set<DueDate> dates) {
    final due = known.deadline.due;
    final others = {...dates}..remove(due);
    if (known.hasOwnDate && others.isNotEmpty) {
      return askDates(known, said, QuestionKind.ownDateChanged, others);
    }
    askDates(known, said, QuestionKind.whichDate, {due, ...others});
  }

  /// Asks which of [dates] is right for [known]. A deadline has one such
  /// question of each [kind], with every date still standing.
  void askDates(
    TrackedDeadline known,
    Said said,
    QuestionKind kind,
    Set<DueDate> dates,
  ) {
    if (known.isDismissed || isUndone(known, said)) return;
    // The student said that it is other work, and it becomes that.
    if (said.clause.type == MessageClass.newDeadline &&
        edits.isAnsweredNew(clauseIdOf(said))) {
      return;
    }
    links.add(said, known.deadline.id, isJoined: false);
    if (isAnswered(known, said, dates)) return;
    final id = known.deadline.id;
    final open = questions.datesOf(id, kind);
    final standing = {
      for (final date in open ?? const <DueDate>{})
        if (!known.isWithdrawn(said.message, date)) date,
    };
    final all = {...standing, ...dates};
    if (open != null && all.length == open.length && open.containsAll(all)) {
      return;
    }
    final sorted = all.toList()..sort();
    questions.replace(
      _question(
        said,
        kind,
        [id],
        proposed: sorted.firstOrNull,
        alternative: sorted.length > 1 ? sorted.last : null,
      ),
      said.message,
      said.clause,
      all,
    );
  }

  void askAbout(
    Said said,
    QuestionKind kind,
    List<TrackedDeadline> about,
    DateReading reading,
  ) => ask(
    said,
    kind,
    [for (final t in about) t.deadline.id],
    proposed: reading.due,
    alternative: reading.alternative,
  );

  void ask(
    Said said,
    QuestionKind kind,
    List<String> deadlineIds, {
    DueDate? proposed,
    DueDate? alternative,
    String? subjectWord,
  }) {
    final ids = [
      for (final id in deadlineIds)
        if (tracked[id] case final known?
            when !known.isDismissed && !isUndone(known, said))
          id,
    ];
    if (ids.isEmpty && deadlineIds.isNotEmpty && !mayBeNew.contains(kind)) {
      return;
    }
    questions.add(
      _question(
        said,
        kind,
        ids,
        proposed: proposed,
        alternative: alternative,
        subjectWord: subjectWord,
      ),
      said.message,
      said.clause,
    );
  }
}

/// The first day on which the time in [said] is still ahead, with that time.
DueDate nextTime(Said said) {
  final today = said.clause.date!.due;
  final isOver = today.minuteOfDay! <= minuteSent(said.message.sentAt);
  return isOver ? addDays(today, 1) : today;
}

const announcedAgain = ['same subject, kind and number as announced'];

Question _question(
  Said said,
  QuestionKind kind,
  List<String> deadlineIds, {
  DueDate? proposed,
  DueDate? alternative,
  String? subjectWord,
}) => Question(
  id: questionId(clauseIdOf(said)),
  kind: kind,
  messageId: said.message.id,
  deadlineIds: deadlineIds,
  proposed: proposed,
  alternative: alternative,
  subjectWord: subjectWord,
  canBeNew: said.clause.date != null && proposed != null,
);

Deadline _without(Deadline deadline, DeadlineFlag flag) =>
    deadline.copyWith(flags: {...deadline.flags}..remove(flag));
