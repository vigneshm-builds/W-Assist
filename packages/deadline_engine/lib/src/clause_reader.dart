/// Splits a message into clauses and says what each one does.
library;

import 'clause.dart';
import 'date_reader.dart';
import 'export_parser.dart';
import 'lexicon.dart';
import 'model.dart';

/// No letter, mark or digit before, or after.
const _notAfterWord = r'(?<![\p{L}\p{M}\p{N}])';
const _notBeforeWord = r'(?![\p{L}\p{M}\p{N}])';

RegExp _regExp(String pattern, {bool caseSensitive = true}) =>
    RegExp(pattern, unicode: true, caseSensitive: caseSensitive);

final _word = _regExp(r'[\p{L}\p{M}\p{N}]+');
final _spaces = _regExp(r'[ \t\u00a0\u202f]+');
final _sentenceGap = _regExp(r'(?<=[.!?])[ \t\u00a0]+');
final _endsAsking = _regExp(r'\?[^\p{L}\p{N}]*$');
final _leadingMarks = _regExp(r'^[^\p{L}\p{N}]+');
final _anyLetter = _regExp(r'\p{L}');
final _dashBefore = _regExp(r'[\-–—][ \t]*$');

final _digitFirst = _regExp(r'^\p{N}');
final _capitals = _regExp('$_notAfterWord[A-Z]{2,6}$_notBeforeWord');

/// A group matching any of [words], longest first.
String _any(Iterable<String> words) {
  if (words.isEmpty) return r'(?!)';
  final longestFirst = words.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final any = longestFirst
      .map((w) => RegExp.escape(w).replaceAll(' ', r'[ \t]+'))
      .join('|');
  return '(?:$any)';
}

bool _isEmpty(Topic t) =>
    t.subject == null &&
    t.kind == null &&
    t.number == null &&
    t.unknownSubject == null;

const _noTopic = Topic(
  subject: null,
  kind: null,
  number: null,
  unknownSubject: null,
);

/// One clause as written, and as the lexicon and date reader see it.
typedef _Piece = ({String text, String normalised, List<DateReading> dates});

/// Reads the clauses of a message.
class ClauseReader {
  final Lexicon _lexicon;
  final DateReader _dates;

  /// Each subject name and alias with the pattern that finds it.
  final List<(RegExp, String)> _subjects;

  final RegExp _closingTag, _conjunction, _illa;
  final RegExp _kindNumber, _aNumber, _notNumber, _paperAfter;
  final RegExp _numberAbbreviation, _clockAbbreviation, _afterClock;
  final RegExp _groupBefore, _groupAfter, _questionStart, _changeStart;
  final RegExp _newDateCue, _oldDateCueBefore, _oldDateCueAfter;

