/// Decides what each message means for the deadlines of its group.
library;

import 'announcement.dart';
import 'clause.dart';
import 'date_reader.dart';
import 'deadline_book.dart';
import 'matcher.dart';
import 'model.dart';
import 'open_questions.dart';
import 'tracked_deadline.dart';

/// Replays one group. Feed it the messages in order; the results can be read
/// between any two of them.
class GroupReplay {
  final _book = DeadlineBook();
  var _position = 0;

  List<Deadline> get deadlines => _book.deadlines;

  Iterable<AskedQuestion> get questions => _book.questions.all;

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
          _confirm(said);
        case MessageClass.question ||
            MessageClass.hearsay ||
            MessageClass.unrelated:
          break;
      }
    }
  }

  void _announce(Said said) {
    final reading = said.clause.date;
    if (reading == null) return;
    final topic = said.clause.topic;
    final fits = _current(said, (d) => fitsAnnouncement(topic, d.topic));

    var repeated = fits.where((t) => _reads(reading, t.deadline.due)).toList();
    if (fits.isEmpty) repeated = _lessNamed(said, reading);
    if (repeated.isNotEmpty) return _repeat(repeated, said, reading);
    // "Submit by Friday" can be about anything.
    final namesNothing = !namesSubject(topic) && topic.kind == null;
    if (fits.isEmpty || namesNothing) return _book.create(said, reading);
    if (fits.length > 1) {
      return _book.askAbout(said, QuestionKind.whichDeadline, fits, reading);
    }
    _redate(fits.single, said, reading);
  }

  /// The deadline that [said] repeats although one of them names less: "DBMS
  /// assignment 2" after "DBMS assignment", or "assignment 2" without the
  /// subject. Only the same date makes them one.
  List<TrackedDeadline> _lessNamed(Said said, DateReading reading) {
    final topic = said.clause.topic;
    if (topic.kind == null && topic.number == null) return const [];
    bool sameDate(TrackedDeadline t) => _reads(reading, t.deadline.due);

    final unnumbered = _current(said, (d) => sameWork(topic, d.topic));
    final same = unnumbered.where(sameDate).take(1).toList();
    if (same.isNotEmpty || namesSubject(topic)) return same;

    final possible = _current(
      said,
      (d) =>
          couldName(topic, d.topic) ||
          (d.topic.number == null &&
              couldName(withNumber(topic, null), d.topic)),
    );
    return possible.length == 1 && sameDate(possible.single)
        ? possible
        : const [];
  }

  /// An announcement with the date that all of [repeated] already have.
  void _repeat(List<TrackedDeadline> repeated, Said said, DateReading reading) {
    final number = said.clause.topic.number;
    final first = repeated.first;
    if (number != null && first.deadline.topic.number == null) {
      _book.addNumber(first, number);
    }
    final alternative = reading.alternative;
    if (alternative == null && repeated.length == 1) {
      return _book.setDate(first, said, reading.due, announcedAgain);
    }
    for (final known in repeated) {
      // One statement raises one question, so a dispute stays as it is.
      if (alternative == null &&
          known.disagreeing(said.message, reading.due).isEmpty) {
        _book.setDate(known, said, reading.due, announcedAgain);
      } else {
        _book.mention(known, said, announcedAgain);
      }
    }
    // "OS record due Friday", said on the Friday it is due, may be next week's.
    if (alternative == null || number != null) return;
    final ids = [
      for (final Deadline(:id, :due) in repeated.map((t) => t.deadline))
        if (alternative.compareTo(due) > 0 &&
            !_book.questions.offers(id, alternative))
          id,
    ];
    if (ids.isNotEmpty) {
      _book.ask(said, QuestionKind.newOrChange, ids, proposed: alternative);
    }
  }

  /// An announcement with another date than [known], the only one it fits.
  void _redate(TrackedDeadline known, Said said, DateReading reading) {
    final topic = said.clause.topic;
    final deadline = known.deadline;
    if (reading.alternative == null) {
      final first = deadline.history.first;
      if (first.at == said.message.sentAt &&
          first.messageId != said.message.id) {
        return _book.setEarlier(known, said, reading.due);
      }
      if (known.isOldNews(said.message, reading.due)) {
        return _book.askConflict(known, said, {deadline.due, reading.due});
      }
      if (_book.questions.offers(
        deadline.id,
        reading.due,
        kinds: datesInDoubt,
      )) {
        return _book.setDate(known, said, reading.due, announcedAgain);
      }
    }

    final maybeAnother =
        topic.number == null &&
        reading.due.compareTo(deadline.due) > 0 &&
        !deadline.flags.contains(DeadlineFlag.postponedNoDate);
    // A list with two dates for the same work.
    final sameList = known.datedBy == said.message.id;
    // With no subject the work may be another subject's.
    if (maybeAnother || sameList || !namesSubject(topic)) {
      _book.askAbout(said, QuestionKind.newOrChange, [known], reading);
    } else if (reading.alternative != null) {
      _book.askAbout(said, QuestionKind.whichDate, [known], reading);
    } else {
      _book.setDate(known, said, reading.due, announcedAgain);
    }
  }

  void _change(Said said) {
    if (_repeatsCancellation(said)) return;
    final reading = said.clause.date;
    switch (_match(said)) {
      case Winner(:final candidate):
        final known = _trackedOf(candidate);
        if (_mayRepeatCancellation(said)) return _askWhich(said, [known]);
        switch (said.clause.type) {
          case MessageClass.cancellation:
            _book.cancel(known, said, candidate.reasons);
          case MessageClass.postponedNoDate:
            _book.postpone(known, said, candidate.reasons);
          default:
            _move(known, said, candidate.reasons);
        }
      case Ask(:final candidates):
        _askWhich(said, [for (final c in candidates) _trackedOf(c)]);
      case NoMatch():
        if (reading == null) return;
        _book.askAbout(said, QuestionKind.newOrChange, const [], reading);
    }
  }

  /// A cancelled deadline can no longer be matched, so a second "quiz
  /// cancelled" would ask about the subject's other work.
  bool _repeatsCancellation(Said said) {
    final topic = said.clause.topic;
    bool fits(Deadline d) => fitsAnnouncement(topic, d.topic);
    return said.clause.type == MessageClass.cancellation &&
        namesSubject(topic) &&
        topic.kind != null &&
        _current(said, fits, status: DeadlineStatus.cancelled).isNotEmpty &&
        _current(said, fits).isEmpty;
  }

  /// "Quiz cancelled" may be news of a quiz that is cancelled already, not of
  /// the one still open.
  bool _mayRepeatCancellation(Said said) =>
      said.clause.type == MessageClass.cancellation &&
      _current(
        said,
        (d) => couldName(said.clause.topic, d.topic),
        status: DeadlineStatus.cancelled,
      ).isNotEmpty;

  void _askWhich(Said said, List<TrackedDeadline> candidates) {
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
    _book.ask(
      said,
      kind,
      [for (final c in candidates) c.deadline.id],
      proposed: reading?.due ?? (extended.length == 1 ? extended.single : null),
      alternative: reading?.alternative,
      subjectWord: word,
    );
  }

  /// Applies a change, unless its date is unsure.
  void _move(TrackedDeadline known, Said said, List<String> reasons) {
    final deadline = known.deadline;
    final reading = said.clause.date;
    final days = said.clause.extendByDays;
    if (reading != null) {
      if (reading.alternative == null) {
        return _book.setDate(known, said, reading.due, reasons);
      }
      known.countChange(said.message);
      _book.askAbout(said, QuestionKind.whichDate, [known], reading);
    } else if (days != null) {
      if (known.absorbRepeat(said.message, days)) {
        _book.mention(known, said, reasons);
        return known.countChange(said.message);
      }
      final extended = addDays(deadline.due, days);
      if (!known.isEcho(said.message, days)) {
        return _book.setDate(known, said, extended, reasons, counted: true);
      }
      known.countChange(said.message);
      _book.ask(
        said,
        QuestionKind.whichDate,
        [deadline.id],
        proposed: deadline.due,
        alternative: extended,
      );
    }
  }

  /// "No extension, Wednesday only" never changes a date. It asks when it
  /// denies news that is already in the list: a later date or a cancellation.
  void _confirm(Said said) {
    final topic = said.clause.topic;
    final reading = said.clause.date;
    final date = reading?.due;
    final namesNothing =
        !namesSubject(topic) && topic.kind == null && topic.number == null;
    final cancelled = namesNothing ? const <TrackedDeadline>[] : _denied(said);
    final sameDate = [
      for (final t in cancelled)
        if (reading != null && _reads(reading, t.deadline.due)) t,
    ];
    if (sameDate.isNotEmpty) return _askCancelled(sameDate, said, date);

    final outcome = _match(said);
    final winner = outcome is Winner ? _trackedOf(outcome.candidate) : null;
    if (outcome is Winner) {
      _book.mention(winner!, said, outcome.candidate.reasons);
    }
    if (namesNothing) return;
    if (reading != null && date != null) {
      final open = winner != null
          ? [winner]
          : _current(said, (d) => couldName(topic, d.topic));
      if (open.any((t) => _confirms(reading, t, said))) return;
      final later = [
        for (final t in open)
          if (t.deadline.due.compareTo(date) > 0) t,
      ];
      if (later.isNotEmpty) {
        return winner != null
            ? _deny(winner, said, date)
            : _book.ask(said, QuestionKind.whichDeadline, [
                for (final t in later) t.deadline.id,
              ], proposed: date);
      }
    }
    if (cancelled.isNotEmpty) _askCancelled(cancelled, said, date);
  }

  /// "Monday only" on a Monday can mean the next one, unless the deadline was
  /// just moved there from today.
  bool _confirms(DateReading reading, TrackedDeadline known, Said said) =>
      agree(reading.due, known.deadline.due) ||
      (_reads(reading, known.deadline.due) &&
          !known.wasJustDue(said.message, reading.due));

  void _deny(TrackedDeadline known, Said said, DueDate date) {
    _book.askConflict(known, said, {date, known.deadline.due});
    // The move said once more must not count as undisputed.
    known.addStated((
      message: said.message,
      before: known.deadline,
      date: date,
    ));
  }

  /// The cancelled deadlines [said] can be about, also those whose old date
  /// just passed: a denial may bring a new one.
  List<TrackedDeadline> _denied(Said said) => [
    for (final t in _book.tracked.values)
      if (t.deadline.status == DeadlineStatus.cancelled &&
          couldName(said.clause.topic, t.deadline.topic) &&
          !isLongPast(t.deadline, said.message.sentAt))
        t,
  ];

  void _askCancelled(
    List<TrackedDeadline> cancelled,
    Said said,
    DueDate? date,
  ) {
    if (cancelled.length == 1) {
      return _book.askConflict(cancelled.single, said, {?date});
    }
    _book.ask(said, QuestionKind.whichDeadline, [
      for (final t in cancelled) t.deadline.id,
    ], proposed: date);
  }

  /// The deadlines with [status] that [test] accepts and that have not passed.
  List<TrackedDeadline> _current(
    Said said,
    bool Function(Deadline) test, {
    DeadlineStatus status = DeadlineStatus.open,
  }) => [
    for (final t in _book.tracked.values)
      if (t.deadline.status == status &&
          test(t.deadline) &&
          !isLongPast(t.deadline, said.message.sentAt) &&
          !isPastDue(t.deadline, said.message.sentAt))
        t,
  ];

  MatchOutcome _match(Said said) => matchChange(said.clause, said.message, [
    for (final t in _book.tracked.values)
      if (!isLongPast(t.deadline, said.message.sentAt)) t.deadline,
  ], messagesSince: (d) => said.position - _book.tracked[d.id]!.mentionedAt);

  TrackedDeadline _trackedOf(Candidate candidate) =>
      _book.tracked[candidate.deadline.id]!;
}

/// Whether [due] is one of the dates [reading] may mean.
bool _reads(DateReading reading, DueDate due) => [
  reading.due,
  ?reading.alternative,
].any((date) => keepingTime(date, due) == due);
