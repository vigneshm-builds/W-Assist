/// The rules for what each message does to the deadlines of its group.
library;

import 'announcement.dart';
import 'clause.dart';
import 'date_reader.dart';
import 'matcher.dart';
import 'model.dart';
import 'open_questions.dart';
import 'tracked_deadline.dart';

/// One clause at its place in the chat.
typedef _Said = ({ChatMessage message, Clause clause, int index, int position});

/// Replays one group. Feed it the messages in order; the results can be read
/// between any two of them.
class GroupReplay {
  /// By deadline id, in the order they were announced.
  final _tracked = <String, TrackedDeadline>{};
  final _questions = OpenQuestions();
  var _position = 0;

  /// The deadlines so far, each with its [Deadline.reminderDates].
  List<Deadline> get deadlines {
    final possible = _questions.possibleDates;
    return [
      for (final MapEntry(key: id, value: tracked) in _tracked.entries)
        tracked.deadline.copyWith(
          reminderDates: {tracked.deadline.due, ...?possible[id]}.toList()
            ..sort(),
        ),
    ];
  }

  Iterable<AskedQuestion> get questions => _questions.all;

  void read(ChatMessage message, List<Clause> clauses) {
    _position++;
    for (final (index, clause) in clauses.indexed) {
      final said = (
        message: message,
        clause: clause,
        index: index,
        position: _position,
      );
      switch (clause.type) {
        case MessageClass.newDeadline:
          _announce(said);
        case MessageClass.change ||
            MessageClass.cancellation ||
            MessageClass.postponedNoDate:
          _change(said);
        case MessageClass.confirmation:
          if (_match(said) case Winner(:final candidate)) {
            _mention(_trackedOf(candidate), said, candidate.reasons);
          }
        case MessageClass.question ||
            MessageClass.hearsay ||
            MessageClass.unrelated:
          break;
      }
    }
  }

  void _announce(_Said said) {
    final reading = said.clause.date;
    if (reading == null) return;
    final topic = said.clause.topic;
    final fits = [
      for (final t in _tracked.values)
        if (fitsAnnouncement(topic, t.deadline.topic) &&
            t.deadline.status == DeadlineStatus.open &&
            !isPastDue(t.deadline, said.message.sentAt))
          t,
    ];

    final repeated = fits.where((t) => _reads(reading, t.deadline.due));
    if (repeated.isNotEmpty) {
      for (final tracked in repeated.toList()) {
        _repeat(tracked, said, reading);
      }
      return;
    }
    // "Submit by Friday" can be about anything.
    final namesNothing = !namesSubject(topic) && topic.kind == null;
    if (fits.isEmpty || namesNothing) return _create(said, reading);
    if (fits.length > 1) {
      return _askAbout(said, QuestionKind.whichDeadline, fits, reading);
    }

    final tracked = fits.single;
    final deadline = tracked.deadline;
    final maybeAnother =
        topic.number == null &&
        reading.due.compareTo(deadline.due) > 0 &&
        !deadline.flags.contains(DeadlineFlag.postponedNoDate);
    // A list with two dates for the same work.
    final sameList = deadline.history.last.messageId == said.message.id;
    // With no subject the work may be another subject's.
    if (maybeAnother || sameList || !namesSubject(topic)) {
      _askAbout(said, QuestionKind.newOrChange, fits, reading);
    } else if (reading.alternative != null) {
      _askAbout(said, QuestionKind.whichDate, fits, reading);
    } else {
      _setDate(tracked, said, reading.due, _announcedAgain);
    }
  }

  /// An announcement with the date [tracked] already has.
  void _repeat(TrackedDeadline tracked, _Said said, DateReading reading) {
    final alternative = reading.alternative;
    if (alternative == null) {
      return _setDate(tracked, said, reading.due, _announcedAgain);
    }
    _mention(tracked, said, _announcedAgain);
    // "OS record due Friday", said on the Friday it is due, may be next week's.
    final deadline = tracked.deadline;
    if (said.clause.topic.number == null &&
        alternative.compareTo(deadline.due) > 0 &&
        !_questions.offers(deadline.id, alternative)) {
      _ask(said, QuestionKind.newOrChange, [
        deadline.id,
      ], proposed: alternative);
    }
  }

  void _create(_Said said, DateReading reading) {
    final (:message, :clause, :index, :position) = said;
    final id = '${message.id}#$index';
    final alternative = reading.alternative;
    _tracked[id] = TrackedDeadline(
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
    );
    if (alternative != null) {
      _ask(
        said,
        QuestionKind.whichDate,
        [id],
        proposed: reading.due,
        alternative: alternative,
      );
    }
  }

