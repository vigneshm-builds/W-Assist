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

class CorrectionReader {
  final Lexicon _lexicon;
  final DateReader _dates;

  /// A whole text with nothing but dates and the words beside them.
  final RegExp _only;

  /// What says that a date before was wrong, and the words that say so without
  /// an apology.
  final RegExp _sorry, _no, _itIs;

  CorrectionReader(Lexicon lexicon, DateReader dates)
    : _lexicon = lexicon,
      _dates = dates,
      _sorry = wholeWord(wordsOf(lexicon, _sorryWords)),
      _no = wholeWord(wordsOf(lexicon, ['noWord', 'nope'])),
      _itIs = wholeWord(lexicon.words('itIs')),
      _only = _onlyDates(lexicon);

  static RegExp _onlyDates(Lexicon lexicon) {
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
    final after = beside(const ['correctionWord', 'onlyWord', 'itself']);
    final not =
        '${anyOf(lexicon.words('notWord'))}$notBeforeWord'
        '${beside(const ['dateLink', 'article'])}$_date';
    return unicodeRegExp(
      '^$before(?:(?<first>$not)$before)?$_date'
      '$after(?:$notAfterWord(?<last>$not)$after)?\$',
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
        .replaceAll(spaces, ' ');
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
    if (dates.isEmpty || dates.length > 2) return null;

    var bare = normalised;
    for (final date in dates.reversed) {
      bare = bare.replaceRange(date.start, date.end, _date);
    }
    final match = _only.firstMatch(bare);
    if (match == null) return null;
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
        if (isToday || !_itIs.hasMatch(bare)) return null;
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
    );
  }
}
