/// Loads the word list and normalises message text.
library;

import 'dart:convert';

import 'model.dart';
import 'tanglish.dart';

/// A letter, mark or digit: what a word is made of, in any script.
const _wordChar = r'[\p{L}\p{M}\p{N}]';

/// Question words that only ask when they end the text.
const _finalOnly = {'ah', 'aa'};

const _months = {
  'jan': 'january',
  'feb': 'february',
  'mar': 'march',
  'apr': 'april',
  'jun': 'june',
  'jul': 'july',
  'aug': 'august',
  'sep': 'september',
  'sept': 'september',
  'oct': 'october',
  'nov': 'november',
  'dec': 'december',
};

const _weekend = {'sat': 'saturday', 'sun': 'sunday'};

RegExp _regExp(String pattern) => RegExp(pattern, unicode: true);

/// Matches any of [phrases] as whole words, longest first, within one line.
String _wholeWords(Iterable<String> phrases) {
  if (phrases.isEmpty) return r'(?!)';
  final longestFirst = phrases.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final any = longestFirst
      .map((p) => RegExp.escape(p).replaceAll(' ', r'[ \t]+'))
      .join('|');
  return '(?<!$_wordChar)(?:$any)(?!$_wordChar)';
}

/// Three or more of a letter. A whole word "iii" (roman three) or a run of
/// "a" (the question marker) is captured apart from other runs.
final _longRun = _regExp(
  '(?<!$_wordChar)(?:(iii)|(a)aa+)(?!$_wordChar)'
  r'|(\p{L})\3{2,}',
);

String _shortenRun(Match m) => m[1] ?? (m[2] != null ? 'aa' : m[3]!);

/// WhatsApp's marks for bold, italic and struck text at either end of a word.
/// Those inside a word, a file name or a link stay, as does a lone "*".
final _formatMarks = _regExp(
  r'(?<![\p{L}\p{M}\p{N}/*_~])[*_~]+(?=[^\s*_~])'
  r'|(?<=[^\s*_~])[*_~]+(?![*_~]|[./]?[\p{L}\p{M}\p{N}])',
);

/// A day name with "ku", "kku" or "kulla" joined to it.
final _joinedKu = () {
  const days =
      'mon|monday|tue|tues|tuesday|wed|weds|wednesday|thu|thur|thurs|thursday|'
      'fri|friday|sat|saturday|sun|sunday|today|tomorrow|tmrw|tmw|tomo';
  return _regExp('(?<!$_wordChar)($days)(kulla|k?ku)(?!$_wordChar)');
}();

/// "sat" or "sun", only after by/on/this/next or before "ku" or "kulla".
final _weekendDay = () {
  final day = _wholeWords(_weekend.keys);
  final cue = '(?<!$_wordChar)(?:by|on|this|next)[ \\t]+';
  return _regExp('(?<=$cue)$day|$day(?=[ \\t]+(?:ku|kulla)(?!$_wordChar))');
}();

/// A short month with a day or year number just before or after it, or "of"
/// and a number before it.
final _shortMonth = () {
  const number = r'\d+(?:st|nd|rd|th)?';
  const gap = r'[ \t]*(?:[-/.][ \t]*)?';
  final month =
      '(?<![\\p{L}\\p{M}])(?:${_months.keys.join('|')})'
      r'(?![\p{L}\p{M}])';
  final before = '(?<=(?<!$_wordChar)$number(?:[ \\t]+of[ \\t]+|$gap))';
  final after = '(?=$gap$number(?:k?ku|kulla)?(?!$_wordChar))';
  return _regExp('$before$month|$month$after');
}();

/// English and Tanglish words that the readers look for.
class Lexicon {
  final Map<String, String> _variants;
  final Map<String, TaskKind> _kinds;
  final Map<String, List<String>> _words;
  final Map<String, RegExp> _categories;
  final RegExp _variant;

  Lexicon._(this._variants, this._kinds, this._words)
    : _categories = _words.map((name, w) => MapEntry(name, _category(w))),
      _variant = _regExp(_wholeWords(_variants.keys));

