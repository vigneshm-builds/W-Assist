/// Patterns and helpers that the parts of the clause reader share.
library;

import 'dart:math';

import 'date_reader.dart';
import 'lexicon.dart';
import 'model.dart';

/// No letter, mark or digit before, or after.
const notAfterWord = r'(?<![\p{L}\p{M}\p{N}])';
const notBeforeWord = r'(?![\p{L}\p{M}\p{N}])';

RegExp unicodeRegExp(String pattern, {bool caseSensitive = true}) =>
    RegExp(pattern, unicode: true, caseSensitive: caseSensitive);

/// A group matching any of [words], longest first.
String anyOf(Iterable<String> words) {
  if (words.isEmpty) return r'(?!)';
  final longestFirst = words.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final any = longestFirst
      .map((w) => RegExp.escape(w).replaceAll(' ', r'[ \t]+'))
      .join('|');
  return '(?:$any)';
}

/// A pattern for any of [words] standing alone.
RegExp wholeWord(Iterable<String> words, {bool caseSensitive = true}) =>
    unicodeRegExp(
      '$notAfterWord${anyOf(words)}$notBeforeWord',
      caseSensitive: caseSensitive,
    );

/// The words of several categories.
List<String> wordsOf(Lexicon lexicon, List<String> categories) => [
  for (final c in categories) ...lexicon.words(c),
];

final word = unicodeRegExp(r'[\p{L}\p{M}\p{N}]+');
final spaces = unicodeRegExp(r'[ \t\u00a0\u202f]+');
final anyLetter = unicodeRegExp(r'\p{L}');
final leadingMarks = unicodeRegExp(r'^[^\p{L}\p{N}]+');
final _curlyApostrophe = unicodeRegExp(r'[\u2019\u2018\u0060\u00b4]');

/// [text] with every apostrophe written "'". The length stays the same.
String straightApostrophes(String text) =>
    text.replaceAll(_curlyApostrophe, "'");

/// "A2", short for assignment 2.
final aNumber = unicodeRegExp('${notAfterWord}a(\\d{1,2})$notBeforeWord');

/// Every single word in the [categories].
Set<String> singleWords(Lexicon lexicon, List<String> categories) => {
  for (final phrase in wordsOf(lexicon, categories))
    for (final m in word.allMatches(phrase)) m[0]!,
};

/// The number after a kind of work, as in "assignment no. 2".
RegExp kindNumber(Lexicon lexicon) => unicodeRegExp(
  '^[ \\t]*(?:(?:[\\-#.(]|${anyOf(lexicon.words('numberLabel'))}'
  '$notBeforeWord)[ \\t]*)*(\\d{1,2}|iii|ii)$notBeforeWord',
);

/// Finds a text that opens with a word of [category].
RegExp opensWith(Lexicon lexicon, String category) => unicodeRegExp(
  '^[^\\p{L}\\p{N}]*${anyOf(lexicon.words(category))}$notBeforeWord',
);

/// What may stand beside a date in a text that holds nothing else: links such
/// as "on the", and the words of the [more] categories and [others].
RegExp besideDay(
  Lexicon lexicon, [
  List<String> more = const [],
  List<String> others = const [],
]) {
  final categories = ['dateLink', 'article', 'beforeDay', ...more];
  return unicodeRegExp(
    '^(?:[^\\p{L}\\p{N}]|'
    '${anyOf([...wordsOf(lexicon, categories), ...others])}$notBeforeWord)*\$',
  );
}

/// Whether "to", "from", "is now" or "ku" marks a day in [piece] as the one a
/// change is about, also after a reason: "due to rain to friday". After
/// "extended", "till" and "varaikum" do too: "due to rain till friday".
class TargetMarks {
  final RegExp _before, _after, _until, _untilAfter, _extend;

  TargetMarks(Lexicon lexicon)
    : _before = unicodeRegExp(
        '$notAfterWord(?:${anyOf(lexicon.words('targetBefore'))}'
        '|${anyOf(lexicon.words('newDate'))}'
        '(?:[ \\t]+${anyOf(lexicon.words('linkingWord'))})?)[ \\t]+'
        '(?:${anyOf(wordsOf(lexicon, ['article', 'dateLink']))}[ \\t]+)*\$',
      ),
      _after = unicodeRegExp(
        '^[ \\t]*${anyOf(lexicon.words('ordinalSuffixCue'))}$notBeforeWord',
      ),
      _until = unicodeRegExp(
        '$notAfterWord${anyOf(wordsOf(lexicon, ['rangeWord', 'upTo']))}[ \\t]+'
        '(?:${anyOf(lexicon.words('article'))}[ \\t]+)*\$',
      ),
      _untilAfter = unicodeRegExp(
        '^[ \\t]*${anyOf(lexicon.words('untilAfter'))}$notBeforeWord',
      ),
      _extend = wholeWord(lexicon.words('extend'), caseSensitive: false);

