/// Tells which date of a clause is the one that counts and which is the one a
/// task is leaving.
library;

import 'dart:math';

import 'clause.dart';
import 'clause_action.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'lexicon.dart';
import 'model.dart';

final _comma = RegExp('[,;]');

class DateChooser {
  final TopicReader _topics;
  final DateReader _reader;
  final RegExp _newCue, _targetAfter, _fromBefore, _oneAfter, _notBefore;
  final RegExp _weekday,
      _announced,
      _reason,
      _earlier,
      _change,
      _cause,
      _causeFirst,
      _causeEnds,
      _offDay,
      _nounCause,
      _which,
      _andHeld,
      _willBe,
      _offWill;
  final Set<String> _links;
  final TargetMarks _marks;

  DateChooser(Lexicon lexicon, this._topics, this._reader)
    : _newCue = _before(lexicon, ['rangeWord', 'upTo', 'isNow'], ['article']),
      _targetAfter = unicodeRegExp(
        '^[ \\t]*${anyOf(wordsOf(lexicon, ['ordinalSuffixCue', 'untilAfter']))}'
        '$notBeforeWord',
      ),
      _fromBefore = _before(lexicon, ['rangeStart'], ['article']),
      _oneAfter = unicodeRegExp(
        '^[ \\t]+${anyOf(wordsOf(lexicon, ['oldDateMarker', 'isNow']))}'
        '$notBeforeWord',
      ),
      _notBefore = _before(lexicon, ['notWord'], ['dateLink', 'article']),
      _announced = unicodeRegExp(
        '$notAfterWord(?:will|be)[ \\t]+${anyOf(lexicon.words('announceWord'))}'
        '[ \\t]+(?:${anyOf(wordsOf(lexicon, ['dateLink', 'article']))}[ \\t]+)*\$',
      ),
      _earlier = wholeWord(lexicon.words('movedEarlier')),
      _reason = wholeWord(lexicon.words('reasonWord')),
      _change = wholeWord(
        wordsOf(lexicon, ['change', 'postponed', 'cancel', 'extend']),
      ),
      _cause = wholeWord(wordsOf(lexicon, ['reasonWord', 'causeWord'])),
      _causeFirst = opensWith(lexicon, 'reasonWord'),
      _causeEnds = _before(
        lexicon,
        ['reasonWord', 'causeWord'],
        ['article', 'dateLink'],
      ),
      _offDay = unicodeRegExp(
        "^(?:['’]?s)?[ \\t]+"
        '(?:${anyOf(wordsOf(lexicon, ['linkingWord', 'article', 'oneWord']))}'
        '[ \\t]+)*${anyOf(lexicon.words('offDay'))}$notBeforeWord',
      ),
      _nounCause = wholeWord(lexicon.words('nounCause')),
      _which = wholeWord(lexicon.words('whichWord')),
      _andHeld = _heldOn(lexicon, 'resultLink'),
      _willBe = _heldOn(lexicon, 'willWord'),
      _offWill = unicodeRegExp(
        '${anyOf(lexicon.words('offDay'))}[ \\t]+'
        '${anyOf(lexicon.words('willWord'))}$notBeforeWord',
      ),
      _links = singleWords(lexicon, const ['dateLink', 'article', 'beforeDay']),
      _marks = TargetMarks(lexicon),
      _weekday = unicodeRegExp(anyOf(lexicon.words('weekdays')));

  /// One of the [cues], then perhaps words of [between], right before a date.
  static RegExp _before(
    Lexicon lexicon,
    List<String> cues,
    List<String> between,
  ) => unicodeRegExp(
    '$notAfterWord${anyOf(wordsOf(lexicon, cues))}[ \\t]+'
    '(?:${anyOf(wordsOf(lexicon, between))}[ \\t]+)*\$',
  );

  /// "Will be on", "and conducted on the" right before a date, with a word of
  /// the category [first] in front.
  static RegExp _heldOn(Lexicon lexicon, String first) => unicodeRegExp(
    '$notAfterWord${anyOf(lexicon.words(first))}[ \\t]+'
    '(?:${anyOf(wordsOf(lexicon, ['itIs', 'taskPronoun']))}[ \\t]+)?'
    '(?:${anyOf(wordsOf(lexicon, ['heldWord', 'linkingWord']))}[ \\t]+)+'
    '(?:${anyOf(wordsOf(lexicon, ['dateLink', 'article']))}[ \\t]+)*\$',
  );

