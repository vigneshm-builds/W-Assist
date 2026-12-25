/// Finds dates and times in normalised message text.
///
/// Reading has four steps: find every expression that names a day, join the
/// neighbours that name the same day, give each day the time written beside
/// it, and only then turn it into a calendar date.
library;

import 'lexicon.dart';
import 'model.dart';

/// The minute of the day of [sentAt].
int minuteSent(DateTime sentAt) => sentAt.hour * 60 + sentAt.minute;

/// One date found in a message.
class DateReading {
  final DueDate due;

  /// The other possible date when the text is ambiguous, always later than
  /// [due].
  final DueDate? alternative;

  /// Where the date and its time sit in the text that was read.
  final int start, end;

  /// Whether the text gives only a time, so that the day is just the day it was
  /// sent. A deadline that is known already keeps its own day.
  final bool dayAssumed;

  const DateReading({
    required this.due,
    required this.alternative,
    required this.start,
    required this.end,
    this.dayAssumed = false,
  });

  @override
  String toString() => 'DateReading($due, $alternative, $start-$end)';
}

/// A date in the text, before it is turned into a calendar day. It may name a
/// day up to three ways: as written, relative to sending, and by weekday. With
/// none of them it is a date that must not be used, such as 31/2.
class _Date {
  final int start, end;

  /// A numeric, month-name or ordinal date.
  final DateTime? written;

  /// "Today", "tomorrow" or the day after.
  final DateTime? relative;

  /// The named day of the week, 1 for Monday.
  final int? weekday;

  /// Whether "next", or "next week", went with the weekday.
  final bool next, nextWeek;

  const _Date(
    this.start,
    this.end, {
    this.written,
    this.relative,
    this.weekday,
    this.next = false,
    this.nextWeek = false,
  });

  bool get isUnusable => written == null && relative == null && weekday == null;

  /// Whether [other] can name the same day in another way.
  bool canJoin(_Date other) =>
      !isUnusable &&
      !other.isUnusable &&
      (written == null || other.written == null) &&
      (relative == null || other.relative == null) &&
      (weekday == null || other.weekday == null);

  _Date join(_Date other) => _Date(
    start,
    other.end,
    written: written ?? other.written,
    relative: relative ?? other.relative,
    weekday: weekday ?? other.weekday,
    next: next || other.next,
    nextWeek: nextWeek || other.nextWeek,
  );
}

/// A time of day in the text. A null [minute] means the end of the day.
class _Time {
  final int start, end;
  final int? minute;

  const _Time(this.start, this.end, this.minute);
}

/// A part-of-day word beside a number, with the span of the two together.
typedef _Part = ({int start, int end, String category});

/// "2 days earlier" as the minutes that it is earlier, or the minute of the day
/// that "is at 3" probably means.
typedef TimeHint = ({int? minutesEarlier, int? minuteOfDay});

/// The lexicon categories of part-of-day words.
const _partsOfDay = ['morning', 'evening', 'night'];

/// How far before sending a date without a year may fall, and how far after.
const _daysBack = 30, _daysAhead = 335;

/// How far before sending the first day of a range may fall.
const _rangeDaysBack = 7;

const _ordinalEnding = r'(?:st|nd|rd|th)';

/// No number or word runs into the start of a match.
const _freshStart = r'(?<![\p{L}\p{N}]|\p{N}[/.:\-])';

/// No letter follows, other than a joined "ku" or "kulla".
const _noLetter = r'(?!(?!(?:k?ku|kulla)(?!\p{L}))\p{L})';

const _dashes = r'\-–—';

/// The number does not carry on.
const _freshEnd = '(?!\\p{N}|[/.:\\-]\\p{N})$_noLetter';

RegExp _regExp(String pattern) => RegExp(pattern, unicode: true);

/// A group matching any word of the [categories], longest first.
String _any(Lexicon lexicon, List<String> categories) {
  final words = [for (final c in categories) ...lexicon.words(c)]
    ..sort((a, b) => b.length.compareTo(a.length));
  if (words.isEmpty) return r'(?!)';
  final any = words
      .map((w) => RegExp.escape(w).replaceAll(' ', r'[ \t]+'))
      .join('|');
  return '(?:$any)';
}

/// A word of the [categories] standing on its own.
String _word(Lexicon lexicon, List<String> categories) =>
    '(?<![\\p{L}\\p{N}])${_any(lexicon, categories)}(?![\\p{L}\\p{N}])';

/// A word of the [categories] next in the text, after any [gap].
RegExp _leading(
  Lexicon lexicon,
  List<String> categories, {
  String gap = r'[ \t]+',
}) => _regExp('^$gap${_any(lexicon, categories)}(?![\\p{L}\\p{N}])');

/// Text within one sentence. The point in "2.1", "b.tech" or "rs. 500" does not
/// end it.
String _sameSentence(Lexicon lexicon) =>
    r'(?:[^.!?\n]|\.(?=\p{N})|(?<=(?<!\p{L})\p{L})\.(?=\p{L})'
    '|(?<=(?<![\\p{L}\\p{N}])${_any(lexicon, ['currency'])})'
    r'\.(?=[ \t]+\p{N}))*';

/// A weekday that may stand, bracketed or not, beside the "to" of a range.
String _weekdayAside(Lexicon lexicon) =>
    '(?:\\(?${_any(lexicon, ['weekdays'])}\\)?[ \\t,.]*)?';

/// A clock time or "end of day".
String _plainTime(Lexicon lexicon, String suffix) =>
    '(?<![\\p{L}\\p{N}])(?:\\d{1,2}(?:[:.]\\d{2}[ \\t]*(?:$suffix)?'
    '|[ \\t]*(?:$suffix))|${_any(lexicon, ['endOfDay'])})'
    '(?![\\p{L}\\p{N}])';

/// Times, parts of day and the words that link them.
String _linkedTime(Lexicon lexicon, String suffix) {
  final part = _any(lexicon, _partsOfDay);
  final number = '\\d{1,2}(?:[:.]\\d{2})?(?:[ \\t]*(?:$suffix))?';
  return '${_plainTime(lexicon, suffix)}'
      '|(?<![\\p{L}\\p{N}])(?:$part(?:[ \\t]*$number)?|$number[ \\t]*$part)'
      '(?![\\p{L}\\p{N}])'
      '|${_word(lexicon, ['timeLink'])}';
}

/// "1 hour", "2 days": groups for the digits, the number word and the unit.
String _amount(Lexicon lexicon) =>
    r'(?:(\d{1,3})[ \t]*|'
    '(${_any(lexicon, ['numberWord', 'oneWord'])})[ \\t]+)'
    '(days?|weeks?|${_any(lexicon, ['hour', 'minute'])})';