  ClauseReader(Lexicon lexicon, List<Subject> subjects)
    : _lexicon = lexicon,
      _dates = DateReader(lexicon),
      _subjects = [
        for (final s in subjects)
          for (final alias in [s.name, ...s.aliases])
            if (alias.trim().isNotEmpty)
              (_aliasPattern(lexicon, alias.trim()), s.name),
      ],
      _questionStart = _regExp(
        '^${_any(lexicon.words('questionStart'))}$_notBeforeWord',
      ),
      _changeStart = _regExp(
        '^${_any([...lexicon.words('change'), ...lexicon.words('postponed'), ...lexicon.words('extend')])}$_notBeforeWord',
      ),
      _closingTag = _regExp(
        '(?:[,;][ \\t]*|[ \\t]+|^)$_notAfterWord'
        '${_any(lexicon.words('closingTag'))}[ \\t]*\\?+[^\\p{L}\\p{N}]*\$',
        caseSensitive: false,
      ),
      _conjunction = _regExp(
        ',|$_notAfterWord${_any(lexicon.words('conjunction'))}$_notBeforeWord',
        caseSensitive: false,
      ),
      _numberAbbreviation = _abbreviation(lexicon, 'numberAbbreviation'),
      _clockAbbreviation = _abbreviation(lexicon, 'clockAbbreviation'),
      _afterClock = _regExp(
        '^(?:\\p{N}|${_any([
          for (final c in ['dateLink', 'weekdays', 'today', 'tomorrow', 'dayAfter']) ...lexicon.words(c),
        ])}'
        '$_notBeforeWord)',
      ),
      _illa = _regExp('${_any(lexicon.words('illa'))}$_notBeforeWord'),
      _kindNumber = _regExp(
        '^[ \\t]*(?:(?:[\\-#.]|${_any(lexicon.words('numberWord'))}'
        '$_notBeforeWord)[ \\t]*)*(\\d{1,2}|iii|ii)$_notBeforeWord',
      ),
      _aNumber = _regExp('${_notAfterWord}a(\\d{1,2})$_notBeforeWord'),
      _notNumber = _regExp(
        '^(?:[/.:\\-]\\p{N}|[ \\t]*'
        '${_any([
          for (final c in ['countNoun', 'dayCount', 'clockWord', 'timeSuffix']) ...lexicon.words(c),
        ])}'
        '$_notBeforeWord)',
      ),
      _paperAfter = _regExp(
        '^[ \\t\\-]*${_any(lexicon.words('paperWord'))}$_notBeforeWord',
      ),
      _groupBefore = _regExp(
        '$_notAfterWord${_any(lexicon.words('notDate'))}[ \\t\\-]*\$',
      ),
      _groupAfter = _regExp(
        '^[ \\t\\-]*${_any(lexicon.words('notDate'))}$_notBeforeWord',
      ),
      _newDateCue = _dateCue(lexicon, [
        ...lexicon.words('rangeWord'),
        ...lexicon.words('isNow'),
      ]),
      _oldDateCueBefore = _dateCue(lexicon, lexicon.words('rangeStart')),
      _oldDateCueAfter = _regExp(
        '^[ \\t]+${_any([...lexicon.words('oldDateMarker'), ...lexicon.words('isNow')])}'
        '$_notBeforeWord',
      );

  /// One of the [category] words and its full stop, at the end.
  static RegExp _abbreviation(Lexicon lexicon, String category) => _regExp(
    '$_notAfterWord${_any(lexicon.words(category))}\\.\$',
    caseSensitive: false,
  );

  static RegExp _aliasPattern(Lexicon lexicon, String alias) {
    final capitalsOnly = lexicon
        .words('capitalAlias')
        .contains(alias.toLowerCase());
    return _regExp(
      '$_notAfterWord${_any([capitalsOnly ? alias.toUpperCase() : alias])}'
      '$_notBeforeWord',
      caseSensitive: capitalsOnly,
    );
  }

  /// One of [words], then perhaps "the", right before a date.
  static RegExp _dateCue(Lexicon lexicon, List<String> words) => _regExp(
    '$_notAfterWord${_any(words)}[ \\t]+'
    '(?:${_any(lexicon.words('article'))}[ \\t]+)?\$',
  );

  /// The clauses of [message] that say something about a deadline.
  List<Clause> read(ChatMessage message) {
    if (isDeletedPlaceholder(message.text)) return const [];
    final clauses = <Clause>[];
    var previous = _noTopic;
    for (final sentence in _sentences(message.text)) {
      // The tag only asks for a nod; the clause still keeps it in its text.
      final bare = sentence.replaceFirst(_closingTag, '').trim();
      if (bare.isEmpty) continue;
      final whole = _piece(bare, message.sentAt);
      // A list number or an emoji says nothing, so the topic carries past it.
      if (!_anyLetter.hasMatch(bare) && whole.dates.isEmpty) continue;
      // A doubt or a question covers the whole sentence, so it is not split.
      final doubt = _doubt(whole);
      final parts = doubt == null ? _split(whole, message.sentAt) : [whole];
      for (final part in parts) {
        final own = _topic(part);
        var topic = _isEmpty(own) ? previous : own;
        final type = doubt ?? _classify(part, topic);
        if (type == MessageClass.unrelated && part.dates.isEmpty) topic = own;
        previous = topic;
        if (type == MessageClass.unrelated) continue;
        final text = parts.length == 1 ? sentence : part.text;
        clauses.add(_clause(type, topic, part, text));
      }
    }
    return clauses;
  }

  /// The lines of [message], cut after each sentence.
  Iterable<String> _sentences(String message) sync* {
    for (final line in message.split('\n').map((l) => l.trim())) {
      var start = 0;
      for (final gap in _sentenceGap.allMatches(line)) {
        final before = line.substring(0, gap.start);
        if (_carriesOn(before, line.substring(gap.end))) continue;
        yield line.substring(start, gap.start);
        start = gap.end;
      }
      if (start < line.length) yield line.substring(start);
    }
  }

  /// Whether the full stop ending [before] only shortens a word, as in "no. 2"
  /// or "5 p.m. on Friday".
  bool _carriesOn(String before, String rest) =>
      (_numberAbbreviation.hasMatch(before) && _digitFirst.hasMatch(rest)) ||
      (_clockAbbreviation.hasMatch(before) &&
          _afterClock.hasMatch(_lexicon.normalise(rest)));

  _Piece _piece(String text, DateTime sentAt) {
    final normalised = _lexicon.normalise(text).replaceAll(_spaces, ' ');
    return (
      text: text,
      normalised: normalised,
      dates: _dates.read(normalised, sentAt),
    );
  }

  /// Splits at commas and "and" only when every part names its own topic and
  /// its own date.
  List<_Piece> _split(_Piece sentence, DateTime sentAt) {
    final parts = [
      for (final part in sentence.text.split(_conjunction))
        if (part.trim().isNotEmpty) _piece(part.trim(), sentAt),
    ];
    final complete = parts.every(
      (p) => p.dates.isNotEmpty && !_isEmpty(_topic(p)),
    );
    return parts.length > 1 && complete ? parts : [sentence];
  }

  /// [MessageClass.question] or [MessageClass.hearsay], or null for neither.
  MessageClass? _doubt(_Piece piece) {
    final text = piece.normalised;
    final start = text.replaceFirst(_leadingMarks, '');
    if (_questionStart.hasMatch(start) ||
        _endsAsking.hasMatch(text) ||
        _lexicon.has('question', text)) {
      return MessageClass.question;
    }
    return _lexicon.has('hearsay', text) ? MessageClass.hearsay : null;
  }

  MessageClass _classify(_Piece piece, Topic topic) {
    final text = piece.normalised;
    if (_lexicon.has('noExtension', text)) return MessageClass.confirmation;
    if (_lexicon.has('cancel', text) || _illaAfterKind(text)) {
      return MessageClass.cancellation;
    }
    final postponed = _lexicon.has('postponed', text);
    if (postponed ||
        _lexicon.has('change', text) ||
        _lexicon.has('extend', text)) {
      final dated =
          _newDate(piece) != null || _dates.extendByDays(text) != null;
      if (dated) return MessageClass.change;
      return postponed ? MessageClass.postponedNoDate : MessageClass.unrelated;
    }
    if (piece.dates.isEmpty) return MessageClass.unrelated;
    return _lexicon.has('submit', text) ||
            topic.kind != null ||
            _isTopicDashDate(piece)
        ? MessageClass.newDeadline
        : MessageClass.unrelated;
  }

  Clause _clause(MessageClass type, Topic topic, _Piece piece, String text) {
    final dates = piece.dates;
    final first = dates.isEmpty ? null : dates.first;
    final (date, oldDate) = switch (type) {
      MessageClass.cancellation => (null, first?.due),
      MessageClass.change ||
      MessageClass.postponedNoDate => (_newDate(piece), _oldDate(piece)),
      _ => (first, null),
    };
    return Clause(
      type: type,
      topic: topic,
      date: date,
      oldDate: oldDate,
      extendByDays: type == MessageClass.change
          ? _dates.extendByDays(piece.normalised)
          : null,
      text: text,
    );
  }

  bool _isOld(_Piece piece, DateReading date) =>
      _oldDateCueBefore.hasMatch(piece.normalised.substring(0, date.start)) ||
      _oldDateCueAfter.hasMatch(piece.normalised.substring(date.end));

  /// The date a change moves to: the one after "to" or "is now", else the last
  /// that is not marked as the old one.
  DateReading? _newDate(_Piece piece) {
    DateReading? last;
    for (final date in piece.dates) {
      if (_newDateCue.hasMatch(piece.normalised.substring(0, date.start))) {
        return date;
      }
      if (!_isOld(piece, date)) last = date;
    }
    return last;
  }

  DueDate? _oldDate(_Piece piece) {
    final chosen = _newDate(piece);
    for (final date in piece.dates) {
      if (date != chosen && _isOld(piece, date)) return date.due;
    }
    return null;
  }

  /// "Quiz illa": "illa" right after a kind word. Elsewhere it only means "no".
  bool _illaAfterKind(String text) {
    for (final (:kind, :end) in _kindWords(text)) {
      final rest = text.substring(end).trimLeft();
      if (kind != null && _illa.matchAsPrefix(rest) != null) return true;
    }
    return false;
  }

  /// "DBMS - Friday": a topic, a dash and nothing but a date.
  bool _isTopicDashDate(_Piece piece) => piece.dates.any((date) {
    final before = piece.normalised.substring(0, date.start);
    return _dashBefore.hasMatch(before) &&
        !_anyLetter.hasMatch(piece.normalised.substring(date.end)) &&
        !_isEmpty(_topic(piece));
  });

  /// Every word or pair of words that names a kind of work, and where it ends.
  Iterable<({TaskKind? kind, int end})> _kindWords(String text) sync* {
    final words = _word.allMatches(text).toList();
    for (var i = 0; i < words.length; i++) {
      if (i + 1 < words.length) {
        final pair = _lexicon.kindOf('${words[i][0]} ${words[i + 1][0]}');
        if (pair != null) {
          yield (kind: pair, end: words[++i].end);
          continue;
        }
      }
      final kind = _lexicon.kindOf(words[i][0]!);
      if (kind != null) yield (kind: kind, end: words[i].end);
    }
  }

  Topic _topic(_Piece piece) {
    final text = piece.normalised;
    final kinds = _kindWords(text).toList();
    var kind = kinds.isEmpty ? null : kinds.first.kind;

    int? number;
    for (final word in kinds) {
      final match = _kindNumber.firstMatch(text.substring(word.end));
      if (match == null) continue;
      final end = word.end + match.end;
      number = _numberAt(piece, match[1]!, end - match[1]!.length, end);
      if (number != null) break;
    }
    // "A2" is assignment 2, unless it is a paper size or a batch.
    for (final match in _aNumber.allMatches(text)) {
      final before = text.substring(0, match.start);
      final after = text.substring(match.end);
      if (_paperAfter.hasMatch(after) ||
          _groupBefore.hasMatch(before) ||
          _groupAfter.hasMatch(after)) {
        continue;
      }
      final found = _numberAt(piece, match[1]!, match.start, match.end);
      if (found == null) continue;
      kind ??= TaskKind.assignment;
      number ??= found;
    }

    final subject = _subject(piece.text);
    return Topic(
      subject: subject,
      kind: kind,
      number: number,
      unknownSubject: subject == null ? _unknownSubject(piece.text) : null,
    );
  }

  /// The number written at [start] to [end], unless it belongs to a date, a
  /// time or a count.
  int? _numberAt(_Piece piece, String written, int start, int end) {
    final inDate = piece.dates.any((d) => start < d.end && end > d.start);
    if (inDate || _notNumber.hasMatch(piece.normalised.substring(end))) {
      return null;
    }
    return switch (written) {
      'ii' => 2,
      'iii' => 3,
      _ => int.parse(written),
    };
  }

  /// The known subject named first; of two at one place, the longer.
  String? _subject(String text) {
    Match? best;
    String? name;
    for (final (pattern, subject) in _subjects) {
      final match = pattern.firstMatch(text);
      if (match == null) continue;
      if (best == null ||
          match.start < best.start ||
          (match.start == best.start && match.end > best.end)) {
        best = match;
        name = subject;
      }
    }
    return name;
  }

  /// A word in capitals directly before a kind of work or a change word.
  String? _unknownSubject(String text) {
    for (final match in _capitals.allMatches(text)) {
      final word = match[0]!;
      if (_lexicon.knows(word)) continue;
      final after = _lexicon
          .normalise(text.substring(match.end))
          .replaceAll(_spaces, ' ')
          .replaceFirst(_leadingMarks, '');
      if (_startsWithKindOrChange(after)) return word;
    }
    return null;
  }

  bool _startsWithKindOrChange(String text) {
    final words = _word.allMatches(text).take(2).map((m) => m[0]!).toList();
    if (words.isEmpty) return false;
    if (_lexicon.kindOf(words.first) != null ||
        _lexicon.kindOf(words.join(' ')) != null ||
        _aNumber.matchAsPrefix(words.first) != null) {
      return true;
    }
    return _changeStart.hasMatch(text);
  }
}