  /// The dates of [piece], without the day on which news is to follow, as in
  /// "new date will be announced tomorrow", and without the day of a reason
  /// as in "as tomorrow is holiday quiz is moved to thursday" and "postponed
  /// due to holiday tomorrow".
  Iterable<DateReading> dates(Piece piece) => piece.dates.where(
    (d) =>
        !_announced.hasMatch(piece.normalised.substring(0, d.start)) &&
        !_isReason(piece, d) &&
        !_isReasonBeside(piece, d),
  );

  /// Whether a change in [piece] gives its reason with a day.
  bool hasReasonDay(Piece piece) =>
      piece.dates.any((d) => _isReasonBeside(piece, d));

  /// Whether [date] stands after a word such as "due to" and at least one word
  /// more, with no comma between them and no mark that it is the new day, and
  /// that reason comes after a change or opens a sentence about one. "Postponed
  /// due to friday" keeps its day, "due to friday holiday" has none.
  bool _isReasonBeside(Piece piece, DateReading date) {
    final before = piece.normalised.substring(0, date.start);
    final change = _change.firstMatch(before);
    final after = piece.normalised.substring(date.end);
    // Before the marks, as "due to" ends in one.
    final off = _offDay.hasMatch(after) && _causeEnds.hasMatch(before);
    if (!off && _marks.on(piece, date, change: change?[0] ?? '')) return false;
    if (change == null) {
      if (!_causeFirst.hasMatch(before) ||
          _topics.kindWords(before).isNotEmpty ||
          _topics.kindWords(after).isEmpty ||
          !_change.hasMatch(after)) {
        return false;
      }
    }
    if (off) return true;
    final from = max(
      change?.end ?? 0,
      before.lastIndexOf(_comma, date.start) + 1,
    );
    final at = before.lastIndexOf(_cause);
    final cause = at < from ? null : _cause.matchAsPrefix(before, at);
    return cause != null &&
        !(change != null && _isNewAfter(before, cause)) &&
        word
            .allMatches(before, cause.end)
            .any(
              (w) =>
                  !_links.contains(w[0]) &&
                  !piece.dates.any((d) => d.start <= w.start && w.end <= d.end),
            );
  }

  /// Whether the date after [before] is the new day although the [cause] of
  /// the change stands between: "postponed due to rain and will be on friday".
  /// In "because holiday will be on friday" it is the day of the reason.
  bool _isNewAfter(String before, Match cause) {
    final reason = before.substring(cause.end);
    return _andHeld.hasMatch(reason) ||
        _nounCause.hasMatch(cause[0]!) &&
            _willBe.hasMatch(reason) &&
            !_which.hasMatch(reason) &&
            !_offWill.hasMatch(reason) &&
            _topics.kindWords(reason).isEmpty;
  }

  bool _isReason(Piece piece, DateReading date) {
    final text = piece.normalised;
    final word = _reason.firstMatch(text.substring(0, date.start));
    return word != null &&
        _topics.kindWords(text.substring(0, date.start)).isEmpty &&
        piece.dates.any((d) {
          return d.start >= date.end &&
              !_isMarkedOld(piece, d) &&
              _topics.kindWords(text.substring(date.end, d.start)).isNotEmpty;
        });
  }

  /// Whether [piece] says that [date] is not the day.
  bool isDenied(Piece piece, DateReading date) =>
      _notBefore.hasMatch(piece.normalised.substring(0, date.start));

  /// The first date that is not denied.
  DateReading? first(Piece piece) =>
      dates(piece).where((d) => !isDenied(piece, d)).firstOrNull;

  /// The day that stays when a change is refused: Thursday in "not extended to
  /// 14 Jan, Thursday only".
  DateReading? kept(Piece piece) =>
      dates(piece)
          .skip(1)
          .where((d) => _reader.isOnlyDay(piece.normalised, d.start, d.end))
          .firstOrNull ??
      first(piece);

