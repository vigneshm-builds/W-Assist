/// Finds dates and times in normalised message text.
library;

import 'lexicon.dart';
import 'model.dart';

/// One date found in a message.
class DateReading {
  final DueDate due;

  /// The other possible date when the text is ambiguous, always later than
  /// [due].
  final DueDate? alternative;

  /// Where the date and its time sit in the text that was read.
  final int start, end;

  const DateReading({
    required this.due,
    required this.alternative,
    required this.start,
    required this.end,
  });

  @override
  String toString() => 'DateReading($due, $alternative, $start-$end)';
}

/// A date in the text, before it is turned into a calendar day.
class _Date {
  final int start, end;

  /// The named day of the week, 1 for Monday, or null.
  final int? weekday;

  /// Whether "next" stood before the weekday.
  final bool next;

  /// The day itself, unless only a weekday was named.
  final DateTime? day;

  const _Date(
    this.start,
    this.end, {
    this.weekday,
    this.next = false,
    this.day,
  });
}

/// A time of day in the text. A null [minute] means the end of the day.
class _Time {
  final int start, end;
  final int? minute;

  const _Time(this.start, this.end, this.minute);
}

/// How far before sending a date without a year may fall, and how far after.
const _daysBack = 30, _daysAhead = 335;

const _ordinalEnding = r'(?:st|nd|rd|th)';

/// No number or word runs into the start of a match.
const _freshStart = r'(?<![\p{L}\p{N}]|\p{N}[/.:\-])';

/// No letter follows, other than a joined "ku".
const _noLetter = r'(?!(?!k?ku(?!\p{L}))\p{L})';

/// The number does not carry on.
const _freshEnd = '(?!\\p{N}|[/.:\\-]\\p{N})$_noLetter';

RegExp _regExp(String pattern) => RegExp(pattern, unicode: true);