/// What stands between the days in "6 to 8 Jan" or "6, 7 and 8 Jan".
String _listSeparator(Lexicon lexicon) =>
    '(?:[ \\t]*[$_dashes&,][ \\t]*'
    '|[ \\t]+${_any(lexicon, ['rangeWord', 'listAnd'])}[ \\t]+)';

/// "2 days", "one week": groups for the digits, the number word and "week".
String _dayCount(Lexicon lexicon) =>
    r'(?:(?<!\p{N})(\d{1,3})[ \t]*|(?<![\p{L}\p{N}])'
    '(${_any(lexicon, ['numberWord', 'oneWord'])})[ \\t]+)(?:days?|(weeks?))';

/// Reads English and Tanglish dates and times.
class DateReader {
  final Lexicon _lexicon;
  final List<String> _weekdays, _months;
  final RegExp _soonerBy, _bareClock;
  final RegExp _numeric, _daysOfMonth, _dayMonth, _monthDay, _ordinal;
  final RegExp _cueBefore, _cueAfter, _notAfterOrdinal, _verbAfterMay;
  final RegExp _ordinalNounAfter, _dayCueBefore, _clauseEnd;
  final RegExp _weekday, _time, _endOfDay, _notDateBefore, _scoreAfter;
  final RegExp _link, _sameDateLink, _punctuation, _partBefore, _partAfter;
  final RegExp _refusedDay, _justBefore, _justAfter;
  final RegExp _extension, _earlierBy, _countAfter, _dateCueBefore;
  final RegExp _rangeAfter, _rangeGap, _fromBefore;
  final RegExp _timeAside,
      _linkedTimes,
      _rangeAsides,
      _moveBefore,
      _changeBefore,
      _moveFillers,
      _countedAfter;
  final RegExp _sentence,
      _deadline,
      _deadlineBefore,
      _deadlineLineBefore,
      _deadlineLink,
      _forAfter,
      _batchBefore,
      _separatorBefore,
      _countBefore,
      _listAfter;