  void _change(_Said said) {
    if (_repeatsCancellation(said)) return;
    final reading = said.clause.date;
    switch (_match(said)) {
      case Winner(:final candidate):
        final tracked = _trackedOf(candidate);
        if (_mayRepeatCancellation(said)) return _askWhich(said, [tracked]);
        switch (said.clause.type) {
          case MessageClass.cancellation:
            _cancel(tracked, said, candidate.reasons);
          case MessageClass.postponedNoDate:
            _postpone(tracked, said, candidate.reasons);
          default:
            _move(tracked, said, candidate.reasons);
        }
      case Ask(:final candidates):
        _askWhich(said, [for (final c in candidates) _trackedOf(c)]);
      case NoMatch():
        if (reading == null) return;
        _askAbout(said, QuestionKind.newOrChange, const [], reading);
    }
  }

  /// A cancelled deadline can no longer be matched, so a second "quiz
  /// cancelled" would ask about the subject's other work.
  bool _repeatsCancellation(_Said said) {
    if (said.clause.type != MessageClass.cancellation) return false;
    bool fits(TrackedDeadline t, DeadlineStatus status) =>
        t.deadline.status == status &&
        fitsAnnouncement(said.clause.topic, t.deadline.topic) &&
        !isPastDue(t.deadline, said.message.sentAt);
    return namesSubject(said.clause.topic) &&
        said.clause.topic.kind != null &&
        _tracked.values.any((t) => fits(t, DeadlineStatus.cancelled)) &&
        !_tracked.values.any((t) => fits(t, DeadlineStatus.open));
  }

  /// "Quiz cancelled" may be news of a quiz that is cancelled already, not of
  /// the one still open.
  bool _mayRepeatCancellation(_Said said) =>
      said.clause.type == MessageClass.cancellation &&
      _tracked.values.any(
        (t) =>
            t.deadline.status == DeadlineStatus.cancelled &&
            couldName(said.clause.topic, t.deadline.topic) &&
            !isPastDue(t.deadline, said.message.sentAt),
      );

  void _askWhich(_Said said, List<TrackedDeadline> candidates) {
    final word = said.clause.topic.unknownSubject;
    final late =
        candidates.isNotEmpty &&
        isPastDue(candidates.first.deadline, said.message.sentAt);
    final kind = late
        ? QuestionKind.lateExtension
        : word != null
        ? QuestionKind.unknownSubject
        : QuestionKind.whichDeadline;

    // "Extended by 2 days" gives a date only if all candidates agree on it.
    final days = said.clause.extendByDays;
    final extended = {
      if (days != null)
        for (final c in candidates) addDays(c.deadline.due, days),
    };
    final reading = said.clause.date;
    _ask(
      said,
      kind,
      [for (final c in candidates) c.deadline.id],
      proposed: reading?.due ?? (extended.length == 1 ? extended.single : null),
      alternative: reading?.alternative,
      subjectWord: word,
    );
  }

  /// Applies a change, unless its date is unsure.
  void _move(TrackedDeadline tracked, _Said said, List<String> reasons) {
    final deadline = tracked.deadline;
    final reading = said.clause.date;
    final days = said.clause.extendByDays;
    if (reading != null) {
      if (reading.alternative == null) {
        return _setDate(tracked, said, reading.due, reasons);
      }
      tracked.countChange(said.message);
      _askAbout(said, QuestionKind.whichDate, [tracked], reading);
    } else if (days != null) {
      final extended = addDays(deadline.due, days);
      final from = tracked.movedFrom;
      if (from == null || addDays(from, days).day != deadline.due.day) {
        return _setDate(tracked, said, extended, reasons, counted: true);
      }
      // The last move was already this many days: most likely the same news,
      // passed on by someone.
      tracked.countChange(said.message);
      _ask(
        said,
        QuestionKind.whichDate,
        [deadline.id],
        proposed: deadline.due,
        alternative: extended,
      );
    }
  }

