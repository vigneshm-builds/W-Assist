/// Decides what each message means for the deadlines of its group.
library;

import 'announcement.dart';
import 'clause.dart';
import 'clause_links.dart';
import 'correction.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'deadline_book.dart';
import 'edited_work.dart';
import 'lexicon.dart';
import 'matcher.dart';
import 'model.dart';
import 'open_questions.dart';
import 'student_answers.dart';
import 'student_edits.dart';
import 'student_word.dart';
import 'tracked_deadline.dart';

/// Replays one group. Feed it the messages in order; the results can be read
/// between any two of them.
class GroupReplay {
  final Lexicon _lexicon;
  final DeadlineBook _book;
  final EditedWork _edited;
  var _position = 0;

  /// A class as the place or time of something: "in the DBMS class", "after 2nd
  /// hour". In "at 9 am class is not cancelled" it is the class itself.
  late final _inClass = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('placeWord'))} '
    r'(?!\d+(?:[.:]\d+)? ?(?:am|pm)? )(?:[^\s,.;]+ ){0,2}?'
    '${anyOf(_lexicon.words('classWord'))}'
    '(?: ${anyOf(_lexicon.words('classWord'))})*$notBeforeWord',
  );

  /// A class that something is said about, not "lab sir told it".
  late final _classItself = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('classWord'))}$notBeforeWord'
    '(?!.*$notAfterWord${anyOf(_lexicon.words('reportWord'))}$notBeforeWord)',
  );

  /// The words for moving or cancelling, also in "won't extend".
  late final _changing = anyOf([
    for (final c in ['change', 'postponed', 'extend', 'cancel', 'refusable'])
      ..._lexicon.words(c),
  ]);

  late final _changeWord = unicodeRegExp(
    '$notAfterWord$_changing$notBeforeWord',
  );

  late final _negation = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('negation'))}$notBeforeWord',
  );

  /// "Dont ask for", with no other "no" up to the end.
  late final _dontAsk = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('negation'))} '
    '${anyOf(_lexicon.words('askFor'))}$notBeforeWord'
    '(?!.*$notAfterWord${anyOf(_lexicon.words('negation'))}$notBeforeWord)',
  );

  /// Nothing more than "da" or "guys", or a "no" that follows.
  late final _sentenceEnd = unicodeRegExp(
    '^(?:[\\s,.!]+${anyOf([..._lexicon.words('vocative'), ..._lexicon.words('negationAfter')])}$notBeforeWord)*[\\s,.!]*\$',
  );

  /// A "no" that follows what it denies.
  late final _negationAfter = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('negationAfter'))}$notBeforeWord',
  );

  /// What may stand between such a word and its new date: "DBMS assignment 2
  /// to", or "till".
  late final _toDate = unicodeRegExp(
    r'^(?: [^\s,.:;]+){0,5} '
    '${anyOf([..._lexicon.words('rangeWord'), ..._lexicon.words('upTo')])} '
    '(?:${anyOf([..._lexicon.words('article'), ..._lexicon.words('beforeDay')])} )?\$',
  );

  /// The last question that names work, which "Its on friday" may answer.
  Said? _askedLast;

  /// What follows a new date that stands before such a word: "8 Jan ku
  /// extension".
  late final _dateToChange = unicodeRegExp(
    '^ ${anyOf([..._lexicon.words('sameDateLink'), ..._lexicon.words('untilAfter')])}'
    ' $_changing$notBeforeWord',
  );

  /// Edits for deadlines that are not known yet.
  final _waiting = <StudentEdit>[];

  GroupReplay(
    Lexicon lexicon,
    StudentEdits edits, {
    required Topic Function(String title) topicOf,
  }) : this._(
         lexicon,
         DeadlineBook(
           edits,
           topicOf: topicOf,
           saysEarlier: (text) =>
               lexicon.has('movedEarlier', lexicon.normalise(text)),
           saysSubmit: (text) => lexicon.has('submit', lexicon.normalise(text)),
         ),
       );

  GroupReplay._(this._lexicon, this._book)
    : _edited = EditedWork(_book, _lexicon);

  List<Deadline> get deadlines => _book.deadlines;

  Iterable<AskedQuestion> get questions => _book.questions.all;

  /// Lays [edit] over the deadlines, or keeps it until its deadline appears.
  void apply(StudentEdit edit) {
    if (!_book.apply(edit, position: _position)) _waiting.add(edit);
  }

  UndoneChange? undone(UndoChange edit) => _book.undone(edit);

  void read(ChatMessage message, List<Clause> clauses) {
    _position++;
    _book.links.open(message.id, clauses.length);
    final links = _book.links.count;
    for (final (index, read) in clauses.indexed) {
      final clause = _ofKnownKind(read);
      final said = (
        message: message,
        clause: clause,
        index: index,
        position: _position,
      );
      _book.events++;
      _edited.note(said);
      if (_book.leaveOutClause(said)) continue;
      _decide(said);
      _book.answer(said);
    }
    if (_waiting.isNotEmpty && _book.links.count != links) {
      _waiting.removeWhere((e) => _book.apply(e, position: _position));
    }
  }

  void _decide(Said said) {
    if (said.clause.isCorrection) return _correct(said);
    if (said.clause.hint case final hint?) return _askEarlier(said, hint);
    if (_givesOnlyTime(said)) return;
    switch (said.clause.type) {
      case MessageClass.newDeadline:
        _announce(said);
      case MessageClass.change ||
          MessageClass.cancellation ||
          MessageClass.postponedNoDate:
        _change(said);
      case MessageClass.confirmation:
        _confirm(said);
      case MessageClass.hearsay:
        if (said.clause.disownsDay) _disown(said);
      case MessageClass.question:
        if (!_namesNothing(said)) _askedLast = said;
      case MessageClass.unrelated:
        break;
    }
  }

  /// [clause], with "seminar" as its kind instead of an unknown word when a
  /// seminar it can mean is known.
  Clause _ofKnownKind(Clause clause) {
    final Topic(:subject, :kind, :number, unknownSubject: word) = clause.topic;
    final named = word == null || kind != null
        ? null
        : _lexicon.kindOf(word.toLowerCase());
    if (named == null) return clause;
    final topic = Topic(
      subject: subject,
      kind: named,
      number: number,
      unknownSubject: null,
    );
    return _book.tracked.values.any((t) => couldName(topic, t.deadline.topic))
        ? clause.copyWith(topic: topic)
        : clause;
  }

  /// Handles "Sorry, its 7 Jan", which names no work. Its sender may move their
  /// own deadline to an earlier date; everything else asks.
  void _correct(Said said) {
    final Clause(date: reading!, oldDate: wrong) = said.clause;
    final current = _currentOrDismissed(said, (_) => true);
    var (:about, :isOwn) = correctedBy(said.message, current, questions);
    // It may be about the quiz that the sender has just cancelled.
    if (_closedSince(said.message, about, current)) isOwn = false;
    if (said.clause.isUnsure) isOwn = false;
    if (wrong != null && about.length > 1) {
      final named = about.where((t) => agree(wrong, t.deadline.due)).toList();
      if (named.length == 1) about = named;
    }
    // "When is OS viva?" "Its on friday."
    final asked = _askedLast;
    var isAnswer = false;
    if (asked != null &&
        !_putsRight(said) &&
        about.every((t) => asked.position > t.mentionedAt)) {
      final fits = _currentOrDismissed(
        said,
        (d) => couldName(asked.clause.topic, d.topic),
      );
      isAnswer = !about.every(fits.contains) || about.isEmpty;
      if (isAnswer) about = fits;
    }
    final listed = about.where((t) => !t.isDismissed).toList();
    if (about.length > 1 && listed.length < about.length) {
      // It may have been about the dismissed one, so it only asks.
      isOwn = false;
      about = listed;
      if (about.isEmpty) return;
    }
    if (about.length != 1) {
      // What it corrects can be over or cancelled.
      final isNews =
          _has('submit', said) ||
          _book.tracked.isNotEmpty && _putsRight(said) && !reading.dayAssumed;
      if (about.isEmpty && !isAnswer && !isNews) return;
      final kind = about.isEmpty
          ? QuestionKind.newOrChange
          : QuestionKind.whichDeadline;
      return reading.dayAssumed
          ? _askWhoseTime(said, kind, about)
          : _book.askAbout(said, kind, about, reading);
    }
    final known = about.single;
    if (_book.hasChoice(said)) return _askWhetherNew(said, known);
    final due = known.deadline.due;
    final dates = {
      for (final date in datesIn(reading))
        keepingTime(
          reading.dayAssumed
              ? DueDate(day: due.day, minuteOfDay: date.minuteOfDay)
              : date,
          due,
        ),
    };
    if (dates.every((d) => d == due)) {
      return _book.mention(known, said, const ['gives the date it has']);
    }
    if (isOwn &&
        !isAnswer &&
        dates.length == 1 &&
        dates.single.compareTo(due) < 0 &&
        (wrong == null || agree(wrong, due))) {
      return _book.setOrAsk(known, said, dates.single, const [
        'corrected by its sender',
      ]);
    }
    _book.askInstead(known, said, dates);
  }

  /// Handles "DBMS quiz 2 days earlier" and "DBMS quiz is at 3", which only ask.
  void _askEarlier(Said said, TimeHint hint) {
    final match = _match(said);
    if (match is Ask) {
      return _askWhich(said, [for (final c in match.candidates) _trackedOf(c)]);
    }
    if (match is! Winner) return;
    final known = _trackedOf(match.candidate);
    final DueDate(:day, :minuteOfDay) = known.deadline.due;
    final DueDate date;
    if (hint.minuteOfDay case final minute?) {
      date = DueDate(day: day, minuteOfDay: minute);
    } else {
      final minutes = hint.minutesEarlier!;
      if (minuteOfDay == null && minutes % (24 * 60) != 0) return;
      final at = (minuteOfDay ?? 0) - minutes;
      final days = (at / (24 * 60)).floor();
      date = DueDate(
        day: DateTime(day.year, day.month, day.day + days),
        minuteOfDay: minuteOfDay == null ? null : at - days * 24 * 60,
      );
    }
    final DateTime(:year, month: sentMonth, day: sentDay) = said.message.sentAt;
    final isOver = date.day.isBefore(DateTime(year, sentMonth, sentDay));
    _book.askInstead(known, said, {if (!isOver) date});
  }

  /// Whether the sender of [message] spoke of work that is not [current] any
  /// more, after all they said about [about].
  bool _closedSince(
    ChatMessage message,
    List<TrackedDeadline> about,
    List<TrackedDeadline> current,
  ) {
    Iterable<DateTime> spokeOf(TrackedDeadline t) => [
      for (final entry in t.deadline.history)
        if (entry.sender == message.sender) entry.at,
    ];
    return _book.tracked.values.any(
      (closed) =>
          !current.contains(closed) &&
          spokeOf(closed).any(
            (at) => about.expand(spokeOf).every((other) => !at.isBefore(other)),
          ),
    );
  }

  /// Whether a correction says that a date before was wrong. "Its on friday" may
  /// only answer a question.
  bool _putsRight(Said said) =>
      said.clause.oldDate != null ||
      said.clause.text.contains('*') ||
      const [
        'correctionWord',
        'retraction',
        'wrongWord',
        'noWord',
        'nope',
      ].any((category) => _has(category, said));

  /// Asks what the student has answered already, so that the answer decides and
  /// not what [said] seems to be about now.
  void _askWhetherNew(Said said, TrackedDeadline known) {
    final reading = said.clause.date!;
    return reading.dayAssumed
        ? _askWhoseTime(said, QuestionKind.newOrChange, [known])
        : _book.askAbout(said, QuestionKind.newOrChange, [known], reading);
  }

  /// Asks which of [about], if any, has the time that [said] gives.
  void _askWhoseTime(
    Said said,
    QuestionKind kind,
    List<TrackedDeadline> about,
  ) {
    final next = nextTime(said);
    final dates = {
      if (kind == QuestionKind.newOrChange) next,
      for (final t in about)
        if (!t.isDismissed)
          DueDate(day: t.deadline.due.day, minuteOfDay: next.minuteOfDay),
    }.toList()..sort();
    if (dates.isEmpty) return;
    _book.ask(
      said,
      kind,
      [for (final t in about) t.deadline.id],
      proposed: dates.first,
      alternative: dates.last == dates.first ? null : dates.last,
    );
  }

  /// Handles "DBMS quiz is at 3 pm", which keeps the day of the deadline it is
  /// about. False when it gives a day, or when only today can be meant.
  bool _givesOnlyTime(Said said) {
    final Clause(:type, :topic, date: reading) = said.clause;
    final isNew = type == MessageClass.newDeadline;
    if (reading != null &&
        reading.dayAssumed &&
        isNew &&
        _namesNothing(said) &&
        nextTime(said) != reading.due) {
      // "Submit before 10 am", sent at noon, is about what the sender gave last.
      final (:about, :isOwn) = correctedBy(
        said.message,
        _current(said, (_) => true),
        questions,
      );
      if (isOwn && about.isNotEmpty) {
        _askWhoseTime(said, QuestionKind.newOrChange, about);
      }
      return true;
    }
    if (reading == null ||
        !reading.dayAssumed ||
        (isNew ? _namesNothing(said) : type != MessageClass.change)) {
      return false;
    }
    final today = reading.due;
    final hasPassed = nextTime(said) != today;
    bool isAbout(Deadline d) =>
        couldName(topic, d.topic) || sameWork(topic, d.topic);
    var fits = _current(said, isAbout);
    if (fits.isEmpty) fits = _current(said, isAbout, isDismissed: true);
    if (fits.every((t) => t.deadline.due.day == today.day)) return hasPassed;
    if (isNew && !hasPassed && _edited.standsApart(said, reading, fits)) {
      _book.create(said, reading);
      return true;
    }
    final first = fits.first;
    final Deadline(topic: about, :flags) = first.deadline;
    if (fits.length > 1 ||
        !namesSubject(topic) ||
        (topic.number != null && topic.number != about.number) ||
        flags.contains(DeadlineFlag.postponedNoDate)) {
      _askWhoseTime(
        said,
        isNew ? QuestionKind.newOrChange : QuestionKind.whichDeadline,
        fits,
      );
    } else if (_book.hasChoice(said)) {
      _askWhetherNew(said, first);
    } else {
      _book.setTime(first, said, const ['gives only a time']);
    }
    return true;
  }

  void _announce(Said said) {
    final reading = said.clause.date;
    if (reading == null) return;
    final topic = said.clause.topic;
    // "Submit by Friday" can be about anything.
    final namesNothing = !namesSubject(topic) && topic.kind == null;
    final fits = [
      for (final t in _current(said, (d) => fitsAnnouncement(topic, d.topic)))
        // Never hidden behind work that the student has done or added.
        if (!namesNothing ||
            !(t.deadline.ticked || _isByHand(t.deadline)) ||
            _sameTitle(said, t.deadline))
          t,
    ];

    var repeated = fits.where((t) => reads(reading, t.deadline.due)).toList();
    if (fits.isEmpty) repeated = _lessNamed(said, reading);
    final isEdited = _book.edits.haveEdited(clauseIdOf(said));
    if (_edited.standsApart(
      said,
      reading,
      repeated.isEmpty ? fits : repeated,
    )) {
      return _book.create(said, reading);
    }
    if (repeated.isNotEmpty) return _repeat(repeated, said, reading);
    if (!isEdited &&
        _repeatsDismissed(said, reading, exactly: fits.isNotEmpty)) {
      return;
    }
    if (fits.isEmpty || namesNothing) {
      return _book.isAnsweredOtherwise(said, null)
          ? _book.askAbout(said, QuestionKind.newOrChange, const [], reading)
          : _book.create(said, reading);
    }
    if (fits.length > 1) {
      return _book.askAbout(said, QuestionKind.whichDeadline, fits, reading);
    }
    _redate(fits.single, said, reading);
  }

  /// Only what the student does has no message.
  bool _isByHand(Deadline deadline) => deadline.history.first.messageId.isEmpty;

  bool _sameTitle(Said said, Deadline deadline) =>
      _lexicon.normalise(titleOf(said.clause.topic, said.clause.text)) ==
      _lexicon.normalise(deadline.title);

  /// Whether [said] announces again what the student said is no deadline. It
  /// must be sure, or [exactly] the same when other work fits too: a deadline
  /// that is hidden by mistake is missed.
  bool _repeatsDismissed(
    Said said,
    DateReading reading, {
    required bool exactly,
  }) {
    final topic = said.clause.topic;
    final sentAt = said.message.sentAt;
    bool isSame(Deadline d) {
      final sameDate = reads(reading, d.due);
      if (!namesSubject(topic) && topic.kind == null) {
        return sameDate && topic == d.topic && _sameTitle(said, d);
      }
      // "Record due Friday", said on the Friday it is due, may be next week's.
      if (reading.alternative != null &&
          topic.number == null &&
          _sameDay(d.due.day, sentAt) &&
          !_sameDay(d.history.first.at, sentAt)) {
        return false;
      }
      if (exactly) return sameDate && topic == d.topic;
      return topic.number == null
          ? sameDate && sameWork(topic, d.topic)
          : topic.number == d.topic.number && sameWork(topic, d.topic) ||
                sameDate && couldName(topic, d.topic) ||
                sameDate && sameWork(topic, d.topic);
    }

    final known = _current(said, isSame, isDismissed: true).firstOrNull;
    if (known == null) return false;
    if (reading.alternative == null && !said.clause.dayBorrowed) {
      _book.setDate(known, said, reading.due, announcedAgain);
    } else {
      _book.mention(known, said, announcedAgain);
    }
    return true;
  }

  /// The deadline that [said] repeats although one of them names less: "DBMS
  /// assignment 2" after "DBMS assignment", or "assignment 2" without the
  /// subject. Only the same date makes them one.
  List<TrackedDeadline> _lessNamed(Said said, DateReading reading) {
    final topic = said.clause.topic;
    if (topic.kind == null && topic.number == null) return const [];
    bool sameDate(TrackedDeadline t) => reads(reading, t.deadline.due);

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
      _book.addNumber(first, said, number);
    }
    final alternative = reading.alternative;
    // A day said of another task settles no dispute about this one.
    final settles = alternative == null && !said.clause.dayBorrowed;
    if (settles && repeated.length == 1) {
      return _book.setDate(first, said, reading.due, announcedAgain);
    }
    for (final known in repeated) {
      // One statement raises one question, so a dispute stays as it is.
      if (settles && known.disagreeing(said.message, reading.due).isEmpty) {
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
            !_book.questions.offers(id, alternative) &&
            !_isSettled(said, id, alternative))
          id,
    ];
    if (ids.isNotEmpty) {
      _book.ask(said, QuestionKind.newOrChange, ids, proposed: alternative);
    }
  }

  /// Whether the student chose against [date] for the deadline with [id] when
  /// asked what the words in [said] mean. Said on the due day itself they can
  /// mean the next one.
  bool _isSettled(Said said, String id, DueDate date) {
    final known = _book.tracked[id]!;
    final answered = known.answered;
    return answered != null &&
        answered.dates.contains(date) &&
        (!said.message.sentAt.isAfter(answered.until) ||
            said.message.sentAt.isBefore(known.deadline.due.day));
  }

  /// An announcement with another date than [known], the only one it fits.
  void _redate(TrackedDeadline known, Said said, DateReading reading) {
    if (said.clause.dayBorrowed) {
      return _book.askAbout(said, QuestionKind.newOrChange, [known], reading);
    }
    final topic = said.clause.topic;
    final deadline = known.deadline;
    if (reading.alternative == null) {
      final first = deadline.history.first;
      if (first.at == said.message.sentAt &&
          first.messageId != said.message.id &&
          !known.hasOwnDate &&
          known.answered == null) {
        return _book.setEarlier(known, said, reading.due);
      }
      if (known.isOldNews(said.message, reading.due)) {
        return _book.askDates(known, said, QuestionKind.conflict, {
          deadline.due,
          reading.due,
        });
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
      _book
        ..settleDenials(topic, reading.due)
        ..askAbout(said, QuestionKind.newOrChange, [known], reading);
    } else if (reading.alternative case final alternative?) {
      _book.askDates(known, said, QuestionKind.whichDate, {
        reading.due,
        alternative,
      });
    } else if (_book.isAnsweredOtherwise(said, known)) {
      _book.askAbout(said, QuestionKind.newOrChange, [known], reading);
    } else {
      _book.setDate(known, said, reading.due, announcedAgain);
    }
  }

  void _change(Said said) {
    if (_cancelledAlready(said) case final cancelled
        when cancelled.isNotEmpty) {
      for (final known in cancelled) {
        _book.cancelAgain(known, said);
      }
      if (cancelled.length == 1) {
        _book.questions.confirmCancelled(
          cancelled.single.deadline.id,
          said.message.sentAt,
        );
      }
      return;
    }
    final reading = said.clause.date;
    if (_justMovedTo(said) case final moved
        when moved.isNotEmpty &&
            !_book.isAnsweredOtherwise(said, moved.first)) {
      // "Yes moved to Friday" may be news about work that is due later.
      final later = _current(
        said,
        (d) => d.due.compareTo(reading!.due) > 0 && !reads(reading, d.due),
      );
      if (later.isNotEmpty) return _askWhich(said, [...moved, ...later]);
      if (moved.length == 1) {
        return _book.mention(moved.single, said, const [
          'gives the date it moved to',
        ]);
      }
    }
    switch (_match(said)) {
      case Winner(:final candidate):
        final known = _trackedOf(candidate);
        if (_book.isAnsweredOtherwise(said, known)) {
          return _book.ask(
            said,
            QuestionKind.newOrChange,
            [known.deadline.id],
            proposed: reading?.due,
            alternative: reading?.alternative,
          );
        }
        if (_mayRepeatCancellation(said)) return _askWhich(said, [known]);
        switch (said.clause.type) {
          case MessageClass.cancellation:
            _book.cancel(known, said, candidate.reasons);
          case MessageClass.postponedNoDate:
            _book.postpone(known, said, candidate.reasons);
          default:
            _book.move(known, said, candidate.reasons);
        }
      case Ask(:final candidates):
        _askWhich(said, [for (final c in candidates) _trackedOf(c)]);
      case NoMatch():
        if (reading == null) return;
        _book.askAbout(said, QuestionKind.newOrChange, const [], reading);
    }
  }

  /// The deadlines whose recent move "Yes extended to Friday" may repeat.
  /// "Preponed" does not repeat a move to a later date.
  List<TrackedDeadline> _justMovedTo(Said said) {
    final Clause(:type, date: reading, :oldDate) = said.clause;
    if (type != MessageClass.change ||
        reading == null ||
        reading.alternative != null ||
        oldDate != null ||
        !_namesNothing(said)) {
      return const [];
    }
    final preponed = _book.saysEarlier(said.clause.text);
    return [
      for (final t in _current(said, (d) => reads(reading, d.due)))
        if (t.justMoved(said.message) && !(preponed && t.movedLater)) t,
    ];
  }

  /// What a second "quiz cancelled" repeats. A cancelled deadline can no longer
  /// be matched, so it would ask about the subject's other work.
  List<TrackedDeadline> _cancelledAlready(Said said) {
    final topic = said.clause.topic;
    bool fits(Deadline d) => fitsAnnouncement(topic, d.topic);
    return said.clause.type == MessageClass.cancellation &&
            namesSubject(topic) &&
            topic.kind != null &&
            _current(said, fits).isEmpty
        ? _current(said, fits, status: DeadlineStatus.cancelled)
        : const [];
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

  /// "No extension, Wednesday only" never changes a date. It asks when it
  /// denies news that is already in the list: a later date or a cancellation.
  void _confirm(Said said) {
    final reading = said.clause.date;
    final cancelled = _denied(said);
    final sameDate = [
      for (final t in cancelled)
        if (reading != null && reads(reading, t.deadline.due)) t,
    ];
    final moved = _deniedMoves(said);
    if (moved.length + sameDate.length > 1) {
      final dates = moved.isEmpty
          ? [reading!.due]
          : (moved.values.toList()..sort());
      return _book.ask(
        said,
        QuestionKind.whichDeadline,
        [for (final t in moved.keys.followedBy(sameDate)) t.deadline.id],
        proposed: dates.first,
        alternative: dates.last == dates.first ? null : dates.last,
      );
    }
    if (moved.isNotEmpty) {
      final MapEntry(key: known, value: old) = moved.entries.single;
      _book.mention(known, said, const ['denies a recent change']);
      return _deny(known, said, old);
    }
    if (sameDate.isNotEmpty) return _askCancelled(sameDate, said);
    if (reading != null && _refusesMoveTo(reading, said)) {
      // No date before it is known, as after an answer of the student.
      final refused = _datedWrong(reading, said);
      if (refused.isNotEmpty) {
        return _askRightDate(refused, reading, said, 'refuses its date');
      }
    }
    // Without a name, only what the text surely denies is left.
    if (cancelled.isNotEmpty && _namesNothing(said)) {
      return _askCancelled(cancelled, said);
    }

    final outcome = _match(said);
    final winner = outcome is Winner ? _trackedOf(outcome.candidate) : null;
    if (outcome is Winner) {
      _book.mention(winner!, said, outcome.candidate.reasons);
    }
    if (reading != null) {
      final date = reading.due;
      final open = winner != null ? [winner] : _named(said);
      if (open.any((t) => _names(reading, t.deadline.due))) return;
      if (open.isEmpty &&
          cancelled.isEmpty &&
          !_namesNothing(said) &&
          _has('justWord', said)) {
        // "Thursday only" of work that nobody announced.
        return _book.askAbout(said, QuestionKind.newOrChange, open, reading);
      }
      final later = [
        for (final t in open)
          if (t.deadline.due.compareTo(date) > 0) t,
      ];
      // "Sir won't extend to Friday" says nothing about later work.
      if (later.isNotEmpty && !_namesNothing(said)) {
        return winner != null
            ? _deny(winner, said, date)
            : _book.ask(said, QuestionKind.whichDeadline, [
                for (final t in later) t.deadline.id,
              ], proposed: date);
      }
    }
    if (cancelled.isNotEmpty) _askCancelled(cancelled, said);
  }

  bool _namesNothing(Said said) {
    final topic = said.clause.topic;
    return !namesSubject(topic) && topic.kind == null && topic.number == null;
  }

  /// The open deadlines [said] can be about.
  List<TrackedDeadline> _named(Said said) =>
      _current(said, (d) => couldName(said.clause.topic, d.topic));

  bool _has(String category, Said said) =>
      _lexicon.has(category, _lexicon.normalise(said.clause.text));

  /// The deadlines whose recent move to a later date [said] denies, each with
  /// the date from before. "No further extension" denies nothing, and "not moved
  /// to 8 Jan" the move to that date.
  Map<TrackedDeadline, DueDate> _deniedMoves(Said said) {
    final reading = said.clause.date;
    if (reading == null &&
        (_has('cancel', said) ||
            _has('furtherWord', said) ||
            _changesElse(said))) {
      return const {};
    }
    final refusesDate = reading != null && _refusesMoveTo(reading, said);
    // The apology may stand in another sentence than the denial.
    final retracts =
        refusesDate ||
        _refusesVerb(said) ||
        _lexicon.has('retraction', _lexicon.normalise(said.message.text));
    return {
      for (final t in _named(said))
        t: ?reading == null || refusesDate && _names(reading, t.deadline.due)
            ? t.dateBeforeMove(
                said.message,
                retracts: retracts,
                anyTime: refusesDate || !_namesNothing(said),
              )
            : _justMovedFrom(reading, t, said),
    };
  }

  /// Whether [said], which gives no date, is only about changing something else,
  /// as "dont change the format" is, or about asking: "dont ask for extension".
  bool _changesElse(Said said) {
    final text = _textOf(said);
    final words = _changeWord.allMatches(text).toList();
    final loose = _lexicon.words('looseChange');
    final hasDate = _lexicon.has('dateWord', text);
    bool isElse((int, Match) indexed) {
      final (at, word) = indexed;
      final since = at == 0 ? 0 : words[at - 1].end;
      return _dontAsk.hasMatch(text.substring(since, word.start)) ||
          !hasDate &&
              loose.contains(word[0]) &&
              // "Not moved da" can only be the work itself.
              !_sentenceEnd.hasMatch(text.substring(word.end));
    }

    return words.isNotEmpty && words.indexed.every(isElse);
  }

  /// Whether [said] refuses a move to the date in [reading], as "won't extend to
  /// Friday" does. "No extension, 8 Jan only" and "not cancelled, just moved to
  /// 8 Jan" refuse something else.
  bool _refusesMoveTo(DateReading reading, Said said) {
    if (_has('furtherWord', said)) return false;
    final text = _textOf(said);
    if (reading.end > text.length) return false;
    // "8 Jan ku extension illa".
    final after = text.substring(reading.end);
    if (_dateToChange.hasMatch(after) && _negationAfter.hasMatch(after)) {
      return true;
    }
    final words = _changeWord.allMatches(text).toList();
    final at = words.lastIndexWhere((w) => w.end <= reading.start);
    return at >= 0 &&
        _toDate.hasMatch(text.substring(words[at].end, reading.start)) &&
        _isRefused(text, words, at);
  }

  /// Whether [said] is like "not extended da", which can take back a move by
  /// its own sender. "No extension" from the same sender only refuses more.
  bool _refusesVerb(Said said) {
    final text = _textOf(said);
    final words = _changeWord.allMatches(text).toList();
    final nouns = _lexicon.words('changeNoun');
    return words.indexed.any(
      (w) => !nouns.contains(w.$2[0]) && _isRefused(text, words, w.$1),
    );
  }

  /// Whether the word at [at] of the changing [words] in [text] is refused, as
  /// in "not extended" or "extended to 8 Jan illa".
  bool _isRefused(String text, List<Match> words, int at) =>
      _negation.hasMatch(
        text.substring(at == 0 ? 0 : words[at - 1].end, words[at].start),
      ) ||
      words.length == 1 &&
          _negationAfter.hasMatch(text.substring(words[at].end));

  /// The text of [said] as the clause reader saw it, so that the place of its
  /// date fits.
  String _textOf(Said said) => _lexicon
      .normalise(said.clause.text)
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  /// The date in [reading] from which [known] was just moved to a later one, or
  /// null when it was not.
  DueDate? _justMovedFrom(
    DateReading reading,
    TrackedDeadline known,
    Said said,
  ) => datesIn(reading)
      .where(
        (date) =>
            date.compareTo(known.deadline.due) < 0 &&
            known.wasJustDue(said.message, date),
      )
      .firstOrNull;

  /// "8 Jan is wrong" asks about a deadline that is due on 8 Jan. Without a
  /// name it must have moved there.
  void _disown(Said said) {
    final reading = said.clause.date;
    if (reading == null) return;
    final wrong = _datedWrong(reading, said);
    _askRightDate(wrong, reading, said, 'calls the date wrong');
  }

  /// The deadlines due on the date in [reading] that [said] speaks against, each
  /// with the date before if there is one.
  Map<TrackedDeadline, DueDate?> _datedWrong(DateReading reading, Said said) =>
      {
        for (final t in _named(said))
          if (_names(reading, t.deadline.due) &&
              (!_namesNothing(said) || t.lastMove != null))
            t: t.dateBeforeDisowned(said.message),
      };

  void _askRightDate(
    Map<TrackedDeadline, DueDate?> wrong,
    DateReading reading,
    Said said,
    String reason,
  ) {
    if (wrong.length > 1) {
      final before = wrong.values.nonNulls.toList()..sort();
      return _book.ask(
        said,
        QuestionKind.whichDeadline,
        [for (final t in wrong.keys) t.deadline.id],
        proposed: before.firstOrNull ?? reading.due,
        alternative: before.isEmpty ? null : reading.due,
      );
    }
    for (final MapEntry(key: known, value: old) in wrong.entries) {
      _book.mention(known, said, [reason]);
      if (old != null) return _deny(known, said, old);
      const kind = QuestionKind.conflict;
      _book.askDates(known, said, kind, {
        // It takes back no date that its sender gave before.
        ...?_book.questions.datesOf(known.deadline.id, kind),
        known.deadline.due,
      });
    }
  }

  void _deny(TrackedDeadline known, Said said, DueDate date) {
    if (_book.isUndone(known, said)) return;
    _book.askDates(known, said, QuestionKind.conflict, {
      date,
      known.deadline.due,
    });
    // The move said once more must not count as undisputed.
    known.addStated((
      message: said.message,
      before: known.deadline,
      date: date,
    ));
  }

  /// The cancelled deadlines [said] can be about, also those whose old date
  /// just passed: a denial may bring a new one.
  ///
  /// When it names no work, only a recent cancellation counts, and only if the
  /// text speaks of one or gives a date that no open deadline has. "Class is
  /// not cancelled" is about no work, and "cancelled, not postponed" does not
  /// deny its own cancellation. But "DBMS lab" may be the lab exam or record.
  List<TrackedDeadline> _denied(Said said) {
    final aboutClass = _deniesClassCancelled(said);
    final topic = said.clause.topic;
    final onlyClass = aboutClass && topic.kind == null && topic.number == null;
    if (onlyClass && !(namesSubject(topic) && _has('labWord', said))) {
      return const [];
    }
    final takesBack = !aboutClass && _has('cancel', said);
    final cancelled = [
      for (final t in _book.tracked.values)
        if (t.deadline.status == DeadlineStatus.cancelled &&
            !t.isDismissed &&
            couldName(topic, t.deadline.topic) &&
            !isLongPast(t.deadline, said.message.sentAt) &&
            (!onlyClass ||
                _isLabWork(t.deadline) && t.wasJustCancelled(said.message)) &&
            (takesBack || t.deadline.history.last.messageId != said.message.id))
          t,
    ];
    if (cancelled.isEmpty || !_namesNothing(said)) return cancelled;
    final reading = said.clause.date;
    final isAbout = _has('cancel', said)
        ? (Deadline _) => true
        : reading == null ||
              _named(said).any((t) => _names(reading, t.deadline.due))
        ? (Deadline _) => false
        : (Deadline d) => _names(reading, d.due);
    return [
      for (final t in cancelled)
        if (t.wasJustCancelled(said.message) && isAbout(t.deadline)) t,
    ];
  }

  /// Whether [said] denies that a class is cancelled: it names one, and no
  /// work, before the word itself. In "Sir told in class it is not cancelled"
  /// and "It is not cancelled, come to class" the class is only the place.
  bool _deniesClassCancelled(Said said) {
    final text = _lexicon.normalise(said.clause.text);
    final starts = [
      for (final word in _lexicon.words('cancel'))
        if (text.indexOf(word) case final at when at >= 0) at,
    ]..sort();
    if (starts.isEmpty) return false;
    final before = text.substring(0, starts.first).replaceAll(_inClass, '');
    return _classItself.hasMatch(before) &&
        !before.split(' ').any((word) => _lexicon.kindOf(word) != null);
  }

  void _askCancelled(List<TrackedDeadline> cancelled, Said said) {
    final date = said.clause.date?.due;
    if (cancelled.length == 1) {
      return _book.askDates(cancelled.single, said, QuestionKind.conflict, {
        ?date,
      });
    }
    _book.ask(said, QuestionKind.whichDeadline, [
      for (final t in cancelled) t.deadline.id,
    ], proposed: date);
  }

  /// The deadlines with [status] that [test] accepts and that have not passed.
  /// Dismissed ones only when asked for.
  List<TrackedDeadline> _current(
    Said said,
    bool Function(Deadline) test, {
    DeadlineStatus status = DeadlineStatus.open,
    bool isDismissed = false,
  }) => [
    for (final t in _book.tracked.values)
      if ((said.clause.type != MessageClass.newDeadline ||
              _edited.mayJoin(t, said)) &&
          t.deadline.status == status &&
          t.isDismissed == isDismissed &&
          test(t.deadline) &&
          !isLongPast(t.deadline, said.message.sentAt) &&
          !isPastDue(t.deadline, said.message.sentAt))
        t,
  ];

  /// Those that [test] accepts and the student may have dismissed. A message
  /// about a dismissed deadline is not about other work.
  List<TrackedDeadline> _currentOrDismissed(
    Said said,
    bool Function(Deadline) test,
  ) => [..._current(said, test), ..._current(said, test, isDismissed: true)];

  /// What [said] is about. A dismissed deadline still counts as one, or a
  /// change to it would move other work.
  MatchOutcome _match(Said said) {
    final outcome = _matchAmong(said, _book.tracked.values);
    if (outcome is! Ask) return outcome;
    bool isListed(TrackedDeadline t) => !t.isDismissed;
    final listed = [
      for (final c in outcome.candidates)
        if (isListed(_trackedOf(c))) c,
    ];
    if (listed.length == outcome.candidates.length) return outcome;
    return listed.isNotEmpty
        ? Ask(listed)
        : _matchAmong(said, _book.tracked.values.where(isListed));
  }

  MatchOutcome _matchAmong(Said said, Iterable<TrackedDeadline> known) =>
      matchChange(
        said.clause,
        said.message,
        [
          for (final t in known)
            if (!isLongPast(t.deadline, said.message.sentAt)) t.deadline,
        ],
        messagesSince: (d) => said.position - _book.tracked[d.id]!.mentionedAt,
      );

  TrackedDeadline _trackedOf(Candidate candidate) =>
      _book.tracked[candidate.deadline.id]!;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Whether "lab" can be short for [deadline].
bool _isLabWork(Deadline deadline) => const {
  TaskKind.exam,
  TaskKind.record,
  TaskKind.practical,
  TaskKind.viva,
}.contains(deadline.topic.kind);

/// Whether [due] is one of the dates [reading] may mean.
bool _names(DateReading reading, DueDate due) =>
    datesIn(reading).any((date) => agree(date, due));
