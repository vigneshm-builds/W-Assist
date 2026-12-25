/// What can happen to the deadlines of a group, and the questions about them.
library;

import 'announcement.dart';
import 'clause.dart';
import 'date_reader.dart';
import 'matcher.dart';
import 'model.dart';
import 'open_questions.dart';
import 'student_edits.dart';
import 'tracked_deadline.dart';

/// One clause at its place in the chat.
typedef Said = ({ChatMessage message, Clause clause, int index, int position});

/// A question the student answered, and the deadline that came of it.
typedef AnsweredChoice = ({
  Said said,
  Question question,
  DateTime until,
  TrackedDeadline? chosen,
});

String clauseIdOf(Said said) => '${said.message.id}#${said.index}';

/// The deadlines and open questions of one group. It carries out what
/// `GroupReplay` decides, and keeps dates, history and questions in step.
class DeadlineBook {
  /// By deadline id, in the order they were announced.
  final tracked = <String, TrackedDeadline>{};
  final questions = OpenQuestions();
  final StudentEdits edits;

  /// Reads what a title given by the student is about.
  final Topic Function(String title) topicOf;

  /// The ids of the deadlines that each clause was about.
  final _aboutClause = <String, Set<String>>{};

  /// The questions about which work was meant that the student answered.
  final answeredChoices = <AnsweredChoice>[];

  /// How many clauses each message has.
  final _clauseCounts = <String, int>{};

  DeadlineBook(this.edits, {required this.topicOf});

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

  void open(ChatMessage message, int clauses) =>
      _clauseCounts[message.id] = clauses;

  /// The deadline that an edit naming [id] belongs to: the one with this id, or
  /// else the only one that this clause was about.
  TrackedDeadline? find(String id) {
    if (tracked[id] case final known?) return known;
    var about = _aboutClause[id];
    final at = id.lastIndexOf('#');
    if (about == null && at >= 0) {
      final messageId = id.substring(0, at);
      final index = int.tryParse(id.substring(at + 1));
      final count = _clauseCounts[messageId];
      // An edited message can have fewer clauses than it had.
      if (index != null && count != null && index >= count) {
        about = {
          for (var i = 0; i < count; i++) ...?_aboutClause['$messageId#$i'],
        };
      }
    }
    return about?.length == 1 ? tracked[about!.single] : null;
  }

  /// How many links between clauses and deadlines there are.
  int get links =>
      _aboutClause.values.fold(0, (sum, about) => sum + about.length);

  void _link(TrackedDeadline known, Said said) => _aboutClause
      .putIfAbsent(clauseIdOf(said), () => {})
      .add(known.deadline.id);

  /// The clauses of the message with id [inMessage] that were about the
  /// deadline with id [deadlineId].
  Set<String> clausesAbout(String deadlineId, {required String inMessage}) => {
    for (var i = 0; i < (_clauseCounts[inMessage] ?? 0); i++)
      if (_aboutClause['$inMessage#$i']?.contains(deadlineId) ?? false)
        '$inMessage#$i',
  };

  bool isOnlyAbout(String clauseId, String deadlineId) =>
      _aboutClause[clauseId]?.length == 1 &&
      _aboutClause[clauseId]!.single == deadlineId;

