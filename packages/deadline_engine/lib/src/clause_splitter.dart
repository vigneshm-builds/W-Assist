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
final _fewWords = RegExp(r'\s*(?:\S+\s*){0,8}');
final _lastWords = unicodeRegExp(r'\S+(?:[ \t]+\S+)?$');
final _digitFirst = unicodeRegExp(r'^\p{N}');

class ClauseSplitter {
  final Lexicon _lexicon;
  final SubjectPatterns _subjects;
  final RegExp _separator, _opener, _numberAbbreviation, _clockAbbreviation;
  final RegExp _afterClock, _fileEnding, _dateTail, _reason, _joiner, _wish;
  final RegExp _reasonInside, _order;
  final TargetMarks _marks;

  ClauseSplitter(Lexicon lexicon, this._subjects)
    : _lexicon = lexicon,
      _separator = unicodeRegExp(
        // "C++" is one name.
        '[,;&]|(?<!\\+)\\+(?!\\+)|$notAfterWord'
        // At the start "because of the exam" gives a reason for what follows.
        '(?!(?<=^[^\\p{L}\\p{N}]*)${anyOf(lexicon.words('reasonWord'))}'
        '$notBeforeWord)'
        '${anyOf(lexicon.words('conjunction'))}$notBeforeWord',
        caseSensitive: false,
      ),
      // "It is" before a change word, and "if", start a part but belong to it,
      // as does a word of doubt right before them: "i heard its postponed".
      _opener = unicodeRegExp(
        '$notAfterWord(?<!${anyOf(wordsOf(lexicon, ['conditional', 'wishWord', 'hearsay', 'hedge', 'seemsWord']))}'
        '[ \\t]+(?:that[ \\t]+)?)(?=${anyOf(lexicon.words('conditional'))}$notBeforeWord'
        '|${anyOf(lexicon.words('itIs'))}[ \\t]+'
        '(?:${anyOf(wordsOf(lexicon, ['linkingWord', 'notWord', 'itLink']))}[ \\t]+)*'
        '${anyOf(wordsOf(lexicon, ['onlyWord', 'change', 'postponed', 'cancel', 'extend', 'newDate']))}$notBeforeWord)',
        caseSensitive: false,
      ),
      _wish = unicodeRegExp(
        '$notAfterWord${anyOf(wordsOf(lexicon, ['wishWord', 'attemptWord', 'hearsay']))}'
        '$notBeforeWord',
        caseSensitive: false,
      ),
      _joiner = unicodeRegExp(
        '[&+/]|$notAfterWord'
        '${anyOf(wordsOf(lexicon, ['joinWord', 'conditional']))}$notBeforeWord',
        caseSensitive: false,
      ),
      _numberAbbreviation = _abbreviation(lexicon, 'numberAbbreviation'),
      _clockAbbreviation = _abbreviation(lexicon, 'clockAbbreviation'),
      _afterClock = unicodeRegExp(
        '^(?:\\p{N}|${anyOf([
          for (final c in ['dateLink', 'weekdays', 'today', 'tomorrow', 'dayAfter']) ...lexicon.words(c),
        ])}$notBeforeWord)',
      ),
      _reason = unicodeRegExp(
        '^[^\\p{L}\\p{N}]*${anyOf(lexicon.words('reasonWord'))}$notBeforeWord',
        caseSensitive: false,
      ),
      _reasonInside = wholeWord(
        lexicon.words('reasonWord'),
        caseSensitive: false,
      ),
      _marks = TargetMarks(lexicon),
      _order = unicodeRegExp(
        '$notAfterWord(?:${anyOf(wordsOf(lexicon, ['negation', 'polite', 'also']))}'
        '[ \\t]+)*${anyOf(lexicon.words('orderVerb'))}$notBeforeWord',
        caseSensitive: false,
      ),
      // What may stand between a date and the topic after it.
      _dateTail = unicodeRegExp(
        '^(?:[^\\p{L}\\p{N}]|${anyOf(lexicon.words('dateLink'))}'
        '$notBeforeWord)*\$',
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

  /// Where the pieces of [normalised] lie when it is cut at every separator.
  List<(int, int)> segments(String normalised) =>
      _between(normalised, _gaps(normalised));

  /// Cuts [sentence] at commas, "and", "so" and the like wherever what follows
  /// can stand alone, and where a new topic follows a date.
  List<Part> parts(
    String sentence,
    Piece Function(String) read,
    PartTraits Function(Piece) traits,
    List<int> Function(Piece) listedNumbers,
    bool Function(String) startsWithTopic,
  ) {
    final spans = [
      for (final span in _spans(sentence))
        ..._atNewTopics(sentence, span, read, traits, startsWithTopic),
    ];
    Piece between(int from, int to) =>
        read(sentence.substring(spans[from].$1, spans[to].$2).trim());

    // "Quiz tomorrow, not sure but its postponed": the doubt is about the
    // change after it.
    bool doubtsNext(int i, PartTraits lead) {
      if (!lead.complete || !lead.hasDate || i + 1 == spans.length) {
        return false;
      }
      final doubt = traits(between(i, i));
      if (!doubt.doubted || doubt.remarks || doubt.asks || doubt.hasDate) {
        return false;
      }
      final next = traits(between(i + 1, i + 1));
      return next.changes &&
          isEmptyTopic(doubt.topic) &&
          isEmptyTopic(next.topic);
    }

    final parts = <(int, int)>[];
    var first = 0;
    for (var i = 1; i < spans.length; i++) {
      final lead = between(first, i - 1);
      final before = traits(lead);
      // "assignment 2 and 3 moved": the 3 is part of the list before it.
      final listed =
          listedNumbers(between(first, i)).length > listedNumbers(lead).length;
      if (!listed &&
          (doubtsNext(i, before) ||
              _cutsBefore(
                traits(between(i, i)),
                before,
                _isApart(sentence, spans[i - 1].$2, spans[i].$1),
              ))) {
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
      if (last.onlySubject && !hasSubject(before.topic)) {
        final end = parts.removeLast().$2;
        parts.last = (parts.last.$1, end);
      }
    }
    return [
      for (final (from, to) in parts)
        (
          piece: between(from, to),
          apart:
              from > 0 &&
              _isApart(sentence, spans[from - 1].$2, spans[from].$1),
        ),
    ];
  }

  /// Whether what stands between [from] and [to] ends a thought: a comma or
  /// "but", with no "and", "or" or "if" to carry it on.
  bool _isApart(String sentence, int from, int to) =>
      from < to &&
      sentence.substring(from, to).trim().isNotEmpty &&
      !_joiner.hasMatch(sentence.substring(from, to)) &&
      _joiner.matchAsPrefix(sentence.substring(to).trimLeft()) == null;

  bool _cutsBefore(PartTraits next, PartTraits lead, bool apart) {
    // "DBMS quiz tomorrow, might be tough" and "is it off, submit by friday":
    // what is settled, or in doubt, does not touch the other. Nor does "if
    // any change", unless the change is still to come. "Assignment 1
    // friday and 2 monday" are two.
    final separate =
        lead.disowns && next.hasDate ||
        next.wishes && lead.hasDate && lead.complete ||
        next.remarks && lead.complete ||
        next.supposes && lead.complete && !lead.pending ||
        next.numberAndDate && lead.topic.number != null ||
        next.orders && lead.refuses ||
        next.tellsLastDay && lead.doubted;
    // "Did you all submit, tomorrow is the last date".
    if (apart && lead.aside && next.states) return true;
    if (!_standsAlone(next) && !separate) return false;
    // "Not on thursday, it is moved to friday" is one statement.
    if (lead.deniesDay && !hasSubject(next.topic) && next.topic.kind == null) {
      return false;
    }
    return !_leadsInto(lead, next);
  }

  /// Where the text between separators lies. A separator that is part of a
  /// subject's name does not count.
  List<(int, int)> _spans(String sentence) {
    final plain = straightApostrophes(sentence);
    final names = [
      for (final (pattern, _) in _subjects) ...pattern.allMatches(sentence),
    ];
    final gaps = [
      for (final gap in _gaps(plain))
        if (!names.any((n) => gap.$1 < n.end && n.start < gap.$3)) gap,
      // "DBMS/OS quiz"
      for (final slash in '/'.allMatches(sentence))
        if (names.any((n) => n.end == slash.start) &&
            names.any((n) => n.start == slash.end))
          (slash.start, slash.end, slash.end),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return _between(sentence, gaps);
  }

  /// Each separator in [text]: where it starts, where what follows it starts,
  /// and where its own words end.
  Iterable<(int, int, int)> _gaps(String text) {
    final gaps = [
      for (final m in _separator.allMatches(text)) (m.start, m.end, m.end),
      for (final m in _opener.allMatches(text)) (m.start, m.start, m.start + 1),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return gaps;
  }

  List<(int, int)> _between(String text, Iterable<(int, int, int)> gaps) {
    final spans = <(int, int)>[];
    var start = 0;
    void add(int end) {
      if (text.substring(start, end).trim().isNotEmpty) spans.add((start, end));
    }

    for (final (from, to, _) in gaps) {
      add(from);
      start = to;
    }
    add(text.length);
    return spans;
  }

  /// [span] cut where a new topic with a date of its own follows a topic and
  /// its date, as in "DBMS A2 friday OS record thursday", or the other way
  /// round, as in "friday DBMS quiz saturday OS record". Also cut where the
  /// topic follows a reason, as in "due to OS exam DBMS quiz is moved".
  List<(int, int)> _atNewTopics(
    String sentence,
    (int, int) span,
    Piece Function(String) read,
    PartTraits Function(Piece) traits,
    bool Function(String) startsWithTopic,
  ) {
    var (start, end) = span;
    final gaps = [
      for (final gap in spaces.allMatches(sentence.substring(start, end)))
        if (gap.start > 0) start + gap.start,
    ];
    bool names(int from, int to) =>
        traits(read(sentence.substring(from, to))).topic.kind != null;
    bool leads(int from, int to) {
      final piece = read(sentence.substring(from, to));
      final lead = traits(piece);
      return lead.topic.kind != null ||
          lead.changes && _lexicon.has('classWord', piece.normalised);
    }

    bool dated(int from, int to) =>
        read(sentence.substring(from, to)).dates.isNotEmpty;

    final spans = <(int, int)>[];
    // "DBMS quiz tomorrow hope it gets postponed", "... i heard its postponed".
    // A few tries are enough and keep a long line quick.
    final wishes = _wish.allMatches(sentence.substring(start, end)).take(8);
    for (final wish in wishes) {
      final at = start + wish.start;
      if (wish.start == 0 || !dated(start, at) || !names(start, at)) continue;
      final doubt = traits(read(sentence.substring(at, end)));
      if (!doubt.wishes && !(doubt.remarks && doubt.changes)) continue;
      return [
        ..._atNewTopics(sentence, (start, at), read, traits, startsWithTopic),
        (at, end),
      ];
    }
    // "DBMS quiz tomorrow bring OS record" gives a second task.
    for (final order
        in _order.allMatches(sentence.substring(start, end)).take(8)) {
      final at = start + order.start;
      if (order.start == 0 || !dated(start, at) || !names(start, at)) continue;
      // Not in "friday no need to submit" and "friday did you complete".
      final before = read(sentence.substring(start, at).trimRight());
      final two = _lastWords.firstMatch(before.text)!;
      final follows =
          _endsInDate(before) ||
          names(start + two.start, start + two.end) &&
              !dated(start + two.start, start + two.end);
      if (!follows) continue;
      final next = traits(read(sentence.substring(at, end))).topic;
      final lead = traits(before).topic;
      if (next.kind == null ||
          next.kind == lead.kind &&
              (!hasSubject(next) || sameSubject(next, lead))) {
        continue;
      }
      return [
        ..._atNewTopics(sentence, (start, at), read, traits, startsWithTopic),
        ..._atNewTopics(sentence, (at, end), read, traits, startsWithTopic),
      ];
    }
    final reason = _reason.matchAsPrefix(sentence.substring(start, end));
    // "Quiz postponed due to OS exam on friday" also tells the day of the exam.
    final inside = _reasonInside.allMatches(sentence.substring(start, end));
    for (final cause in inside.take(reason == null ? 8 : 0)) {
      final at = start + cause.start;
      final rest = read(sentence.substring(at, end));
      final told = sentence.substring(start, at);
      if (rest.dates.isEmpty ||
          rest.dates.any((d) => _marks.on(rest, d, change: told))) {
        continue;
      }
      final near = traits(read(_near(sentence, at, end)));
      if (!near.hasDate || near.topic.kind == null) continue;
      final lead = traits(read(sentence.substring(start, at)));
      if (lead.topic.kind != null && !lead.changes) continue;
      // "Quiz moved" says too little without its reason, so it keeps it.
      final keeps = lead.topic.kind != null && !lead.complete;
      return [(start, keeps ? end : at), (at, end)];
    }
    if (reason != null) {
      // Past a task that is the reason itself, else before the first task.
      int? first, cut;
      final after = start + reason.end;
      for (final at in gaps) {
        if (at <= after) continue;
        if (!startsWithTopic(_near(sentence, at, end))) continue;
        // "As sir postponed DBMS quiz to friday" is one statement.
        final lead = traits(read(sentence.substring(start, at)));
        // "Instead of OS quiz": the quiz belongs to the subject before it.
        final inside = traits(read(sentence.substring(after, at))).onlySubject;
        if (!lead.changes && !inside) first ??= at;
        if (!leads(start, at)) continue;
        cut = at;
        break;
      }
      cut ??= first;
      if (cut != null) {
        spans.add((start, cut));
        start = cut;
      }
    }
    while (true) {
      final rest = [
        for (final at in gaps)
          if (at > start) at,
      ];
      // The first gap with a date before it, and how many have one after.
      final first = _firstWhere(rest.length, (i) => dated(start, rest[i]));
      final last = _firstWhere(rest.length, (i) => !dated(rest[i], end));
      if (first >= last) break;
      final topicFirst = first > 0 && names(start, rest[first - 1]);
      final dateFirst =
          !topicFirst &&
          _opensWithDate(read(sentence.substring(start, rest[first])));
      if (!topicFirst && !dateFirst) break;
      final named = topicFirst
          ? first
          : _firstWhere(last, (i) => names(start, rest[i]));
      int? cut;
      for (var i = named; i < last && cut == null; i++) {
        final next = _near(sentence, rest[i], end);
        final starts = topicFirst
            ? startsWithTopic(next) &&
                  _endsInDate(
                    read(
                      sentence.substring(i < 8 ? start : rest[i - 8], rest[i]),
                    ),
                  )
            : _opensWithDate(read(next), startsWithTopic);
        if (starts) cut = rest[i];
      }
      if (cut == null) break;
      spans.add((start, cut));
      start = cut;
    }
    return [...spans, (start, end)];
  }

  /// The smallest index below [count] for which [test] holds, or [count]. Once
  /// it holds it must go on holding.
  int _firstWhere(int count, bool Function(int) test) {
    var (low, high) = (0, count);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (test(middle)) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    return low;
  }

  /// The next few words from [at]: enough to find a date or a topic there
  /// without reading a long line again and again.
  String _near(String text, int at, int end) =>
      _fewWords.matchAsPrefix(text.substring(at, end))![0]!;

  bool _endsInDate(Piece piece) =>
      piece.dates.isNotEmpty &&
      _dateTail.hasMatch(piece.normalised.substring(piece.dates.last.end));

  /// Whether [piece] starts with a date and, given [thenTopic], a topic next.
  bool _opensWithDate(Piece piece, [bool Function(String)? thenTopic]) {
    final date = piece.dates.firstOrNull;
    return date != null &&
        _dateTail.hasMatch(piece.normalised.substring(0, date.start)) &&
        (thenTopic == null || thenTopic(piece.normalised.substring(date.end)));
  }

  bool _standsAlone(PartTraits t) =>
      t.topic.kind != null || hasSubject(t.topic) || t.changes || t.asks;

  /// A date or a doubt with nothing to hang on belongs to what follows, as in
  /// "Friday, DBMS quiz" and "I think, quiz moved". "Friday holiday" does not
  /// when what follows has a date.
  bool _leadsInto(PartTraits lead, PartTraits next) {
    if (_standsAlone(lead)) return false;
    if (!lead.hasDate) return lead.doubted && !lead.remarks;
    return !lead.negates && (lead.onlyDate || lead.deniesDay || !next.hasDate);
  }
}
