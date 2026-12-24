/// Patterns and helpers that the clause reader and the splitter share.
library;

import 'date_reader.dart';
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

/// One clause as written, and as the lexicon and date reader see it.
typedef Piece = ({String text, String normalised, List<DateReading> dates});

/// Each subject name and alias with the pattern that finds it.
typedef SubjectPatterns = List<(RegExp, String)>;

/// What the splitter needs to know about a part of a sentence.
typedef PartTraits = ({
  Topic topic,

  /// Says what happens: submit, change, cancel, postpone or refuse.
  bool acts,

  /// Changes, cancels, postpones or refuses.
  bool changes,
  bool negates,
  bool asks,
  bool doubts,

  /// Nothing but the name of a subject.
  bool onlySubject,
});