  /// The date a change moves to and the one the task leaves. The new one is
  /// the date after "to" or "is now", else the last that is not the old one.
  ({DateReading? date, DueDate? old}) change(Piece piece, ClauseAction action) {
    final date = _moved(piece, action);
    if (date == null) return (date: null, old: _old(piece, null, action.turn));
    final chosen = piece.dates.firstWhere((d) => d.start == date.start);
    final old = _old(piece, chosen, action.turn);
    // "Today preponed to thursday": the task cannot be leaving an earlier day.
    final wrongWay =
        old != null &&
        old.day.isBefore(date.due.day) &&
        _earlier.hasMatch(piece.normalised);
    return (date: date, old: wrongWay ? null : old);
  }

  DateReading? _moved(Piece piece, ClauseAction action) {
    final turn = action.turn;
    final counted = _reader.extendByDays(piece.normalised) != null;
    DateReading? last, left;
    var marked = false;
    for (final date in dates(piece)) {
      final leads = turn != null && date.end <= turn;
      final cued = _newCue.hasMatch(piece.normalised.substring(0, date.start));
      if (cued && !leads) return date;
      if (_isMarkedOld(piece, date)) {
        marked = true;
      } else if (leads
          ? !counted && (cued || _isTarget(piece, date))
          : !_saysWhich(piece, date)) {
        last = date;
      } else if (!leads || !_isDayOfDoing(piece, date, turn)) {
        left = date;
      }
    }
    // "Quiz tomorrow changed to 2 pm": the day stays.
    if (turn != null && piece.dates.every((d) => d.end <= turn)) {
      final stays = last ?? left;
      final minute = stays == null ? null : _newTime(piece, turn);
      if (minute != null) return _at(stays!, minute);
    }
    if (last != null) return last;
    // "Quiz friday moved due to holiday monday" may be leaving friday.
    if (hasReasonDay(piece)) return null;
    // "Quiz is friday, changed from thursday", "assignment friday extended".
    return marked || !counted && !action.postpones ? left : null;
  }

  DueDate? _old(Piece piece, DateReading? chosen, int? turn) =>
      dates(piece)
          .where(
            (d) =>
                d != chosen &&
                (_isMarkedOld(piece, d) ||
                    (turn != null && d.end <= turn
                        ? !_isDayOfDoing(piece, d, turn)
                        : _saysWhich(piece, d))),
          )
          .firstOrNull
          ?.due;

  /// "From friday", "friday one", "not friday".
  bool _isMarkedOld(Piece piece, DateReading date) =>
      _fromBefore.hasMatch(piece.normalised.substring(0, date.start)) ||
      _oneAfter.hasMatch(piece.normalised.substring(date.end)) ||
      isDenied(piece, date);

  /// "Friday ku", "friday varaikum": the target, even before the change word.
  bool _isTarget(Piece piece, DateReading date) =>
      _targetAfter.hasMatch(piece.normalised.substring(date.end));

  /// "Postponed friday's quiz to monday": a date right before the topic says
  /// which one, unless it is the last of several.
  bool _saysWhich(Piece piece, DateReading date) =>
      (piece.dates.length == 1 || date != piece.dates.last) &&
      _topics.startsWithTopic(piece.normalised.substring(date.end));

  /// "Today sir postponed the quiz to friday": with the task only after the
  /// change word, a day before it is when that was done.
  bool _isDayOfDoing(Piece piece, DateReading date, int turn) {
    final text = piece.normalised;
    return _topics.kindWords(text.substring(0, turn)).isEmpty &&
        _topics.kindWords(text.substring(turn)).isNotEmpty &&
        !_topics.startsWithTopic(text.substring(date.end));
  }

  /// The clock time after the change word at [turn]: the one after "to", else
  /// the last.
  int? _newTime(Piece piece, int turn) {
    final text = piece.normalised;
    final times = _reader.clockTimes(text).where((t) => t.start >= turn);
    return (_cued(text, times) ?? times.lastOrNull)?.minute;
  }