/// Reads English and Tanglish dates and times.
class DateReader {
  final Lexicon _lexicon;
  final List<String> _weekdays, _months;
  final RegExp _numeric, _dayMonth, _monthDay, _ordinal;
  final RegExp _cueBefore, _cueAfter, _notAfterOrdinal, _weekday;
  final RegExp _time, _endOfDay, _link, _punctuation, _notDateBefore;
  final RegExp _extension, _countAfter;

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
        '(?:[\\-./][ \\t]*|${_any(_lexicon, 'dayOfMonth')}[ \\t]+)?'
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
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, 'ordinalCue')}[ \\t]+\$',
      ),
      _cueAfter = _regExp(
        '^[ \\t]*${_any(_lexicon, 'ordinalSuffixCue')}(?![\\p{L}\\p{N}])',
      ),
      _notAfterOrdinal = _regExp(
        '^[ \\t]+${_any(_lexicon, 'notAfterOrdinal')}(?![\\p{L}\\p{N}])',
      ),
      _weekday = _regExp(
        '(?<![\\p{L}\\p{N}])(?:(${_any(_lexicon, 'next')})[ \\t]+)?'
        '(${_any(_lexicon, 'weekdays')})(?![\\p{L}\\p{N}])',
      ),
      _time = _regExp(
        '$_freshStart(\\d{1,2})'
        '(?::(\\d{2})(?:[ \\t]*($suffix))?'
        '|\\.(\\d{2})[ \\t]*($suffix)'
        '|[ \\t]*($suffix))'
        '$_freshEnd',
      ),
      _endOfDay = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, 'endOfDay')}(?![\\p{L}\\p{N}])',
      ),
      _link = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, 'dateLink')}(?![\\p{L}\\p{N}])',
      ),
      _punctuation = _regExp(r'^[ \t,:()@\-–]*$'),
      _notDateBefore = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, 'notDate')}'
        r'[ \t.:#\-]*$',
      ),
      _countAfter = _regExp(
        '^[ \\t]*(?:(?:[\\-–/]|${_any(_lexicon, 'rangeWord')}(?!\\p{L}))[ \\t]*\\p{N}'
        '|${_any(_lexicon, 'countNoun')}(?![\\p{L}\\p{N}]))',
      ),
      _extension = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, 'extend')}'
        '(?:[ \\t]+${_any(_lexicon, 'extendFiller')})*'
        r'[ \t]+(\d{1,3})[ \t]*days?(?![\p{L}\p{N}])'
        r'|(?<!\p{N})(\d{1,3})[ \t]*days?'
        '(?:[ \\t]+${_any(_lexicon, 'extendFiller')})*'
        '[ \\t]+${_any(_lexicon, 'extend')}(?![\\p{L}\\p{N}])',
      );

  DateReader(Lexicon lexicon)
    : this._(
        lexicon,
        month: _any(lexicon, 'months'),
        suffix: 'a\\.m\\.?|p\\.m\\.?|am|pm|${_any(lexicon, 'clockWord')}',
      );

  /// The dates in [normalised], in text order, counted from [sentAt].
  List<DateReading> read(String normalised, DateTime sentAt) {
    final explicit = _explicitDates(normalised, sentAt);
    final times = _times(normalised);
    final dates = _fuse(normalised, [
      ..._weekdayNames(normalised),
      ..._relativeDays(normalised, sentAt),
    ], explicit);

    if (dates.isEmpty && explicit.isEmpty) return _bareTimes(times, sentAt);

    final readings = <DateReading>[];
    final unclaimed = [...times];
    for (final date in dates) {
      // An impossible date such as 31/2 has neither a day nor a weekday.
      if (date.day == null && date.weekday == null) continue;
      final time = _timeBeside(normalised, date, unclaimed);
      unclaimed.remove(time);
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

  /// The number of days in "extended by 2 days", or null.
  int? extendByDays(String normalised) {
    if (_lexicon.has('noExtension', normalised)) return null;
    final match = _extension.firstMatch(normalised);
    return match == null ? null : int.parse(match[1] ?? match[2]!);
  }

  /// Numeric, month-name and ordinal dates.
  List<_Date> _explicitDates(String text, DateTime sentAt) {
    final found = <_Date>[];
    void add(int start, int end, DateTime? day) {
      if (!found.any((d) => start < d.end && d.start < end)) {
        found.add(_Date(start, end, day: day));
      }
    }

    for (final m in _numeric.allMatches(text)) {
      if (_notDateBefore.hasMatch(text.substring(0, m.start))) continue;
      final month = int.parse(m[2] ?? m[5]!);
      final day = _calendarDay(int.parse(m[1]!), month, m[3] ?? m[6], sentAt);
      add(m.start, m.end, day);
    }

    final monthDays = _monthDay.allMatches(text).toList();
    for (final m in _dayMonth.allMatches(text)) {
      final month = _months.indexOf(m[2]!) + 1;
      final monthStart = text.indexOf(m[2]!, m.start);
      // In "assignment 2 january 9" the 2 numbers the assignment.
      // Unless what follows shows the later number counts something else.
      if (monthDays.any(
            (other) =>
                other.start == monthStart &&
                !_countAfter.hasMatch(text.substring(other.end)),
          ) &&
          _followsTaskWord(text, m.start)) {
        continue;
      }
      if (m[2] == 'may' && _isVerbMay(text, m.start, monthStart + 3)) {
        continue;
      }
      add(m.start, m.end, _calendarDay(int.parse(m[1]!), month, m[3], sentAt));
    }
    for (final m in monthDays) {
      final month = _months.indexOf(m[1]!) + 1;
      add(m.start, m.end, _calendarDay(int.parse(m[2]!), month, m[3], sentAt));
    }

    for (final m in _ordinal.allMatches(text)) {
      final after = text.substring(m.end);
      // "By 1st hour" numbers the hour, not the day.
      final cued =
          _cueAfter.hasMatch(after) ||
          (_cueBefore.hasMatch(text.substring(0, m.start)) &&
              !_notAfterOrdinal.hasMatch(after));
      final day = int.parse(m[1]!);
      if (cued && day >= 1 && day <= 31) {
        add(m.start, m.end, _nextDayOfMonth(day, sentAt));
      }
    }
    return found;
  }

  /// Whether the "may" after a number is the verb, as in "assignment 2 may
  /// change": nothing before the number marks a date and an ordinary word
  /// follows.
  bool _isVerbMay(String text, int numberStart, int mayEnd) {
    if (_cueBefore.hasMatch(text.substring(0, numberStart))) return false;
    final next = _regExp(r'^[ \t]+(\p{L}+)').firstMatch(text.substring(mayEnd));
    if (next == null) return false;
    return ![
      'dateLink',
      'weekdays',
      'endOfDay',
      'clockWord',
    ].any((category) => _lexicon.words(category).contains(next[1]));
  }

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

  /// The first such day of a month from the day of sending onwards.
  DateTime _nextDayOfMonth(int day, DateTime sentAt) {
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    for (var ahead = 0; ; ahead++) {
      final date = DateTime(sentAt.year, sentAt.month + ahead, day);
      if (date.day == day && !date.isBefore(today)) return date;
    }
  }

  List<_Date> _weekdayNames(String text) => [
    for (final m in _weekday.allMatches(text))
      _Date(
        m.start,
        m.end,
        weekday: _weekdays.indexOf(m[2]!) + 1,
        next: m[1] != null,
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
      final pattern = _regExp(
        '(?<![\\p{L}\\p{N}])${_any(_lexicon, category)}(?![\\p{L}\\p{N}])',
      );
      for (final m in pattern.allMatches(text)) {
        if (found.any((d) => m.start < d.end && d.start < m.end)) continue;
        final day = DateTime(sentAt.year, sentAt.month, sentAt.day + ahead);
        found.add(_Date(m.start, m.end, day: day));
      }
    }
    return found;
  }

  /// All dates in text order, a weekday and the date written beside it joined
  /// into one.
  List<_Date> _fuse(String text, List<_Date> named, List<_Date> explicit) {
    final loose = [...explicit];
    final dates = <_Date>[];
    for (final date in named) {
      final beside = date.weekday == null
          ? null
          : loose
                .where(
                  (other) =>
                      other.day != null &&
                      (_joined(text, date.end, other.start) ||
                          _joined(text, other.end, date.start)),
                )
                .firstOrNull;
      if (beside == null) {
        dates.add(date);
        continue;
      }
      loose.remove(beside);
      dates.add(
        _Date(
          date.start < beside.start ? date.start : beside.start,
          date.end > beside.end ? date.end : beside.end,
          weekday: date.weekday,
          next: date.next,
          day: beside.day,
        ),
      );
    }
    return [...dates, ...loose]..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Whether only linking words and punctuation lie between [from] and [to].
  bool _joined(String text, int from, int to) =>
      from <= to &&
      _punctuation.hasMatch(text.substring(from, to).replaceAll(_link, ''));

  /// Clock times and "end of day", in text order.
  List<_Time> _times(String text) {
    final found = <_Time>[
      for (final m in _endOfDay.allMatches(text)) _Time(m.start, m.end, null),
    ];
    for (final m in _time.allMatches(text)) {
      final minute = _minuteOfDay(
        int.parse(m[1]!),
        int.parse(m[2] ?? m[4] ?? '0'),
        m[3] ?? m[5] ?? m[6],
      );
      if (minute != null) found.add(_Time(m.start, m.end, minute));
    }
    return found..sort((a, b) => a.start.compareTo(b.start));
  }

  int? _minuteOfDay(int hour, int minute, String? suffix) {
    if (minute > 59) return null;
    final half = suffix?.replaceAll('.', '');
    if (half == 'am' || half == 'pm') {
      if (hour < 1 || hour > 12) return null;
      return (hour % 12 + (half == 'pm' ? 12 : 0)) * 60 + minute;
    }
    if (hour > 23) return null;
    // Class work is not due in the small hours: 1 to 7 is the afternoon.
    return (hour >= 1 && hour <= 7 ? hour + 12 : hour) * 60 + minute;
  }

  /// The time written just before [date], or else just after it.
  _Time? _timeBeside(String text, _Date date, List<_Time> times) =>
      times.where((t) => _joined(text, t.end, date.start)).lastOrNull ??
      times.where((t) => _joined(text, date.end, t.start)).firstOrNull;

  /// Times in a text with no date mean today, if still to come.
  List<DateReading> _bareTimes(List<_Time> times, DateTime sentAt) {
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    return [
      for (final time in times)
        if (time.minute == null || time.minute! > _minuteSent(sentAt))
          DateReading(
            due: DueDate(day: today, minuteOfDay: time.minute),
            alternative: null,
            start: time.start,
            end: time.end,
          ),
    ];
  }

  int _minuteSent(DateTime sentAt) => sentAt.hour * 60 + sentAt.minute;

  (DueDate, DueDate?) _resolve(_Date date, int? minute, DateTime sentAt) {
    DueDate due(DateTime day) => DueDate(day: day, minuteOfDay: minute);

    final day = date.day;
    final weekday = date.weekday;
    if (weekday == null) return (due(day!), null);
    if (day != null && day.weekday == weekday) return (due(day), null);

    DateTime ahead(int days) =>
        DateTime(sentAt.year, sentAt.month, sentAt.day + days);
    var delta = (weekday - sentAt.weekday) % 7;
    final bool twoWeeks;
    if (date.next) {
      if (delta == 0) delta = 7;
      // "Next" is only unclear while the coming one is still in this week.
      twoWeeks = sentAt.weekday + delta <= 7;
    } else {
      final passed =
          delta == 0 && minute != null && minute <= _minuteSent(sentAt);
      if (passed) delta = 7;
      twoWeeks = delta == 0;
    }
    final coming = due(ahead(delta));

    // The weekday and the date written beside it disagree.
    if (day != null) {
      final written = due(day);
      return coming.compareTo(written) < 0
          ? (coming, written)
          : (written, coming);
    }
    return (coming, twoWeeks ? due(ahead(delta + 7)) : null);
  }
}

/// A group matching any word of [category], longest first.
String _any(Lexicon lexicon, String category) {
  final words = [...lexicon.words(category)]
    ..sort((a, b) => b.length.compareTo(a.length));
  if (words.isEmpty) return r'(?!)';
  final any = words
      .map((w) => RegExp.escape(w).replaceAll(' ', r'[ \t]+'))
      .join('|');
  return '(?:$any)';
}
