/// What can happen to the deadlines of a group, and the questions about them.
library;

import 'announcement.dart';
import 'clause.dart';
import 'date_reader.dart';
import 'matcher.dart';
import 'model.dart';
import 'open_questions.dart';
import 'tracked_deadline.dart';

/// One clause at its place in the chat.
typedef Said = ({ChatMessage message, Clause clause, int index, int position});

/// The deadlines and open questions of one group. It carries out what
/// `GroupReplay` decides, and keeps dates, history and questions in step.
class DeadlineBook {
  /// By deadline id, in the order they were announced.
  final tracked = <String, TrackedDeadline>{};
  final questions = OpenQuestions();

  /// The deadlines so far, each with its [Deadline.reminderDates].
  List<Deadline> get deadlines {
    final possible = questions.possibleDates;
    return [
      for (final MapEntry(key: id, value: known) in tracked.entries)
        known.deadline.copyWith(
          reminderDates: {known.deadline.due, ...?possible[id]}.toList()
            ..sort(),
        ),
    ];
  }

  void create(Said said, DateReading reading) {
    final (:message, :clause, :index, :position) = said;
    final id = '${message.id}#$index';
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
    final (:message, :clause, index: _, :position) = said;
    final before = known.deadline;
    final to = keepingTime(date, before.due);
    known.datedBy = message.id;
    final others = known.disagreeing(message, to);
    if (others.isNotEmpty) return _conflict(known, said, to, others, reasons);
    if (clause.type == MessageClass.newDeadline) {
      settleDenials(before.topic, to);
    }

    final isChange = to != before.due || clause.type == MessageClass.change;
    known.record(message, position, to, reasons);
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

  /// Goes back to the date from before both messages and asks.
  void _conflict(
    TrackedDeadline known,
    Said said,
    DueDate date,
    List<StatedDate> others,
    List<String> reasons,
  ) {
    final before = known.beforeRecent(said.message);
    known
      ..record(said.message, said.position, before.due, [
        ...reasons,
        'disagrees with another recent change',
      ])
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
    final (:message, :clause, index: _, :position) = said;
    final due = known.deadline.due;
    final dates = [due, keepingTime(date, due)]..sort();
    if (dates.first != due) {
      known
        ..record(message, position, dates.first, announcedAgain)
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
    known
      ..record(said.message, said.position, null, reasons)
      ..countChange(said.message)
      ..forgetStated();
    known.deadline = known.deadline.copyWith(status: DeadlineStatus.cancelled);
    questions.settleCancelled(known.deadline.id);
  }

  /// [known] is cancelled already, and [said] says so again.
  void cancelAgain(TrackedDeadline known, Said said) => known.record(
    said.message,
    said.position,
    null,
    const ['cancelled again'],
  );

  void postpone(TrackedDeadline known, Said said, List<String> reasons) {
    mention(known, said, reasons);
    known
      ..countChange(said.message)
      ..forgetStated();
    known.deadline = known.deadline.copyWith(
      flags: {...known.deadline.flags, DeadlineFlag.postponedNoDate},
    );
  }

  /// Adds to the history without changing anything.
  void mention(TrackedDeadline known, Said said, List<String> reasons) =>
      known.record(said.message, said.position, known.deadline.due, reasons);

  /// Gives [known] the number that came with a later announcement.
  void addNumber(TrackedDeadline known, int number) {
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
  }) => questions.add(
    _question(
      said,
      kind,
      deadlineIds,
      proposed: proposed,
      alternative: alternative,
      subjectWord: subjectWord,
    ),
    said.message,
    said.clause,
  );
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
  id: '${said.message.id}#${said.index}?',
  kind: kind,
  messageId: said.message.id,
  deadlineIds: deadlineIds,
  proposed: proposed,
  alternative: alternative,
  subjectWord: subjectWord,
);

Deadline _without(Deadline deadline, DeadlineFlag flag) =>
    deadline.copyWith(flags: {...deadline.flags}..remove(flag));
