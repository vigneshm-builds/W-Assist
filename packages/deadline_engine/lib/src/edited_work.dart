/// What an edit of the student must not reach: work that they may have seen as
/// a deadline of its own, and that only looks the same as the edited one since
/// a missed message was imported.
library;

import 'announcement.dart';
import 'clause.dart';
import 'clause_links.dart';
import 'date_reader.dart';
import 'deadline_book.dart';
import 'lexicon.dart';
import 'model.dart';
import 'student_answers.dart';
import 'tracked_deadline.dart';

/// Weekly work is a week apart, a day less when one of them is moved. A date
/// closer than this to one that has passed is taken for a new date of the same
/// work when the student ticks it.
const _daysToNextOne = 6;

/// Tells whether an edited deadline and an announcement are surely the same.
///
/// When a message was imported is not known. So what a message did to one of
/// them now proves nothing about what the student saw; what was announced does.
/// In doubt both are listed: an entry too many is no missed deadline.
class EditedWork {
  final DeadlineBook _book;
  final Lexicon _lexicon;

  /// Every announcement, change and cancellation so far, whatever it was taken
  /// to be about.
  final _said = <Said>[];

  EditedWork(this._book, this._lexicon);

  /// Must be called with each clause before it is used.
  void note(Said said) {
    if (const {
      MessageClass.newDeadline,
      MessageClass.change,
      MessageClass.cancellation,
      MessageClass.postponedNoDate,
    }.contains(said.clause.type)) {
      _said.add(said);
    }
  }

  /// Whether [said], which the student edited or answered, stays a deadline of
  /// its own although [others] seem to be the same work.
  bool standsApart(
    Said said,
    DateReading reading,
    List<TrackedDeadline> others,
  ) {
    final id = clauseIdOf(said);
    // The answer itself makes it a deadline of its own.
    if (_book.edits.isAnsweredNew(id)) return false;
    if (_book.edits.haveEdited(id)) {
      return others.length != 1 || !_isSurelySame(others.single, said, reading);
    }
    // Only with two dates does it ask for its own date, and could it lose one
    // to a deadline that has the other.
    if (reading.alternative == null || others.isEmpty) return false;
    // With a single name the other is the deadline that was asked about. With
    // more, one of them may have been listed on its own.
    if (_book.edits.dateFor(id) != null &&
        (others.length > 1 || _namesOf(others.single).length > 1)) {
      return true;
    }
    return others.every((t) => _book.wasMadeAfter(t, said));
  }

  /// Whether the edits of [known] may reach the announcement [said] too.
  bool mayJoin(TrackedDeadline known, Said said) {
    final id = clauseIdOf(said);
    if (_book.edits.isAnsweredNew(id)) return true;
    bool isSame(Announcement edited, StudentEdit mark) {
      if (!said.message.sentAt.isAfter(mark.madeAt)) {
        return _wasSeenAs(known, said, edited, mark);
      }
      // It was not listed yet. It is announced again, unless it is the next one
      // after a date that has passed, which the edit would hide.
      final canHide = mark is Tick || mark is Dismiss;
      final since = _saidBetween(known, edited, said, seenAt: mark.madeAt);
      return !canHide ||
          !_hasPassed(known, said, edited, since, isTick: mark is Tick);
    }

    return known.announcements.every(
      (edited) => _book.edits
          .marksOn(edited.clauseId)
          .every(
            (mark) =>
                isSame(edited, mark) &&
                !_wasCancelled(known, said, edited, seenAt: mark.madeAt) &&
                !_book.edits.undoWouldJoin(id, known.deadline.id, mark: mark),
          ),
    );
  }

  /// Whether the student, who made the edit [mark] on the deadline in [edited],
  /// must have seen [said] as the same one, whatever else was missing.
  bool _wasSeenAs(
    TrackedDeadline known,
    Said said,
    Announcement edited,
    StudentEdit mark,
  ) {
    final topic = said.clause.topic;
    final since = _saidBetween(known, edited, said, seenAt: mark.madeAt);
    if (known.isUntouchedSince(edited) &&
        since.every(
          (s) => s.clause.date != null && reads(s.clause.date!, edited.due),
        )) {
      // Without a subject it was the same only if nothing else could be meant.
      return namesSubject(topic) ||
          _isCalled(said, edited.topic, edited.title) ||
          _book.tracked.values.every(
            (t) => identical(t, known) || !couldName(topic, t.deadline.topic),
          );
    }
    // By the same name it is listed apart only once a date has passed.
    return _isCalled(said, edited.topic, edited.title) &&
        !_hasPassed(known, said, edited, since, isTick: mark is Tick);
  }

