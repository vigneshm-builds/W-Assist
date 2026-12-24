/// Cuts a message into sentences, and a sentence into parts that can each
/// stand alone.
library;

import 'clause_words.dart';
import 'lexicon.dart';

final _sentenceGap = unicodeRegExp(r'(?<=[.!?])[ \t\u00a0]+');

/// A full stop between two words typed without a space.
final _tightStop = unicodeRegExp(r'(?<=\p{L}{2}\.)(?=\p{L}{2})');
final _tokenEnd = unicodeRegExp(r'\S*$');
final _tokenStart = unicodeRegExp(r'^\S*');
final _addressMark = unicodeRegExp(r'[/@_]|^www\.');
final _digitFirst = unicodeRegExp(r'^\p{N}');

class ClauseSplitter {
  final Lexicon _lexicon;
  final SubjectPatterns _subjects;
  final RegExp _separator, _numberAbbreviation, _clockAbbreviation;
  final RegExp _afterClock, _fileEnding;

  ClauseSplitter(Lexicon lexicon, this._subjects)
    : _lexicon = lexicon,
      _separator = unicodeRegExp(
        '[,;]|$notAfterWord${anyOf(lexicon.words('conjunction'))}'
        '$notBeforeWord',
        caseSensitive: false,
      ),
      _numberAbbreviation = _abbreviation(lexicon, 'numberAbbreviation'),
      _clockAbbreviation = _abbreviation(lexicon, 'clockAbbreviation'),
      _afterClock = unicodeRegExp(
        '^(?:\\p{N}|${anyOf([
          for (final c in ['dateLink', 'weekdays', 'today', 'tomorrow', 'dayAfter']) ...lexicon.words(c),
        ])}$notBeforeWord)',
      ),
      _fileEnding = unicodeRegExp(
        '^${anyOf(lexicon.words('fileEnding'))}$notBeforeWord',
        caseSensitive: false,
      );

  /// One of the [category] words and its full stop, at the end.
  static RegExp _abbreviation(Lexicon lexicon, String category) =>
      unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words(category))}\\.\$',
        caseSensitive: false,
      );

  /// The lines of [message], cut after each sentence.
  Iterable<String> sentences(String message) sync* {
    for (final line in message.split('\n').map((l) => l.trim())) {
      final gaps = [
        ..._sentenceGap.allMatches(line),
        ..._tightStop.allMatches(line).where((m) => !_inAddress(line, m.start)),
      ]..sort((a, b) => a.start.compareTo(b.start));
      var start = 0;
      for (final gap in gaps) {
        final before = line.substring(0, gap.start);
        if (_carriesOn(before, line.substring(gap.end))) continue;
        yield line.substring(start, gap.start);
        start = gap.end;
      }
      if (start < line.length) yield line.substring(start);
    }
  }

  /// Whether the full stop before [at] is part of a link or a file name.
  bool _inAddress(String line, int at) {
    final after = line.substring(at);
    final token =
        _tokenEnd.firstMatch(line.substring(0, at))![0]! +
        _tokenStart.firstMatch(after)![0]!;
    return _addressMark.hasMatch(token) || _fileEnding.hasMatch(after);
  }

  /// Whether the full stop ending [before] only shortens a word, as in "no. 2"
  /// or "5 p.m. on Friday".
  bool _carriesOn(String before, String rest) =>
      (_numberAbbreviation.hasMatch(before) && _digitFirst.hasMatch(rest)) ||
      (_clockAbbreviation.hasMatch(before) &&
          _afterClock.hasMatch(_lexicon.normalise(rest)));

  /// [text] cut at every comma, semicolon, "and" and "but".
  List<String> segments(String text) => text.split(_separator);

  /// Cuts [sentence] at commas, semicolons, "and" and "but" wherever what
  /// follows can stand alone.
  List<Piece> parts(
    String sentence,
    Piece Function(String) read,
    PartTraits Function(Piece) traits,
    List<int> Function(Piece) listedNumbers,
  ) {
    final spans = _spans(sentence);
    Piece between(int from, int to) =>
        read(sentence.substring(spans[from].$1, spans[to].$2).trim());

    final parts = <(int, int)>[];
    var first = 0;
    for (var i = 1; i < spans.length; i++) {
      final next = traits(between(i, i));
      // "assignment 2 and 3 moved": the 3 is part of the list before it.
      final listed =
          listedNumbers(between(first, i)).length >
          listedNumbers(between(first, i - 1)).length;
      if (!listed &&
          _standsAlone(next) &&
          !_leadsInto(between(first, i - 1), next, traits)) {
        parts.add((first, i - 1));
        first = i;
      }
    }
    if (spans.isNotEmpty) parts.add((first, spans.length - 1));

    // "..., DBMS" at the end names the subject of what came before.
    if (parts.length > 1) {
      final last = traits(between(parts.last.$1, parts.last.$2));
      final before = traits(
        between(parts[parts.length - 2].$1, parts[parts.length - 2].$2),
      );
      if (last.onlySubject && !_hasSubject(before)) {
        final end = parts.removeLast().$2;
        parts.last = (parts.last.$1, end);
      }
    }
    return [for (final (from, to) in parts) between(from, to)];
  }

  /// Where the text between separators lies. A separator inside a subject's
  /// name does not count.
  List<(int, int)> _spans(String sentence) {
    final names = [
      for (final (pattern, _) in _subjects) ...pattern.allMatches(sentence),
    ];
    final spans = <(int, int)>[];
    var start = 0;
    void add(int end) {
      if (sentence.substring(start, end).trim().isNotEmpty) {
        spans.add((start, end));
      }
    }

    for (final gap in _separator.allMatches(sentence)) {
      if (names.any((n) => gap.start >= n.start && gap.end <= n.end)) continue;
      add(gap.start);
      start = gap.end;
    }
    add(sentence.length);
    return spans;
  }

  bool _hasSubject(PartTraits t) =>
      t.topic.subject != null || t.topic.unknownSubject != null;

  bool _standsAlone(PartTraits t) =>
      t.topic.kind != null || _hasSubject(t) || t.changes || t.asks;

  /// A date or a doubt with nothing to hang on belongs to what follows, as in
  /// "Friday, DBMS quiz" and "I think, quiz moved".
  bool _leadsInto(
    Piece lead,
    PartTraits next,
    PartTraits Function(Piece) traits,
  ) {
    final t = traits(lead);
    if (_standsAlone(t)) return false;
    if (t.doubts) return lead.dates.isEmpty;
    return lead.dates.isNotEmpty && !t.negates;
  }
}