  /// [said] gives [date] for [tracked]: a repeat, a change, or a conflict with
  /// what someone else just said. [counted] when it was counted from the
  /// current date.
  void _setDate(
    TrackedDeadline tracked,
    _Said said,
    DueDate date,
    List<String> reasons, {
    bool counted = false,
  }) {
    final (:message, :clause, index: _, :position) = said;
    final before = tracked.deadline;
    final to = keepingTime(date, before.due);
    final others = tracked.disagreeing(message, to);
    if (others.isNotEmpty) {
      return _conflict(tracked, said, to, others, reasons);
    }

    final isChange = to != before.due || clause.type == MessageClass.change;
    tracked.record(message, position, to, reasons);
    if (!isChange) {
      tracked.deadline = _without(tracked.deadline, DeadlineFlag.checkDate);
      return _questions.confirm(before.id, to);
    }
    tracked
      ..countChange(message)
      ..addStated((message: message, before: before, date: to));
    if (to != before.due) tracked.movedFrom = before.due;
    var after = _without(tracked.deadline, DeadlineFlag.postponedNoDate);
    // Two days after an unsure date is still unsure.
    final unsure = counted && before.flags.contains(DeadlineFlag.checkDate);
    if (!unsure) {
      after = _without(after, DeadlineFlag.checkDate);
      _questions.settle(before.id, to);
    }
    tracked.deadline = after.copyWith(due: to);
  }

  /// Goes back to the date from before both messages and asks.
  void _conflict(
    TrackedDeadline tracked,
    _Said said,
    DueDate date,
    List<StatedDate> others,
    List<String> reasons,
  ) {
    final (:message, clause: _, index: _, :position) = said;
    final before = tracked.beforeRecent(message);
    tracked
      ..record(message, position, before.due, [
        ...reasons,
        'disagrees with another recent change',
      ])
      ..countChange(message)
      ..movedFrom = null;
    tracked.deadline = tracked.deadline.copyWith(
      due: before.due,
      flags: {
        ...before.flags,
        if (tracked.deadline.flags.contains(DeadlineFlag.sourceDeleted))
          DeadlineFlag.sourceDeleted,
      },
    );
    tracked.addStated((message: message, before: tracked.deadline, date: date));

    final id = before.id;
    if (_questions.offers(id, date, kind: QuestionKind.conflict)) return;
    final dates = [date, others.last.date]..sort();
    _ask(
      said,
      QuestionKind.conflict,
      [id],
      proposed: dates.first,
      alternative: dates.last,
    );
  }

  void _cancel(TrackedDeadline tracked, _Said said, List<String> reasons) {
    tracked
      ..record(said.message, said.position, null, reasons)
      ..countChange(said.message)
      ..forgetStated();
    tracked.deadline = tracked.deadline.copyWith(
      status: DeadlineStatus.cancelled,
    );
    _questions.settle(tracked.deadline.id, null);
  }

  void _postpone(TrackedDeadline tracked, _Said said, List<String> reasons) {
    _mention(tracked, said, reasons);
    tracked
      ..countChange(said.message)
      ..forgetStated();
    tracked.deadline = tracked.deadline.copyWith(
      flags: {...tracked.deadline.flags, DeadlineFlag.postponedNoDate},
    );
  }

  void _mention(TrackedDeadline tracked, _Said said, List<String> reasons) =>
      tracked.record(
        said.message,
        said.position,
        tracked.deadline.due,
        reasons,
      );

  void _askAbout(
    _Said said,
    QuestionKind kind,
    List<TrackedDeadline> about,
    DateReading reading,
  ) => _ask(
    said,
    kind,
    [for (final t in about) t.deadline.id],
    proposed: reading.due,
    alternative: reading.alternative,
  );

  void _ask(
    _Said said,
    QuestionKind kind,
    List<String> deadlineIds, {
    DueDate? proposed,
    DueDate? alternative,
    String? subjectWord,
  }) => _questions.add(
    Question(
      id: '${said.message.id}#${said.index}?',
      kind: kind,
      messageId: said.message.id,
      deadlineIds: deadlineIds,
      proposed: proposed,
      alternative: alternative,
      subjectWord: subjectWord,
    ),
    said.message,
    said.clause.topic,
  );

  MatchOutcome _match(_Said said) => matchChange(said.clause, said.message, [
    for (final t in _tracked.values)
      if (!isLongPast(t.deadline, said.message.sentAt)) t.deadline,
  ], messagesSince: (d) => said.position - _tracked[d.id]!.mentionedAt);

  TrackedDeadline _trackedOf(Candidate candidate) =>
      _tracked[candidate.deadline.id]!;
}

const _announcedAgain = ['same subject, kind and number as announced'];

/// Whether [due] is one of the dates [reading] may mean.
bool _reads(DateReading reading, DueDate due) => [
  reading.due,
  ?reading.alternative,
].any((date) => keepingTime(date, due) == due);

Deadline _without(Deadline deadline, DeadlineFlag flag) =>
    deadline.copyWith(flags: {...deadline.flags}..remove(flag));