  /// Whether [date] is marked, given the [change] made to the task before it.
  bool on(Piece piece, DateReading date, {String change = ''}) {
    final before = piece.normalised.substring(
      max(0, date.start - 60),
      date.start,
    );
    final after = piece.normalised.substring(date.end);
    return _before.hasMatch(before) ||
        _after.hasMatch(after) ||
        (_until.hasMatch(before) || _untilAfter.hasMatch(after)) &&
            _extend.hasMatch(change);
  }
}

const noTopic = Topic(
  subject: null,
  kind: null,
  number: null,
  unknownSubject: null,
);

bool hasSubject(Topic t) => t.subject != null || t.unknownSubject != null;

bool sameSubject(Topic a, Topic b) =>
    a.subject == b.subject && a.unknownSubject == b.unknownSubject;

/// Whether both can be the same work: one may leave out the number.
bool isSameTask(Topic a, Topic b) =>
    sameSubject(a, b) &&
    a.kind == b.kind &&
    (a.number == b.number || a.number == null || b.number == null);

/// Whether a clause says nothing about what it is about.
bool isEmptyTopic(Topic t) => t == noTopic;

/// A topic with the subject of one and the work of another.
Topic joinTopic({required Topic subject, TaskKind? kind, int? number}) => Topic(
  subject: subject.subject,
  kind: kind,
  number: number,
  unknownSubject: subject.unknownSubject,
);

/// One clause as written, and as the lexicon and date reader see it.
typedef Piece = ({String text, String normalised, List<DateReading> dates});

/// A piece of a sentence. It is [apart] when a comma or a word such as "but"
/// stands before it, and no "and" or "or" ties it to the piece before.
typedef Part = ({Piece piece, bool apart});

/// Each subject name and alias with the pattern that finds it.
typedef SubjectPatterns = List<(RegExp, String)>;

/// What the splitter needs to know about a part of a sentence.
typedef PartTraits = ({
  Topic topic,

  /// Changes, cancels, postpones or refuses.
  bool changes,
  bool negates,
  bool refuses,

  /// A question with no date of its own.
  bool asks,

  /// A question or hearsay.
  bool doubted,

  /// Hearsay with something to say, unlike "I think" or "not sure".
  bool remarks,

  /// Calls its day wrong or fake.
  bool disowns,

  /// Wishes for a change or tries to get one.
  bool wishes,

  /// Tells everyone to submit by a date.
  bool orders,

  /// Tells everyone the last day, perhaps without an order.
  bool tellsLastDay,

  /// Opens with "if" and speaks of a change.
  bool supposes,

  /// Is in doubt, but about something other than the tasks and days beside it.
  bool aside,

  /// Names a day and says more about it, with no change and no doubt.
  bool states,

  /// Speaks of a change that has yet to happen: "extend", not "extended".
  bool pending,

  /// Has dates, and says of each that it is not the day.
  bool deniesDay,

  bool hasDate,

  /// Nothing but a date.
  bool onlyDate,

  /// Reads as a deadline, a change or the like without its neighbours.
  bool complete,

  /// "2 monday", which goes on from "assignment 1 friday".
  bool numberAndDate,

  /// Nothing but the name of a subject.
  bool onlySubject,
});

/// Whether [piece] holds nothing but dates and what may stand [beside] them.
bool isOnlyDate(Piece piece, RegExp beside) {
  if (piece.dates.isEmpty) return false;
  var rest = piece.normalised;
  for (final date in piece.dates.reversed) {
    rest = rest.replaceRange(date.start, date.end, ' ');
  }
  return beside.hasMatch(rest);
}

final _numberFirst = unicodeRegExp(r'^(\d{1,2})[ \t]+(?=\p{L})');

/// The 2 of "2 monday", or null.
int? loneNumber(Piece piece, RegExp beside) {
  final match = _numberFirst.firstMatch(piece.normalised);
  final day = piece.dates.firstOrNull;
  if (match == null || day == null || day.start < match.end) return null;
  final rest = piece.normalised.substring(match.end, day.start);
  return beside.hasMatch(rest) ? int.parse(match[1]!) : null;
}