  /// Whether the edited [said] is just a later announcement of [known] and of
  /// nothing else.
  bool _isSurelySame(TrackedDeadline known, Said said, DateReading reading) {
    final topic = said.clause.topic;
    final Deadline(:id, :history) = known.deadline;
    final first = known.announcements.first;
    bool mayHaveEnded(StudentEdit mark) =>
        _wasCancelled(known, said, first, seenAt: mark.madeAt) ||
        _hasPassed(
          known,
          said,
          first,
          _saidBetween(known, first, said, seenAt: mark.madeAt),
        );
    if (!known.announcements.every((a) => _isCalled(said, a.topic, a.title)) ||
        _book.edits.marksOn(clauseIdOf(said)).any(mayHaveEnded) ||
        _book.questions.hasDoubtful(id, founderId: history.first.messageId) ||
        _hidesAnother(known, said, first)) {
      return false;
    }
    if (reads(reading, known.deadline.due)) return true;
    return topic.number != null &&
        reading.alternative == null &&
        history.first.at != said.message.sentAt &&
        !known.isOldNews(said.message, reading.due) &&
        known.disagreeing(said.message, reading.due).isEmpty;
  }

  /// Whether another announcement since [first] was only a question about
  /// [known], also when that is settled by now. It may have been listed.
  bool _hidesAnother(TrackedDeadline known, Said said, Announcement first) =>
      _saidBetween(known, first, said).any((s) {
        final Clause(:type, :topic, :text) = s.clause;
        final id = clauseIdOf(s);
        return type == MessageClass.newDeadline &&
            _book.links.joined(id) == null &&
            !_book.tracked.containsKey(id) &&
            (topic.number == null ||
                !_isCalled(said, topic, titleOf(topic, text)));
      });

  /// Whether a cancellation can have ended [known] before [said] announced it
  /// again.
  bool _wasCancelled(
    TrackedDeadline known,
    Said said,
    Announcement since, {
    required DateTime seenAt,
  }) => _saidBetween(
    known,
    since,
    said,
    seenAt: seenAt,
  ).any((s) => s.clause.type == MessageClass.cancellation);

  /// Whether one of the dates that [known] can have had is over when [said]
  /// announces it again. Then the same name can be next week's; for a tick
  /// ([isTick]) only when the new date is far enough from the old one.
  bool _hasPassed(
    TrackedDeadline known,
    Said said,
    Announcement since,
    Iterable<Said> between, {
    bool isTick = false,
  }) {
    final date = said.clause.date;
    bool canBeNext(DueDate old) =>
        date == null ||
        datesIn(date).any((due) => _daysBetween(old, due) >= _daysToNextOne);
    return [
      ...known.datesSince(since),
      for (final s in between) ?s.clause.date?.due,
    ].any(
      (due) =>
          _isAfterDay(said.message.sentAt, due) && (!isTick || canBeNext(due)),
    );
  }

  /// What was said from [since] to [said] that can be about [known], without
  /// what the student had undone when looking at [seenAt].
  Iterable<Said> _saidBetween(
    TrackedDeadline known,
    Announcement since,
    Said said, {
    DateTime? seenAt,
  }) => _said.where((s) {
    final id = clauseIdOf(s);
    final at = s.message.sentAt;
    return id != since.clauseId &&
        id != clauseIdOf(said) &&
        !at.isBefore(since.at) &&
        !at.isAfter(said.message.sentAt) &&
        _mayBeSame(s.clause.topic, known.deadline.topic) &&
        !_book.isAnsweredOtherwise(s, known) &&
        (seenAt == null || !_book.edits.wasUndone(id, before: seenAt));
  });

  /// Whether [said] uses the same name for its work.
  bool _isCalled(Said said, Topic topic, String title) {
    final clause = said.clause;
    return clause.topic == topic &&
        _lexicon.normalise(titleOf(topic, clause.text)) ==
            _lexicon.normalise(title);
  }
}

List<DueDate> datesIn(DateReading reading) => [
  reading.due,
  ?reading.alternative,
];

/// Whether [reading] tells nothing new about a deadline due on [due].
bool reads(DateReading reading, DueDate due) =>
    datesIn(reading).any((date) => keepingTime(date, due) == due);

/// Whether the two name nothing that differs.
bool _mayBeSame(Topic one, Topic other) {
  final (a, b) = (withNumber(one, null), withNumber(other, null));
  return (couldName(a, b) || couldName(b, a)) &&
      (one.number == null ||
          other.number == null ||
          one.number == other.number);
}

Set<(Topic, String)> _namesOf(TrackedDeadline known) => {
  for (final a in known.announcements) (a.topic, a.title),
};

int _daysBetween(DueDate from, DueDate to) => DateTime.utc(
  to.day.year,
  to.day.month,
  to.day.day,
).difference(DateTime.utc(from.day.year, from.day.month, from.day.day)).inDays;

/// Whether [time] is after the whole day of [due].
bool _isAfterDay(DateTime time, DueDate due) {
  final day = due.day;
  return !time.isBefore(DateTime(day.year, day.month, day.day + 1));
}
