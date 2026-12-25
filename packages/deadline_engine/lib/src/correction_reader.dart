/// Reads messages that only put a date right, such as "Sorry, its 7 Jan".
library;

import 'clause.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'lexicon.dart';

/// Stands for a date. A letter that no word has.
const _date = '\u01c2';

/// No correction is longer, and it keeps the patterns quick.
const _longest = 160;

final _ordinalOnly = unicodeRegExp(
  '$notAfterWord(?=\\d{1,2}(?:st|nd|rd|th)$notBeforeWord)',
);

/// "*7 Jan" or "7 Jan*", but not a list's "* 7 Jan".
final _starred = unicodeRegExp(r'^\s*(?:\*[^\s*]|[^*]*[^\s*]\*\s*$)');

final _pause = RegExp(r'[,;.!\n\-–—(]');

/// "Date is 7 Jan"
final _dateIs = RegExp(r'\bdate is\b');

/// The number in "not 8, 7 Jan".
final _notNumber = RegExp(
  r'^(?:no,? )?not \d{1,2}(?:st|nd|rd|th)?[, ]+(?=(?:its |on )*\d{1,2}(?!\d))',
);

class CorrectionReader {
  final Lexicon _lexicon;
  final DateReader _dates;

  /// A whole text with nothing but dates and the words beside them, and one
  /// that only starts so.
  final RegExp _only, _start;

  /// Whether a text names a subject or a kind of work.
  final bool Function(String text) namesWork;

  /// What says that a date before was wrong, and the words that say so without
  /// an apology.
  final RegExp _sorry, _no, _itIs, _wrong;

  CorrectionReader(Lexicon lexicon, DateReader dates, {required this.namesWork})
    : _lexicon = lexicon,
      _dates = dates,
      _sorry = wholeWord(wordsOf(lexicon, _sorryWords)),
      _no = wholeWord(wordsOf(lexicon, ['noWord', 'nope'])),
      _itIs = wholeWord(lexicon.words('itIs')),
      _wrong = wholeWord(lexicon.words('wrongWord')),
      _only = _onlyDates(lexicon, end: ''),
      _start = _onlyDates(lexicon, end: r'(?<rest>[^]+)');

  static RegExp _onlyDates(Lexicon lexicon, {required String end}) {
    String beside(List<String> categories) =>
        '(?:[^\\p{L}\\p{M}\\p{N}]|$notAfterWord'
        '${anyOf(wordsOf(lexicon, [...categories, 'vocative', 'wholeClass']))}'
        '$notBeforeWord)*';
    final before = beside(const [
      ..._sorryWords,
      'noWord',
      'replyWord',
      'itIs',
      'submit',
      'deadlineCue',
      'dateLink',
      'linkingWord',
      'article',
      'dateNoun',
    ]);
    final after = beside(const [
      'correctionWord',
      'onlyWord',
      'itself',
      'afterDay',
    ]);
    final not =
        '${anyOf(lexicon.words('notWord'))}$notBeforeWord'
        '${beside(const ['dateLink', 'article'])}$_date';
    return unicodeRegExp(
      '^$before(?:(?<first>$not)$before)?$_date'
      '$after(?:$notAfterWord(?<last>$not)$after)?$end\$',
    );
  }

  static const _sorryWords = ['correctionWord', 'retraction', 'wrongWord'];

  /// What [sentence] of [message] puts right in the [clauses] before it. After
  /// "DBMS quiz friday. That is wrong." the date is for the quiz.
  List<Clause> after(
    List<Clause> clauses,
    String sentence,
    String message,
    DateTime sentAt,
  ) {
    if (clauses.isEmpty) return const [];
    final isTakenBack = clauses.last.disownsDay;
    final correction = read(
      sentence,
      sentAt,
      message: message,
      isPart: !isTakenBack,
    );
    if (correction == null) return const [];
    if (!isTakenBack || isEmptyTopic(clauses.last.topic)) return [correction];
    return [
      for (final clause in clauses.reversed.takeWhile((c) => c.disownsDay))
        correction.copyWith(topic: clause.topic, isCorrection: false),
    ];
  }

  /// The correction that [text], some or all of [message], is, or null. With
  /// [isPart] it stands beside other news, and then "its friday" may be about
  /// that.
  Clause? read(
    String text,
    DateTime sentAt, {
    required String message,
    bool isPart = false,
  }) {
    if (text.length > _longest || text.contains('?')) return null;
    var normalised = _lexicon
        .normalise(straightApostrophes(text))
        .replaceAll(spaces, ' ')
        .replaceFirst(_notNumber, 'no ');
    // Two stars make a text bold.
    final isStarred =
        _starred.hasMatch(text) && '*'.allMatches(message).length == 1;
    final isSorry = isStarred || _sorry.hasMatch(normalised);
    var dates = _dates.read(normalised, sentAt);
    if (dates.isEmpty) {
      // "Sorry guys 7th", or "Sorry, 3 pm" when that is over today.
      normalised = normalised.replaceAll(_ordinalOnly, 'on ');
      dates = _dates.read(
        normalised,
        DateTime(sentAt.year, sentAt.month, sentAt.day),
      );
    }
    if (dates.isEmpty) return null;

    var bare = normalised;
    for (final date in dates.reversed) {
      bare = bare.replaceRange(date.start, date.end, _date);
    }
    final whole = dates.length > 2 ? null : _only.firstMatch(bare);
    final match = whole ?? _start.firstMatch(bare);
    if (match == null) return null;
    var isUnsure = false;
    if (whole == null) {
      final rest = match.namedGroup('rest')!;
      final opening = bare.substring(0, bare.length - rest.length);
      if (namesWork(rest)) return null;

      final isApart = _pause.hasMatch(
        opening.substring(opening.lastIndexOf(_date)),
      );
      final isWrong =
          _wrong.hasMatch(opening) || match.namedGroup('last') != null;
      final isPlain = _itIs.hasMatch(opening) || isWrong;
      final isSorryHere = _sorry.hasMatch(opening);
      // "Sorry thursday I am going home" and "Its monday so late da" correct
      // nothing.
      if (isSorryHere || isWrong ? !isApart && !isPlain : !isApart) return null;
      isUnsure = !isSorryHere && !isWrong || !isApart || !isPlain;
    }
    final isFirstWrong = match.namedGroup('first') != null;
    final isLastWrong = match.namedGroup('last') != null;
    if (isFirstWrong && isLastWrong) return null;
    final date = isFirstWrong ? dates.last : dates.first;
    final wrong = isFirstWrong || isLastWrong
        ? (isFirstWrong ? dates.first : dates.last).due
        : null;
    if (!isSorry && wrong == null) {
      if (isPart || date.dayAssumed) return null;
      if (!_no.hasMatch(bare)) {
        // "Its monday", said on a Monday, is small talk.
        final isToday =
            date.due.day == DateTime(sentAt.year, sentAt.month, sentAt.day) &&
            !_lexicon.has('today', normalised);
        if (isToday || !_itIs.hasMatch(bare) && !_dateIs.hasMatch(bare)) {
          return null;
        }
      }
    }
    return Clause(
      type: MessageClass.change,
      topic: noTopic,
      date: date,
      oldDate: wrong,
      extendByDays: null,
      text: text.trim(),
      isCorrection: true,
      isUnsure: isUnsure,
    );
  }
}