  ({int start, int end, int minute})? _cued(
    String text,
    Iterable<({int start, int end, int minute})> times,
  ) => times
      .where((t) => _newCue.hasMatch(text.substring(0, t.start)))
      .firstOrNull;

  /// Gives the refusals from [start] on in [clauses] the day in [piece], as in
  /// "not extended to 14 Jan. Thursday only". False without such a refusal.
  bool keepDay(List<Clause> clauses, int start, Piece piece) {
    final date = first(piece);
    if (date == null ||
        !_reader.isOnlyDay(piece.normalised, date.start, date.end)) {
      return false;
    }
    var found = false;
    for (var i = start; i < clauses.length; i++) {
      final clause = clauses[i];
      if (clause.type != MessageClass.confirmation) continue;
      found = true;
      clauses[i] = Clause(
        type: clause.type,
        topic: clause.topic,
        date: date,
        oldDate: clause.oldDate,
        extendByDays: null,
        text: '${clause.text}. ${piece.text}',
      );
    }
    return found;
  }

  /// The task that [off] calls off or postpones, moved to the day in [piece].
  Clause moved(Clause off, Piece piece, String text, DateTime sentAt) {
    final old = off.oldDate;
    final date = afterOld(piece, first(piece), old, sentAt);
    return Clause(
      type: MessageClass.change,
      topic: off.topic,
      date: date,
      oldDate: old?.day == date?.due.day ? null : old,
      extendByDays: null,
      text: text,
    );
  }

  static DateReading _at(DateReading date, int minute) {
    DueDate at(DueDate due) => DueDate(day: due.day, minuteOfDay: minute);
    final other = date.alternative;
    return DateReading(
      due: at(date.due),
      alternative: other == null ? null : at(other),
      start: date.start,
      end: date.end,
      dayAssumed: date.dayAssumed,
    );
  }

  /// Whether [piece] has a clock time but names no day, so that its date, if
  /// it has one, only means today.
  bool hasOnlyTime(Piece piece) {
    final times = _reader.clockTimes(piece.normalised);
    return times.isNotEmpty &&
        piece.dates.every(
          (d) => times.any((t) => t.start == d.start && t.end == d.end),
        );
  }

  /// [day] with the clock time of [part], if that names one and no day.
  Piece withTimeOf(Piece part, Piece day) {
    final date = first(day);
    if (date == null || !hasOnlyTime(part)) return day;
    // "Quiz 10 am to 11 am" starts at ten; "changed from 10 am to 2 pm" does
    // not.
    final times = _reader.clockTimes(part.normalised);
    final from = _fromBefore.hasMatch(
      part.normalised.substring(0, times.first.start),
    );
    final time = from ? _cued(part.normalised, times) : null;
    return (
      text: day.text,
      normalised: day.normalised,
      dates: [_at(date, (time ?? times.first).minute)],
    );
  }

  /// The change in [piece] as if its new day were its only one, if it has one.
  Piece? newDay(Piece piece, ClauseAction action, DateTime sentAt) {
    final (:date, :old) = change(piece, action);
    final day = afterOld(piece, date, old, sentAt);
    return day == null || hasOnlyTime(piece)
        ? null
        : (text: piece.text, normalised: piece.normalised, dates: [day]);
  }

  /// "Friday quiz moved to Monday", sent on a Monday: the new day cannot be
  /// today, so it is the first Monday after the old date.
  DateReading? afterOld(
    Piece piece,
    DateReading? date,
    DueDate? old,
    DateTime sentAt,
  ) {
    if (date == null || old == null || !old.day.isAfter(date.due.day)) {
      return date;
    }
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    final words = piece.normalised.substring(date.start, date.end);
    if (date.due.day != today || !_weekday.hasMatch(words)) return date;
    final gap = (date.due.day.weekday - old.day.weekday) % 7;
    final day = DateTime(
      old.day.year,
      old.day.month,
      old.day.day + (gap == 0 ? 7 : gap),
    );
    return DateReading(
      due: DueDate(day: day, minuteOfDay: date.due.minuteOfDay),
      alternative: null,
      start: date.start,
      end: date.end,
    );
  }
}