  /// Reads the text of `lexicon.json`. Throws [FormatException] when it is
  /// not valid JSON or a section is missing or has the wrong shape. [taught]
  /// holds words of the student's own groups, each with a word it knows.
  factory Lexicon.fromJson(
    String json, {
    Map<String, String> taught = const {},
  }) {
    final Object? root;
    try {
      root = jsonDecode(json);
    } on FormatException catch (e) {
      throw FormatException('lexicon is not valid JSON: ${e.message}');
    }
    if (root is! Map<String, dynamic>) {
      throw const FormatException('lexicon must be a JSON object');
    }
    return Lexicon._(
      {..._section(root, 'variants', _string), ...taught},
      _section(root, 'kinds', _kind),
      _section(root, 'categories', _wordList),
    );
  }

  /// Lower case, marks for bold and the like dropped (see [_formatMarks]), runs
  /// of three or more of a letter cut to one (see [_longRun]), a joined "ku"
  /// split from a weekday, and variant spellings replaced, those of Tamil words
  /// by their sound (see [spellTanglish]). Other punctuation,
  /// digits and line breaks are kept.
  String normalise(String text) =>
      spellTanglish(
            text
                .toLowerCase()
                .replaceAll(_formatMarks, '')
                .replaceAllMapped(_longRun, _shortenRun)
                .replaceAllMapped(
                  _joinedKu,
                  (m) => '${m[1]} ${m[2] == 'kulla' ? 'kulla' : 'ku'}',
                )
                .replaceAllMapped(
                  _variant,
                  (m) => _variants[m[0]!.replaceAll(RegExp(r'[ \t]+'), ' ')]!,
                ),
          )
          .replaceAllMapped(_weekendDay, (m) => _weekend[m[0]]!)
          .replaceAllMapped(_shortMonth, (m) => _months[m[0]]!);

  /// Whether [normalisedText] holds a word or phrase of [category].
  bool has(String category, String normalisedText) =>
      _categories[category]?.hasMatch(normalisedText) ?? false;

  /// The words and phrases of [category], in the order the file lists them.
  List<String> words(String category) =>
      List.unmodifiable(_words[category] ?? const <String>[]);

  /// The kind of work a normalised word or phrase names, or null.
  TaskKind? kindOf(String word) => _kinds[word];

  /// Whether the file uses [word] anywhere, alone or inside a phrase.
  bool knows(String word) {
    final lower = word.toLowerCase();
    return _known.contains(lower) || spellTanglish(lower) != lower;
  }

  late final Set<String> _known = {
    for (final phrase in [
      ..._variants.keys,
      ..._variants.values,
      ..._kinds.keys,
      for (final list in _words.values) ...list,
    ])
      ...phrase.split(' '),
  };
}

Map<String, T> _section<T>(
  Map<String, dynamic> root,
  String name,
  T Function(String key, Object? value) read,
) {
  final section = root[name];
  if (section is! Map<String, dynamic>) {
    throw FormatException(
      'lexicon section "$name" is missing or not an object',
    );
  }
  return {
    for (final MapEntry(:key, :value) in section.entries) key: read(key, value),
  };
}

String _string(String key, Object? value) {
  if (key.isEmpty || value is! String || value.isEmpty) {
    throw FormatException('lexicon variants: "$key" needs a non-empty word');
  }
  return value;
}

TaskKind _kind(String key, Object? value) =>
    TaskKind.values.asNameMap()[value] ??
    (throw FormatException('lexicon kinds: "$key" has unknown kind "$value"'));

List<String> _wordList(String name, Object? value) {
  if (value is! List || !value.every((w) => w is String && w.isNotEmpty)) {
    throw FormatException('lexicon category "$name" must be a list of words');
  }
  return value.cast<String>();
}

RegExp _category(List<String> words) {
  // Emoji and punctuation may follow a final word; letters and digits may not.
  final anywhere = _wholeWords(words.where((w) => !_finalOnly.contains(w)));
  final atEnd = _wholeWords(words.where(_finalOnly.contains));
  return _regExp('$anywhere|$atEnd(?=[^\\p{L}\\p{N}]*\$)');
}
