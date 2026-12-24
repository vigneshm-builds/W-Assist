/// Tells which date of a clause is the one that counts and which is the one a
/// task is leaving.
library;

import 'clause_topic.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'lexicon.dart';
import 'model.dart';

class DateChooser {
  final TopicReader _topics;
  final RegExp _newCue, _targetAfter, _fromBefore, _oneAfter, _notBefore;
  final RegExp _weekday, _announced;

  DateChooser(Lexicon lexicon, this._topics)
    : _newCue = _before(lexicon, ['rangeWord', 'isNow'], ['article']),
      _targetAfter = unicodeRegExp(
        '^[ \\t]*${anyOf(lexicon.words('ordinalSuffixCue'))}$notBeforeWord',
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

  /// The dates of [piece], without the day on which news is to follow, as in
  /// "new date will be announced tomorrow".
  Iterable<DateReading> dates(Piece piece) => piece.dates.where(
    (d) => !_announced.hasMatch(piece.normalised.substring(0, d.start)),
  );

  /// Whether [piece] says that [date] is not the day.
  bool isDenied(Piece piece, DateReading date) =>
      _notBefore.hasMatch(piece.normalised.substring(0, date.start));

  /// The first date that is not denied.
  DateReading? first(Piece piece) =>
      dates(piece).where((d) => !isDenied(piece, d)).firstOrNull;

  /// The date a change moves to: the one after "to" or "is now", else the last
  /// that is not the old one. Dates before [turn] are old.
  DateReading? moved(Piece piece, int? turn) {
    DateReading? last, byPlace;
    for (final date in dates(piece)) {
      if (_newCue.hasMatch(piece.normalised.substring(0, date.start))) {
        return date;
      }
      if (_isMarkedOld(piece, date)) continue;
      if (_isPlacedOld(piece, date, turn)) {
        byPlace = date;
      } else {
        last = date;
      }
    }
    if (last != null) return last;
    // "Quiz is friday, changed from thursday".
    return piece.dates.any((d) => _isMarkedOld(piece, d)) ? byPlace : null;
  }

  /// The date a task leaves.
  DueDate? old(Piece piece, int? turn) {
    final chosen = moved(piece, turn);
    for (final date in dates(piece)) {
      if (date != chosen &&
          (_isMarkedOld(piece, date) || _isPlacedOld(piece, date, turn))) {
        return date.due;
      }
    }
    return null;
  }

  /// "From friday", "friday one", "not friday".
  bool _isMarkedOld(Piece piece, DateReading date) =>
      _fromBefore.hasMatch(piece.normalised.substring(0, date.start)) ||
      _oneAfter.hasMatch(piece.normalised.substring(date.end)) ||
      isDenied(piece, date);

  /// "Quiz on friday is postponed", "postponed friday's quiz to monday": a date
  /// before the change word or right before the topic says which one, unless
  /// "ku" makes it the target or, for the topic, it is the last of several.
  bool _isPlacedOld(Piece piece, DateReading date, int? turn) {
    final after = piece.normalised.substring(date.end);
    if (turn != null && date.end <= turn) return !_targetAfter.hasMatch(after);
    return (piece.dates.length == 1 || date != piece.dates.last) &&
        _topics.startsWithTopic(after);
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