  DateReader._(this._lexicon, {required String month, required String suffix})
    : _weekdays = _lexicon.words('weekdays'),
      _months = _lexicon.words('months'),
      _numeric = _regExp(
        '$_freshStart(\\d{1,2})'
        r'(?:/(\d{1,2})(?:/(\d{4}|\d{2}))?'
        r'|([\-.])(\d{1,2})\4(\d{4}|\d{2}))'
        '$_freshEnd',
      ),
      _dayMonth = _regExp(
        '$_freshStart(\\d{1,2})$_ordinalEnding?[ \\t]*'
        '(?:[\\-./][ \\t]*|${_any(_lexicon, ['dayOfMonth'])}[ \\t]+)?'
        '($month)(?!\\p{L})'
        r'(?:[ \t]*[\-./,]?[ \t]*(\d{4})(?!\p{N}))?',
      ),
      _daysOfMonth = _regExp(
        '$_freshStart(\\d{1,2}$_ordinalEnding?'
        '(?:${_listSeparator(_lexicon)}\\d{1,2}$_ordinalEnding?)*)'
        '(${_listSeparator(_lexicon)})(\\d{1,2})$_ordinalEnding?[ \\t]*'
        '(?:[\\-./][ \\t]*|${_any(_lexicon, ['dayOfMonth'])}[ \\t]+)?'
        '($month)(?!\\p{L})'
        r'(?:[ \t]*[\-./,]?[ \t]*(\d{4})(?!\p{N}))?',
      ),
      _monthDay = _regExp(
        '(?<![\\p{L}\\p{N}])($month)[ \\t]*(?:[\\-./][ \\t]*)?'
        '(\\d{1,2})$_ordinalEnding?'
        '(?!\\p{N}|[:.]\\p{N}|[ \\t]*(?:$suffix)(?!\\p{L}))$_noLetter'
        r'(?:,?[ \t]*(\d{4})(?!\p{N}))?',
      ),
      _ordinal = _regExp(
        '$_freshStart(\\d{1,2})$_ordinalEnding(?!\\p{N})$_noLetter',
      ),
      _cueBefore = _regExp(
        '(?<![\\p{L}\\p{N}])(${_any(_lexicon, ['ordinalCue'])})[ \\t]+'
        '(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _dateCueBefore = _regExp('${_word(_lexicon, ['dateCue'])}[ \\t]+\$'),
      _timeAside = _regExp(_plainTime(_lexicon, suffix)),
      _linkedTimes = _regExp(_linkedTime(_lexicon, suffix)),
      // All that may stand between the first date of a range and "to".
      _rangeAsides = _regExp(
        '${_linkedTime(_lexicon, suffix)}|[$_dashes;:=>→()@]',
      ),
      _moveBefore = _regExp(
        '${_word(_lexicon, ['rangeStart', 'change', 'postponed', 'dayMoved'])}'
        '${_sameSentence(_lexicon)}\$',
      ),
      _changeBefore = _regExp(
        '(${_word(_lexicon, ['change', 'postponed', 'dayMoved'])})[ \\t]+'
        '(?:${_any(_lexicon, ['rangeWord', 'upTo'])}[ \\t]+)?'
        '(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _moveFillers = _regExp(
        '${_linkedTime(_lexicon, suffix)}'
        '|${_word(_lexicon, ['moveFiller', 'weekdays'])}',
      ),
      _countedAfter = _leading(_lexicon, ['notDate', 'countNoun']),
      _sentence = _regExp('^${_sameSentence(_lexicon)}\$'),
      _deadline = _regExp(_word(_lexicon, ['deadlineCue'])),
      _deadlineBefore = _regExp(
        '${_word(_lexicon, ['deadlineCue'])}${_sameSentence(_lexicon)}\$',
      ),
      _deadlineLineBefore = _regExp(
        '${_word(_lexicon, ['deadlineCue'])}${_sameSentence(_lexicon)}'
        ':[ \\t$_dashes]*\\r?\\n[ \\t$_dashes]*'
        '(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _deadlineLink = _regExp(
        '(?:${_word(_lexicon, ['deadlineCue', 'deadlineLink'])}'
        '|:[ \\t]*[$_dashes]*)'
        '[ \\t]*(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _forAfter = _leading(_lexicon, ['dayFor']),
      _batchBefore = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, ['batchWord'])}[ \\t]*'
        '(?:\\d{1,2}|\\p{L})[ \\t]*[:$_dashes][ \\t]*\$',
      ),
      _separatorBefore = _regExp(
        '[,$_dashes][ \\t]*(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _countBefore = _regExp(
        '(?:${_word(_lexicon, ['countLink'])}'
        '|(?<!\\p{N})\\d{1,2}$_ordinalEnding[ \\t]*[,$_dashes&/])'
        '[ \\t]*(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _listAfter = _regExp(
        '^[ \\t]*[,$_dashes&/][ \\t]*(\\d{1,2})$_ordinalEnding'
        '(?:[ \\t]*(?:[,$_dashes&/]|${_any(_lexicon, ['countLink'])})'
        '[ \\t]*\\d{1,2}$_ordinalEnding)*',
      ),
      _rangeAfter = _regExp(
        '^[ \\t,]*${_weekdayAside(_lexicon)}'
        '${_any(_lexicon, ['rangeWord'])}(?![\\p{L}\\p{N}])',
      ),
      _rangeGap = _regExp(
        '^[ \\t,.)]*${_weekdayAside(_lexicon)}'
        '${_any(_lexicon, ['rangeWord'])}(?![\\p{L}\\p{N}])'
        '[ \\t,]*${_weekdayAside(_lexicon)}'
        '(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _fromBefore = _regExp(
        '${_word(_lexicon, ['rangeStart'])}[ \\t]+'
        '(?:${_any(_lexicon, ['weekdays'])}[ \\t,]+)?'
        '(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _cueAfter = _leading(_lexicon, ['ordinalSuffixCue'], gap: r'[ \t]*'),
      _notAfterOrdinal = _regExp(
        '^[ \\t]+${_any(_lexicon, ['notAfterOrdinal'])}(?:e?s)?'
        '(?![\\p{L}\\p{N}])',
      ),
      // Unlike the words above, these may follow an hour, as in "morning 10
      // hall 2", or a day, as in "by 10th term fees".
      _ordinalNounAfter = _regExp(
        '^[ \\t]+(?!${_any(_lexicon, ['hallTicket'])})'
        '${_any(_lexicon, ['ordinalNoun'])}(?:e?s)?(?![\\p{L}\\p{N}])',
      ),
      _dayCueBefore = _regExp(
        '${_word(_lexicon, ['ordinalNounCue'])}[ \\t]+'
        '(?:${_any(_lexicon, ['article'])}[ \\t]+)?\$',
      ),
      _clauseEnd = _regExp(
        '^(?![$_dashes]\\p{L})[ \\t]*(?![&/][ \\t]*\\p{L})'
        '(?:[^\\p{L}\\p{N} \\t]|\$'
        '|${_any(_lexicon, ['closingWord'])}(?![\\p{L}\\p{N}]))',
      ),
      _verbAfterMay = _leading(_lexicon, ['verbAfterMay']),
      _weekday = _regExp(
        '(?<![\\p{L}\\p{N}])'
        '(?:((?:${_any(_lexicon, ['past'])}[ \\t]+'
        '|${_any(_lexicon, ['pastWeek'])}[ \\t,]+))'
        '(?:${_any(_lexicon, ['weekLink'])}[ \\t]+)?'
        '|(${_any(_lexicon, ['nextWeek'])})[ \\t,]+'
        '(?:${_any(_lexicon, ['weekLink'])}[ \\t]+)?'
        '|(${_any(_lexicon, ['next'])})[ \\t]+)?'
        '(${_any(_lexicon, ['weekdays'])})'
        '(?:[ \\t,]+(?:${_any(_lexicon, ['weekLink'])}[ \\t]+)?'
        '(?:(${_any(_lexicon, ['nextWeek'])})'
        '|(${_any(_lexicon, ['pastWeek'])})))?'
        '(?![\\p{L}\\p{N}])',
      ),
      _time = _regExp(
        '$_freshStart(\\d{1,2})(?:([:.])(\\d{2}))?(?:[ \\t]*($suffix))?'
        '$_freshEnd',
      ),
      _endOfDay = _regExp(_word(_lexicon, ['endOfDay'])),
      _notDateBefore = _regExp(
        '${_word(_lexicon, ['notDate'])}'
        r'[ \t.:#\-]*$',
      ),
      _scoreAfter = _leading(_lexicon, [
        'scoreWord',
        'fractionNoun',
      ], gap: r'[ \t]*'),
      _link = _regExp(_word(_lexicon, ['dateLink'])),
      _sameDateLink = _regExp(_word(_lexicon, ['sameDateLink'])),
      _punctuation = _regExp(r'^[ \t,:()@\-–]*$'),
      _partBefore = _regExp(
        '(?<![\\p{L}\\p{N}])(${_any(_lexicon, _partsOfDay)})[ \\t]*\$',
      ),
      _partAfter = _regExp(
        '^[ \\t]*(${_any(_lexicon, _partsOfDay)})(?![\\p{L}\\p{N}])',
      ),
      _countAfter = _regExp(
        '^[ \\t]*(?:(?:[\\-–/]|${_any(_lexicon, ['rangeWord'])}(?!\\p{L}))'
        '[ \\t]*\\p{N}|${_any(_lexicon, ['countNoun'])}(?![\\p{L}\\p{N}]))',
      ),
      _soonerBy = _regExp(
        '(?<![\\p{L}\\p{N}])(?:(${_any(_lexicon, ['daysEarlier'])})'
        '(?:[ \\t]+${_any(_lexicon, ['extendFiller'])})*'
        '[ \\t]+${_amount(_lexicon)}|${_amount(_lexicon)}'
        '[ \\t]+${_any(_lexicon, ['earlierAfter'])})(?![\\p{L}\\p{N}])',
      ),
      _bareClock = _regExp(
        r'(?<![\p{L}\p{N}])at[ \t]+(\d{1,2})(?:[:.](\d{2}))?(?![\p{L}\p{N}])',
      ),
      _extension = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, ['extend'])}'
        '(?:[ \\t]+${_any(_lexicon, ['extendFiller'])})*'
        '[ \\t]+${_dayCount(_lexicon)}(?![\\p{L}\\p{N}])'
        '|${_dayCount(_lexicon)}(?:[ \\t]+${_any(_lexicon, ['extendFiller'])})*'
        '[ \\t]+${_any(_lexicon, ['extend'])}(?![\\p{L}\\p{N}])',
      ),
      _refusedDay = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, ['negation'])}[ \\t]+'
        '(?:\\p{L}+[ \\t]+){0,3}?'
        '${_any(_lexicon, ['refusable', 'change', 'postponed', 'extend'])}[ \\t]+'
        '${_any(_lexicon, ['rangeWord', 'upTo'])}[ \\t]+'
        '(?:${_any(_lexicon, ['article', 'beforeDay'])}[ \\t]+)*\$',
      ),
      _justBefore = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, ['justWord'])}[ \\t]+'
        '(?:${_any(_lexicon, ['dateLink', 'article'])}[ \\t]+)*\$',
      ),
      _justAfter = _regExp(
        '^[ \\t]+${_any(_lexicon, ['justWord'])}(?![\\p{L}\\p{N}])',
      ),
      _earlierBy = _regExp(
        '(?<![\\p{L}\\p{N}])(?:${_any(_lexicon, ['daysEarlier'])}'
        '(?:[ \\t]+${_any(_lexicon, ['extendFiller'])})*'
        '[ \\t]+${_dayCount(_lexicon)}|${_dayCount(_lexicon)}'
        '[ \\t]+${_any(_lexicon, ['daysEarlier'])})(?![\\p{L}\\p{N}])',
      );

  DateReader(Lexicon lexicon)
    : this._(
        lexicon,
        month: _any(lexicon, ['months']),
        suffix: 'a\\.m\\.?|p\\.m\\.?|am|pm|${_any(lexicon, ['clockWord'])}',
      );

  /// The dates in [normalised], in text order, counted from [sentAt].
  List<DateReading> read(String normalised, DateTime sentAt) {
    final named = [
      ..._weekdayNames(normalised),
      ..._relativeDays(normalised, sentAt),
    ];
    final written = _writtenDates(normalised, sentAt, named);
    final dates = _join(normalised, [...written, ...named]);
    final times = _times(normalised, written);
    if (dates.isEmpty) return _bareTimes(times, sentAt);

    final readings = <DateReading>[];
    for (final date in dates) {
      if (date.isUnusable) continue;
      final time = _timeBeside(normalised, date, times);
      times.remove(time);
      final (due, alternative) = _resolve(date, time?.minute, sentAt);
      readings.add(
        DateReading(
          due: due,
          alternative: alternative,
          start: time != null && time.start < date.start
              ? time.start
              : date.start,
          end: time != null && time.end > date.end ? time.end : date.end,
        ),
      );
    }
    return readings;
  }

  /// The time that a text without a date only hints at, or null.
  TimeHint? hint(String normalised) {
    for (final m in _soonerBy.allMatches(normalised)) {
      final isPreponed = m[1] != null;
      if (!isPreponed && !_saysOf(normalised, m)) continue;
      final digits = m[2] ?? m[5], word = m[3] ?? m[6];
      final unit = m[4] ?? m[7]!;
      final count = digits != null
          ? int.parse(digits)
          : _lexicon.words('oneWord').contains(word)
          ? 1
          : _lexicon.words('numberWord').indexOf(word!) + 1;
      final minutes = unit.startsWith('d')
          ? 24 * 60
          : unit.startsWith('w')
          ? 7 * 24 * 60
          : _lexicon.words('hour').contains(unit)
          ? 60
          : 1;
      return (minutesEarlier: count * minutes, minuteOfDay: null);
    }
    for (final m in _bareClock.allMatches(normalised)) {
      final hour = int.parse(m[1]!), minute = int.parse(m[2] ?? '0');
      if (hour < 1 || hour > 12 || minute > 59) continue;
      if (!_saysOf(normalised, m)) continue;
      final inDay = hour <= 7 ? hour + 12 : hour;
      return (minutesEarlier: null, minuteOfDay: inDay * 60 + minute);
    }
    return null;
  }

  /// Whether [match] is all that is said of a kind of work: "Quiz is at 3".
  bool _saysOf(String text, Match match) {
    final word = _regExp(r'(\p{L}+)[ \t]*$')
        .firstMatch(text.substring(0, match.start))?[1];
    return word != null &&
        (_lexicon.kindOf(word) != null ||
            _lexicon.words('linkingWord').contains(word)) &&
        _endsClause(text.substring(match.end));
  }

  /// The number of days in "extended by 2 days" or "by one week", or null.
  /// Below zero in "preponed by 2 days".
  int? extendByDays(String normalised) {
    if (_lexicon.has('noExtension', normalised)) return null;
    final later = _extension.firstMatch(normalised);
    final match = later ?? _earlierBy.firstMatch(normalised);
    if (match == null) return null;
    final digits = match[1] ?? match[4], word = match[2] ?? match[5];
    final count = digits != null
        ? int.parse(digits)
        : _lexicon.words('oneWord').contains(word)
        ? 1
        : _lexicon.words('numberWord').indexOf(word!) + 1;
    final days = (match[3] ?? match[6]) == null ? count : count * 7;
    return later == null ? -days : days;
  }

  /// The clock times in [normalised], in text order, with a day or without.
  List<({int start, int end, int minute})> clockTimes(String normalised) => [
    for (final t in _times(normalised, const []))
      if (t.minute != null) (start: t.start, end: t.end, minute: t.minute!),
  ];

  // Finding days.

  /// Numeric, month-name and ordinal dates. [named] are the weekdays and
  /// relative days of the same text.
  List<_Date> _writtenDates(String text, DateTime sentAt, List<_Date> named) {
    final found = <_Date>[];
    void add(int start, int end, DateTime? day) {
      if (!found.any((d) => start < d.end && d.start < end)) {
        found.add(_Date(start, end, written: day));
      }
    }

    for (final m in _numeric.allMatches(text)) {
      final year = m[3] ?? m[6];
      // A fraction, a score, a count or "24/7", unless a year shows it is a
      // date.
      if (_notDateBefore.hasMatch(text.substring(0, m.start)) ||
          (year == null &&
              (_scoreAfter.hasMatch(text.substring(m.end)) ||
                  _lexicon.words('notADate').contains(m[0])))) {
        continue;
      }
      final month = int.parse(m[2] ?? m[5]!);
      add(m.start, m.end, _calendarDay(int.parse(m[1]!), month, year, sentAt));
    }

    for (final m in _daysOfMonth.allMatches(text)) {
      final month = _months.indexOf(m[4]!) + 1;
      final days = _firstDays(text, m);
      for (final day in days) {
        final start = m.start + day.start;
        final date = _calendarDay(int.parse(day[0]!), month, m[5], sentAt);
        add(start, start + day[0]!.length, date);
      }
      if (days.isEmpty) continue;
      final last = m.start + m[1]!.length + m[2]!.length;
      add(last, m.end, _calendarDay(int.parse(m[3]!), month, m[5], sentAt));
    }

    final monthDays = _monthDay.allMatches(text).toList();
    for (final m in _dayMonth.allMatches(text)) {
      final month = _months.indexOf(m[2]!) + 1;
      final monthStart = text.indexOf(m[2]!, m.start);
      // In "assignment 2 january 9" the 2 numbers the assignment, unless what
      // follows shows that the later number counts something else.
      if (monthDays.any(
            (other) =>
                other.start == monthStart &&
                !_countAfter.hasMatch(text.substring(other.end)),
          ) &&
          _followsTaskWord(text, m.start)) {
        continue;
      }
      // "2 may not" is the verb, but "by 2 may submit" is the month.
      if (m[2] == 'may' &&
          _verbAfterMay.hasMatch(text.substring(monthStart + 'may'.length)) &&
          !_dateCueBefore.hasMatch(text.substring(0, m.start))) {
        continue;
      }
      add(m.start, m.end, _calendarDay(int.parse(m[1]!), month, m[3], sentAt));
    }
    for (final m in monthDays) {
      final month = _months.indexOf(m[1]!) + 1;
      add(m.start, m.end, _calendarDay(int.parse(m[2]!), month, m[3], sentAt));
    }

    // The dates so far name their month; an ordinal's is only worked out.
    final withMonth = [...found];
    for (final m in _ordinal.allMatches(text)) {
      final day = int.parse(m[1]!);
      if (day < 1 || day > 31) continue;
      final others = [...found, ...named];
      final first = _rangeFirst(text, m.start, others, sentAt);
      if (!_isDayOfMonth(
        text,
        m,
        named,
        others,
        sentAt,
        endsRange: first != null,
      )) {
        continue;
      }
      final before = text.substring(0, m.start);
      final change = _changeBefore.firstMatch(before);
      final startsRange =
          (_fromBefore.hasMatch(before) || change != null) &&
          _toFollows(text.substring(m.end));
      add(
        m.start,
        m.end,
        first != null
            ? _secondOfRange(day, first, sentAt)
            : startsRange
            ? _firstOfRange(text, m.end, day, found, sentAt)
            : _movedDay(text, change, day, withMonth, sentAt) ??
                  _nextDayOfMonth(day, sentAt),
      );
    }
    return found;
  }

  /// The day of the date in [dates] that "to" or "till" links to the number at
  /// [position], or null. A written date counts before a relative day, and
  /// either before a weekday.
  DateTime? _rangeFirst(
    String text,
    int position,
    List<_Date> dates,
    DateTime sentAt,
  ) {
    int rank(_Date date) => date.written != null
        ? 2
        : date.relative != null
        ? 1
        : 0;
    _Date? first;
    for (final date in dates) {
      if (date.isUnusable ||
          date.end > position ||
          !_isRangeGap(text, date.end, position)) {
        continue;
      }
      if (first == null || rank(date) > rank(first)) first = date;
    }
    return first == null ? null : _dayOf(first, sentAt);
  }

  DateTime _dayOf(_Date date, DateTime sentAt) =>
      date.written ?? date.relative ?? _comingWeekday(date, null, sentAt).$1;

  /// Whether only "to" or "till" lies between [start] and [end], times and
  /// punctuation apart. Unless something is said to move, only a plain time may
  /// intervene: "friday by 5 pm to 2nd group" names who gets the work.
  bool _isRangeGap(String text, int start, int end) {
    final gap = text.substring(start, end);
    // Most dates of a long message are lines apart.
    if (gap.contains('\n')) return false;
    bool matches(RegExp asides) =>
        _rangeGap.hasMatch(gap.replaceAll(asides, ' '));
    return matches(_timeAside) ||
        matches(_rangeAsides) && _moveBefore.hasMatch(text.substring(0, start));
  }

  /// Whether "to" or "till" comes next after a day that follows "from".
  bool _toFollows(String after) =>
      _rangeAfter.hasMatch(after.replaceAll(_rangeAsides, ' '));

  /// The first day of a range when it names no month: the month of the second
  /// if that names one. Otherwise the day nearest to sending, which may be up
  /// to [_rangeDaysBack] days ago.
  DateTime? _firstOfRange(
    String text,
    int end,
    int day,
    List<_Date> found,
    DateTime sentAt,
  ) {
    for (final date in found) {
      final second = date.written;
      if (second != null &&
          date.start >= end &&
          _isRangeGap(text, end, date.start)) {
        return _dayIn(second.year, second.month, day);
      }
    }
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    final earliest = DateTime(
      today.year,
      today.month,
      today.day - _rangeDaysBack,
    );
    for (final month in [today.month - 1, today.month]) {
      final date = _dayIn(today.year, month, day);
      if (date != null && !date.isBefore(earliest) && !date.isAfter(today)) {
        return date;
      }
    }
    return _nextDayOfMonth(day, sentAt);
  }

  /// The second day of a range when it names no month.
  DateTime? _secondOfRange(int day, DateTime first, DateTime sentAt) =>
      day > first.day
      ? _dayIn(first.year, first.month, day)
      : _nearestDayOfMonth(day, first, sentAt);

  /// The new [day] after a [change] word, counted from the last of [dates]
  /// before it in its sentence: "3rd february postponed to 5th". Null without
  /// either, or if that day does not exist or has gone by.
  DateTime? _movedDay(
    String text,
    Match? change,
    int day,
    List<_Date> dates,
    DateTime sentAt,
  ) {
    if (change == null) return null;
    _Date? last;
    for (final date in dates) {
      if (date.written != null &&
          date.end <= change.start &&
          (last == null || date.start > last.start)) {
        last = date;
      }
    }
    final old = last?.written;
    // In "exam on 10 february, class shifted to 12th" another thing moves.
    if (old == null || !_isMoveGap(text.substring(last!.end, change.start))) {
      return null;
    }
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    final word = change[1];
    if (_lexicon.words('movedLater').contains(word)) {
      final moved = _nextDayOfMonth(day, old);
      return moved.isBefore(today) ? null : moved;
    }
    final before = _lexicon.words('movedEarlier').contains(word);
    final moved = _dayIn(
      old.year,
      before && day >= old.day ? old.month - 1 : old.month,
      day,
    );
    return moved == null || moved.isBefore(today) ? null : moved;
  }

  /// Whether only times, weekdays and words such as "has been" lie between a
  /// date and the word that moves it.
  bool _isMoveGap(String gap) =>
      _sentence.hasMatch(gap) &&
      !_regExp(r'[\p{L}\p{N}]').hasMatch(gap.replaceAll(_moveFillers, ' '));

  /// The day in that month, or null if the month is too short.
  DateTime? _dayIn(int year, int month, int day) {
    final date = DateTime(year, month, day);
    return date.day == day ? date : null;
  }

  /// Whether an ordinal is a day of the month: marked by a word such as "by"
  /// or "ku", ending a range, or written beside a weekday. "By 1st hour"
  /// numbers the hour.
  bool _isDayOfMonth(
    String text,
    Match ordinal,
    List<_Date> named,
    List<_Date> others,
    DateTime sentAt, {
    required bool endsRange,
  }) {
    final after = text.substring(ordinal.end);
    if (_notAfterOrdinal.hasMatch(after)) return false;
    final before = text.substring(0, ordinal.start);
    final cue = _cueBefore.firstMatch(before)?[1];
    if (_ordinalNounAfter.hasMatch(after) && !_dayCueBefore.hasMatch(before)) {
      return false;
    }
    // "On 2nd assignment" numbers the assignment; "by 9th record" does not.
    if (_isKindNext(after) && !_lexicon.words('kindCue').contains(cue)) {
      return false;
    }
    if (endsRange || _cueAfter.hasMatch(after)) return true;
    if (_followsDeadline(text, ordinal, others, sentAt)) return true;
    // "Extended to 10th", or "Deadline:" on the line above.
    if ((_changeBefore.hasMatch(before) ||
            _startsDeadlineLine(before, others)) &&
        !_countedAfter.hasMatch(after)) {
      return true;
    }
    // "From 3rd" is a date only as the start of a range.
    if (cue != null &&
        (!_lexicon.words('rangeStart').contains(cue) || _toFollows(after))) {
      return true;
    }
    // In "friday, 2nd group monday" the 2nd is not the friday.
    if (_separatorBefore.hasMatch(before) && _countedAfter.hasMatch(after)) {
      return false;
    }
    if (_isDayOfTask(text, ordinal, others)) return true;
    return named.any(
      (day) =>
          day.weekday != null &&
          (_joined(text, day.end, ordinal.start, _sameDateLink) ||
              _joined(text, ordinal.end, day.start, _sameDateLink)),
    );
  }

  /// Whether [before] ends with a line such as "Last date for fees:", unless
  /// that line has its date, as in "Submission tomorrow in this order:".
  bool _startsDeadlineLine(String before, List<_Date> others) {
    final line = _deadlineLineBefore.firstMatch(before);
    return line != null &&
        !others.any(
          (date) =>
              !date.isUnusable &&
              date.start >= line.start &&
              date.end <= line.end,
        );
  }

  /// Whether an ordinal is the day of a "last date" or the like earlier in its
  /// sentence. In "last date for 2nd sem fees is 10th" the 10th follows "is",
  /// but the 2nd follows "for" and so numbers what comes after it.
  bool _followsDeadline(
    String text,
    Match ordinal,
    List<_Date> others,
    DateTime sentAt,
  ) {
    final before = text.substring(0, ordinal.start);
    final after = text.substring(ordinal.end);
    if (!_deadlineBefore.hasMatch(before) || _countBefore.hasMatch(before)) {
      return false;
    }
    if (_deadlineLink.hasMatch(before) || _forAfter.hasMatch(after)) {
      return true;
    }

    bool inSentence(int from, int to) =>
        from <= to && _sentence.hasMatch(text.substring(from, to));
    final dates = others.where((date) => !date.isUnusable);
    final cueDates = [
      for (final date in dates)
        if (date.end <= ordinal.start &&
            !_deadline.hasMatch(text.substring(date.end, ordinal.start)) &&
            inSentence(date.end, ordinal.start))
          date,
    ];
    final day = int.parse(ordinal[1]!);
    // "2nd-year" numbers the year as "2nd year" does.
    final numbersNoun = _numbersNoun(
      after.replaceFirst(_regExp('^[$_dashes]'), ' '),
    );
    // "10 january, 12th with fine" gives a second day, but "8 january, 2nd
    // part" does not.
    if (cueDates.isNotEmpty && _separatorBefore.hasMatch(before)) {
      return !numbersNoun &&
          cueDates.every((date) => day > _dayOf(date, sentAt).day);
    }
    final list = _countedList(day, after);
    if (list == null && _endsClause(after)) return true;

    // It may number the words after it, unless nothing else can be the day. In
    // "last date for fees 10th guys, exam on friday" the friday cannot, but in
    // "deadline for cse 2nd, 3rd year is friday" it can.
    final from = ordinal.end + (list?.end ?? 0);
    bool rivals(int start) =>
        inSentence(ordinal.end, start) &&
        (start < from || !text.substring(from, start).contains(','));
    return !numbersNoun &&
        cueDates.isEmpty &&
        !dates.any((date) => rivals(date.start)) &&
        !_ordinal
            .allMatches(text, ordinal.end)
            .any(
              (later) =>
                  rivals(later.start) &&
                  _deadlineLink.hasMatch(text.substring(0, later.start)) &&
                  !_numbersNoun(text.substring(later.end)),
            );
  }

  bool _numbersNoun(String after) =>
      _notAfterOrdinal.hasMatch(after) ||
      _ordinalNounAfter.hasMatch(after) ||
      _countedAfter.hasMatch(after);

  /// The rest of a list of counts that [day] starts, as in "2nd, 3rd year". In
  /// "10th, 2nd installment" the 10th starts none.
  Match? _countedList(int day, String after) {
    final list = _listAfter.firstMatch(after);
    return list != null &&
            int.parse(list[1]!) > day &&
            _numbersNoun(after.substring(list.end))
        ? list
        : null;
  }

  /// Whether no number, and no word but a time or a closing one such as "only"
  /// or "so", comes next. In "2nd-year" and "2nd & final year" one does.
  bool _endsClause(String after) => _clauseEnd.hasMatch(
    after.split('\n').first.replaceAll(_linkedTimes, ' '),
  );

  /// The days before the last one in [list], such as the 6 in "6 to 8 Jan".
  /// None when they number something, as in "quiz 2 - 8 Jan".
  List<RegExpMatch> _firstDays(String text, Match list) {
    final before = text.substring(0, list.start);
    final days = RegExp(r'\d+').allMatches(list[1]!).toList();
    final values = [
      for (final d in days) int.parse(d[0]!),
      int.parse(list[3]!),
    ];
    for (var i = 1; i < values.length; i++) {
      if (values[i - 1] < 1 || values[i - 1] >= values[i]) return const [];
    }
    final link = list[2]!.trim();
    if (link == ',' || _notDateBefore.hasMatch(before)) return const [];
    if (list[1]!.contains(RegExp('[a-z]'))) return days;
    final isDash = _regExp('^[$_dashes]\$').hasMatch(link);
    final isTight = isDash && link == list[2];
    final word = _regExp(r'(\p{L}+)[ \t.:]*$').firstMatch(before)?[1];
    final kind = word == null ? null : _lexicon.kindOf(word);
    // "Exam 6-8 Jan", but "assignment 2 till 8 Jan" and "exam 2 - 8 Jan".
    if (kind != null) {
      final mayNumber = isDash && !isTight || link == 'till';
      return heldOnce.contains(kind) && (!mayNumber || values.first > 3)
          ? days
          : const [];
    }
    return !isDash || isTight || _dateCueBefore.hasMatch(before)
        ? days
        : const [];
  }

  /// Whether the day of the month at [ordinal] stands right after a kind of
  /// work or a batch and ends what is said of it, as in "DBMS quiz 7th".
  bool _isDayOfTask(String text, Match ordinal, List<_Date> others) {
    final before = text.substring(0, ordinal.start);
    final after = text.substring(ordinal.end);
    if (!_endsClause(after) && !_forAfter.hasMatch(after)) return false;
    if (_batchBefore.hasMatch(before)) return true;
    final words = _regExp(r'(?:(\p{L}+)[ \t]+)?(\p{L}+)[ \t]*[:\-–—]?[ \t]*$')
        .firstMatch(before);
    if (words != null &&
        (_lexicon.kindOf(words[2]!) != null ||
            _lexicon.kindOf('${words[1]} ${words[2]}') != null)) {
      return true;
    }
    // "Viva 6th for batch 1, 7th for batch 2"
    return _forAfter.hasMatch(after) &&
        _separatorBefore.hasMatch(before) &&
        others.any(
          (d) =>
              d.written != null &&
              d.end <= ordinal.start &&
              d.written!.day < int.parse(ordinal[1]!) &&
              _sentence.hasMatch(text.substring(d.end, ordinal.start)),
        );
  }

  /// Whether a kind of work, such as "assignment" or "slip test", comes next.
  bool _isKindNext(String after) {
    final words = _regExp(r'^[ \t]+(\p{L}+)(?:[ \t]+(\p{L}+))?')
        .firstMatch(after);
    if (words == null) return false;
    return _lexicon.kindOf(words[1]!) != null ||
        _lexicon.kindOf('${words[1]} ${words[2]}') != null;
  }

  String? _wordAfter(String text) =>
      _regExp(r'^[ \t]*(\p{L}+)').firstMatch(text)?[1];

  /// Whether the number at [start] belongs to the word before it, as in
  /// "unit 3" or "assignment 2".
  bool _followsTaskWord(String text, int start) {
    final before = text.substring(0, start);
    final word = _regExp(r'(\p{L}+)[ \t.:#\-]*$').firstMatch(before)?[1];
    return _notDateBefore.hasMatch(before) ||
        (word != null && _lexicon.kindOf(word) != null);
  }

  /// The date for [day] and [month], or null if there is no such date. Without
  /// a [year], the one inside the window around [sentAt] is taken.
  DateTime? _calendarDay(int day, int month, String? year, DateTime sentAt) {
    DateTime? inYear(int y) {
      final date = DateTime(y, month, day);
      return date.month == month && date.day == day ? date : null;
    }

    if (year != null) {
      return inYear(int.parse(year) + (year.length == 2 ? 2000 : 0));
    }
    final first = DateTime(sentAt.year, sentAt.month, sentAt.day - _daysBack);
    final last = DateTime(sentAt.year, sentAt.month, sentAt.day + _daysAhead);
    for (var y = sentAt.year - 1; y <= sentAt.year + 1; y++) {
      final date = inYear(y);
      if (date != null && !date.isBefore(first) && !date.isAfter(last)) {
        return date;
      }
    }
    return null;
  }

  /// The such day of a month closest to [first], earlier or later, but not
  /// before the day of sending.
  DateTime _nearestDayOfMonth(int day, DateTime first, DateTime sentAt) {
    var date = _nextDayOfMonth(day, sentAt);
    while (date.isBefore(first)) {
      final later = _nextDayOfMonth(
        day,
        DateTime(date.year, date.month, date.day + 1),
      );
      if (later.difference(first).abs() >= date.difference(first).abs()) break;
      date = later;
    }
    return date;
  }

  /// The first such day of a month from the day of sending onwards.
  DateTime _nextDayOfMonth(int day, DateTime sentAt) {
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    for (var ahead = 0; ; ahead++) {
      final date = DateTime(sentAt.year, sentAt.month + ahead, day);
      if (date.day == day && !date.isBefore(today)) return date;
    }
  }

  /// Weekday names. One that has gone by, as in "last friday", is unusable.
  List<_Date> _weekdayNames(String text) => [
    for (final m in _weekday.allMatches(text))
      m[1] != null || m[6] != null
          ? _Date(m.start, m.end)
          : _Date(
              m.start,
              m.end,
              weekday: _weekdays.indexOf(m[4]!) + 1,
              next: m[3] != null,
              nextWeek: m[2] != null || m[5] != null,
            ),
  ];

  /// "Today", "tomorrow" and the day after.
  List<_Date> _relativeDays(String text, DateTime sentAt) {
    final found = <_Date>[];
    // Longest phrase first: "day after tomorrow" also holds "tomorrow".
    for (final (category, ahead) in [
      ('dayAfter', 2),
      ('tomorrow', 1),
      ('today', 0),
    ]) {
      for (final m in _regExp(_word(_lexicon, [category])).allMatches(text)) {
        if (found.any((d) => m.start < d.end && d.start < m.end)) continue;
        final day = DateTime(sentAt.year, sentAt.month, sentAt.day + ahead);
        found.add(_Date(m.start, m.end, relative: day));
      }
    }
    return found;
  }

  /// [dates] in text order, with neighbours that name one day in different
  /// ways joined, as in "tomorrow (friday)".
  List<_Date> _join(String text, List<_Date> dates) {
    final joined = <_Date>[];
    for (final date in dates..sort((a, b) => a.start.compareTo(b.start))) {
      final last = joined.lastOrNull;
      if (last != null &&
          last.canJoin(date) &&
          // "Not extended to 14 Jan, Thursday only" names two days.
          !(isOnlyDay(text, date.start, date.end) &&
              _refusedDay.hasMatch(text.substring(0, last.start))) &&
          _joined(text, last.end, date.start, _sameDateLink)) {
        joined.last = last.join(date);
      } else {
        joined.add(date);
      }
    }
    return joined;
  }

  /// Whether the day from [start] to [end] is the only one: "Thursday only".
  bool isOnlyDay(String text, int start, int end) =>
      _justAfter.hasMatch(text.substring(end)) ||
      _justBefore.hasMatch(text.substring(0, start));

  /// Whether only the words of [links] and punctuation lie between [from] and
  /// [to].
  bool _joined(String text, int from, int to, RegExp links) =>
      from <= to &&
      _punctuation.hasMatch(text.substring(from, to).replaceAll(links, ''));

  // Finding times.

  /// Clock times and "end of day", in text order.
  List<_Time> _times(String text, List<_Date> written) {
    final found = <_Time>[
      for (final m in _endOfDay.allMatches(text)) _Time(m.start, m.end, null),
    ];
    for (final m in _time.allMatches(text)) {
      // The 9 of "jan 9 night" is a day, not an hour.
      if (written.any((d) => m.start < d.end && d.start < m.end)) continue;
      final time = _clockTime(text, m);
      if (time != null) found.add(time);
    }
    return found..sort((a, b) => a.start.compareTo(b.start));
  }

  /// The time a number stands for, or null if it is not a time.
  _Time? _clockTime(String text, Match m) {
    final hour = int.parse(m[1]!);
    final separator = m[2];
    final minute = int.parse(m[3] ?? '0');
    final suffix = m[4]?.replaceAll('.', '');
    final part = _partBeside(text, m.start, m.end);

    if (suffix == null) {
      // Without am, pm or "manikku", "17:00" is a time and "9.30" is not,
      // unless a part of day says so.
      if (part == null && separator != ':') return null;
      // A bare number beside a part of day may be counting something.
      if (separator == null &&
          (hour < 1 || hour > 12 || _isCount(text, m.start, m.end))) {
        return null;
      }
    }
    if (minute > 59) return null;

    final start = part != null && part.start < m.start ? part.start : m.start;
    final end = part != null && part.end > m.end ? part.end : m.end;
    _Time at(int hourOfDay) => _Time(start, end, hourOfDay * 60 + minute);

    // "Night 12" is midnight: the end of that day.
    if (part?.category == 'night' && hour == 12 && suffix != 'pm') {
      return _Time(start, end, null);
    }
    if (suffix == 'am' || suffix == 'pm') {
      if (hour < 1 || hour > 12) return null;
      return at(hour % 12 + (suffix == 'pm' ? 12 : 0));
    }
    if (hour > 23) return null;
    if (part != null) {
      final afterNoon = part.category != 'morning' && hour >= 1 && hour < 12;
      return at(afterNoon ? hour + 12 : hour);
    }
    // Class work is not due in the small hours: 1 to 7 is the afternoon.
    return at(hour >= 1 && hour <= 7 ? hour + 12 : hour);
  }

  /// The part-of-day word just before or just after a number.
  _Part? _partBeside(String text, int start, int end) {
    String category(String word) =>
        _partsOfDay.firstWhere((c) => _lexicon.words(c).contains(word));

    final before = _partBefore.firstMatch(text.substring(0, start));
    if (before != null) {
      return (start: before.start, end: end, category: category(before[1]!));
    }
    final after = _partAfter.firstMatch(text.substring(end));
    if (after != null) {
      return (
        start: start,
        end: end + after.end,
        category: category(after[1]!),
      );
    }
    return null;
  }

  /// Whether the number counts or numbers something, as in "unit 5" or
  /// "2 hours".
  bool _isCount(String text, int start, int end) {
    if (_followsTaskWord(text, start)) return true;
    final word = _wordAfter(text.substring(end));
    return word != null &&
        (_lexicon.kindOf(word) != null ||
            _months.contains(word) ||
            _lexicon.words('countNoun').contains(word) ||
            _lexicon.words('notAfterOrdinal').contains(word));
  }

  // Turning days and times into dates.

  /// The time written just before [date], or else just after it.
  _Time? _timeBeside(String text, _Date date, List<_Time> times) =>
      times.where((t) => _joined(text, t.end, date.start, _link)).lastOrNull ??
      times.where((t) => _joined(text, date.end, t.start, _link)).firstOrNull;

  /// Times in a text with no date mean today, if still to come.
  List<DateReading> _bareTimes(List<_Time> times, DateTime sentAt) {
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    return [
      for (final time in times)
        if (time.minute == null || time.minute! > minuteSent(sentAt))
          DateReading(
            due: DueDate(day: today, minuteOfDay: time.minute),
            alternative: null,
            start: time.start,
            end: time.end,
            dayAssumed: time.minute != null,
          ),
    ];
  }

  /// A written date wins over a relative day, and either over a weekday. When
  /// they disagree the earliest is due and the latest the alternative.
  (DueDate, DueDate?) _resolve(_Date date, int? minute, DateTime sentAt) {
    DueDate due(DateTime day) => DueDate(day: day, minuteOfDay: minute);

    final named = date.written ?? date.relative;
    if (named == null) {
      final (coming, later) = _comingWeekday(date, minute, sentAt);
      return (due(coming), later == null ? null : due(later));
    }

    final days = [
      ?date.written,
      ?date.relative,
      if (date.weekday != null && date.weekday != named.weekday)
        _comingWeekday(date, minute, sentAt).$1,
    ]..sort();
    return (due(days.first), days.last == days.first ? null : due(days.last));
  }

  /// The day a weekday name means, and the other day it could mean.
  (DateTime, DateTime?) _comingWeekday(
    _Date date,
    int? minute,
    DateTime sentAt,
  ) {
    DateTime ahead(int days) =>
        DateTime(sentAt.year, sentAt.month, sentAt.day + days);
    final weekday = date.weekday!;
    // Weeks start on Monday.
    if (date.nextWeek) return (ahead(7 - sentAt.weekday + weekday), null);

    var delta = (weekday - sentAt.weekday) % 7;
    if (date.next) {
      if (delta == 0) delta = 7;
      // "Next" is only unclear while the coming one is still in this week.
      final thisWeek = sentAt.weekday + delta <= 7;
      return (ahead(delta), thisWeek ? ahead(delta + 7) : null);
    }
    if (delta != 0) return (ahead(delta), null);
    final passed = minute != null && minute <= minuteSent(sentAt);
    return passed ? (ahead(7), null) : (ahead(0), ahead(7));
  }
}