  /// Adds [said] to the history of [known] as having left it at [to].
  void record(
    TrackedDeadline known,
    Said said,
    DueDate? to,
    List<String> reasons,
  ) {
    _link(known, said);
    known.record(said.message, said.position, to, reasons);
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
    applied: applied,
  ));

  /// Whether the student undid what [said] does to [known].
  bool isUndone(TrackedDeadline known, Said said) => edits.undone.any(
    (u) =>
        (u.edit.messageId == said.message.id ||
            u.clauseIds.contains(clauseIdOf(said))) &&
        identical(find(u.deadlineId), known),
  );

  /// As [isUndone], and shows it in the history.
  bool _leaveOut(TrackedDeadline known, Said said) {
    if (!isUndone(known, said)) return false;
    final mentionedAt = known.mentionedAt;
    record(known, said, known.deadline.due, const ['undone by you']);
    known.mentionedAt = mentionedAt;
    return true;
  }

  /// Whether [said] is about nothing but a change that the student undid.
  bool leaveOutClause(Said said) {
    for (final u in edits.undone) {
      if (!u.onlyAboutIt.contains(clauseIdOf(said))) continue;
      final known = find(u.deadlineId);
      if (known != null) return _leaveOut(known, said);
    }
    return false;
  }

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
    _link(tracked[id]!, said);
    addStep(tracked[id]!, said, ChangeKind.date, reading.due, applied: true);
    settleDenials(clause.topic, reading.due);
    if (alternative == null) {
      questions.settleNew(clause.topic, reading.due);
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

  /// Adds a deadline as the student wrote it, unless its id is taken.
  void addByHand(AddByHand edit, int position) {
    final AddByHand(:id, :due) = edit;
    if (tracked.containsKey(id)) return;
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
    if (!namesSubject(topic) && topic.kind == null) return;
    settleDenials(topic, due);
    questions.settleNew(topic, due);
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
    if (_leaveOut(known, said)) return;
    final (:message, :clause, index: _, position: _) = said;
    final before = known.deadline;
    final to = keepingTime(date, before.due);
    known.datedBy = message.id;
    if (_keepsStudentsDate(known, said, to, reasons, counted: counted)) return;
    final others = known.disagreeing(message, to);
    if (others.isNotEmpty) return _conflict(known, said, to, others, reasons);
    if (to.compareTo(before.due) > 0 && _wasDisputed(known, said)) {
      return _keepDate(known, said, to, reasons, QuestionKind.conflict);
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
        ..settle(before.id, to)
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

  /// Applies a change with a new date or a number of days, unless its date is
  /// unsure.
  void move(TrackedDeadline known, Said said, List<String> reasons) {
    if (_leaveOut(known, said)) return;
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
      // Already in doubt, so one more copy does not decide it.
      final isAsked =
          known.lastMove != null &&
          known.lastMove!.message.sender != said.message.sender &&
          questions.offers(
            deadline.id,
            extended,
            kinds: const {QuestionKind.whichDate},
          );
      if (!isAsked && !known.isEcho(said.message, days)) {
        return setDate(known, said, extended, reasons, counted: true);
      }
      known
        ..countChange(said.message)
        ..confirmDate(said.message);
      addStep(known, said, ChangeKind.date, deadline.due, applied: false);
      askDates(known, said, QuestionKind.whichDate, {deadline.due, extended});
    }
  }

  /// Whether the student's own date, or answer, stands against [date]. If that
  /// is news to the student, it becomes a question.
  bool _keepsStudentsDate(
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
          answered.dates.any((d) => agree(d, date))) {
        mention(known, said, reasons);
        return true;
      }
      if (!sentAt.isAfter(answered.until.add(conflictWindow))) {
        _keepDate(known, said, date, reasons, QuestionKind.ownDateChanged);
        return true;
      }
    }
    if (!known.hasOwnDate) return false;
    _keepDate(known, said, date, reasons, QuestionKind.ownDateChanged);
    return true;
  }

  /// Whether the date in [said] was in a conflict that ended only because the
  /// student undid the other side.
  bool _wasDisputed(TrackedDeadline known, Said said) => edits.undone.any(
    (u) =>
        u.disputed.contains(clauseIdOf(said)) &&
        identical(find(u.deadlineId), known),
  );

  /// Leaves [known] as it is and asks about [date].
  void _keepDate(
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
      kind == QuestionKind.conflict
          ? 'disagrees with a change you undid'
          : 'your own date stays',
    ]);
    addStep(known, said, ChangeKind.date, date, applied: false);
    known
      ..countChange(said.message)
      ..addStated((message: said.message, before: known.deadline, date: date));
    askDates(known, said, kind, {
      if (kind == QuestionKind.conflict) due,
      date,
      for (final o in others)
        if (!agree(o.date, due)) o.date,
    });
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
    addStep(known, said, ChangeKind.date, date, applied: false);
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
    if (_leaveOut(known, said)) return;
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
    if (_leaveOut(known, said)) return;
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
  }

  /// [known] is cancelled already, and [said] says so again.
  void cancelAgain(TrackedDeadline known, Said said) {
    if (_leaveOut(known, said)) return;
    record(known, said, null, const ['cancelled again']);
    addStep(known, said, ChangeKind.cancellation, null, applied: false);
  }

  void postpone(TrackedDeadline known, Said said, List<String> reasons) {
    if (_leaveOut(known, said)) return;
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
    if (_leaveOut(known, said)) return;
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

  /// Asks which of [dates] is right for [known]. A deadline has one such
  /// question of each [kind], with every date still standing.
  void askDates(
    TrackedDeadline known,
    Said said,
    QuestionKind kind,
    Set<DueDate> dates,
  ) {
    if (known.isDismissed || isUndone(known, said)) return;
    _link(known, said);
    if (_isAnswered(known, said, dates)) return;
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

  /// Whether the student chose between these [dates] after seeing [said].
  bool _isAnswered(TrackedDeadline known, Said said, Set<DueDate> dates) {
    final answered = known.answered;
    return answered != null &&
        !said.message.sentAt.isAfter(answered.until) &&
        dates.every(
          (date) =>
              agree(date, known.deadline.due) ||
              answered.dates.any((d) => agree(d, date)),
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
);

Deadline _without(Deadline deadline, DeadlineFlag flag) =>
    deadline.copyWith(flags: {...deadline.flags}..remove(flag));
