/// Splits a message into clauses and says what each one does.
library;

import 'clause.dart';
import 'clause_splitter.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'export_parser.dart';
import 'lexicon.dart';
import 'model.dart';

final _word = unicodeRegExp(r'[\p{L}\p{M}\p{N}]+');
final _spaces = unicodeRegExp(r'[ \t\u00a0\u202f]+');
final _endsAsking = unicodeRegExp(r'\?[^\p{L}\p{N}]*$');
final _leadingMarks = unicodeRegExp(r'^[^\p{L}\p{N}]+');
final _anyLetter = unicodeRegExp(r'\p{L}');
final _dashBefore = unicodeRegExp(r'[\-–—:][ \t]*$');
final _trailingMarks = unicodeRegExp(r'[^\p{L}\p{N}]+$');

bool _hasSubject(Topic t) => t.subject != null || t.unknownSubject != null;

bool _sameSubject(Topic a, Topic b) =>
    a.subject == b.subject && a.unknownSubject == b.unknownSubject;

const _noTopic = Topic(
  subject: null,
  kind: null,
  number: null,
  unknownSubject: null,
);

/// Reads the clauses of a message.
class ClauseReader {
  final Lexicon _lexicon;
  final DateReader _dates;

  final SubjectPatterns _subjects;
  final ClauseSplitter _splitter;
  final TopicReader _topics;

  final RegExp _closingTag, _illaEnd, _negation, _noBefore;
  final RegExp _questionStart, _kindNumber, _aNumber;
  final RegExp _askOpener, _alsoWord, _notDay, _notBefore, _dayFollows;
  final RegExp _weekdayWord;
  final RegExp _newDateCue, _oldDateCueBefore, _oldDateCueAfter;

  ClauseReader(Lexicon lexicon, List<Subject> subjects)
    : this._(lexicon, [
        for (final s in subjects)
          for (final alias in [s.name, ...s.aliases])
            if (alias.trim().isNotEmpty)
              (TopicReader.aliasPattern(lexicon, alias.trim()), s.name),
      ]);

  ClauseReader._(Lexicon lexicon, this._subjects)
    : _lexicon = lexicon,
      _dates = DateReader(lexicon),
      _splitter = ClauseSplitter(lexicon, _subjects),
      _topics = TopicReader(lexicon, _subjects),
      _questionStart = unicodeRegExp(
        '^${anyOf(lexicon.words('questionStart'))}$notBeforeWord',
      ),
      _kindNumber = unicodeRegExp(
        '^[ \\t]*(?:(?:[\\-#.]|${anyOf(lexicon.words('numberWord'))}'
        '$notBeforeWord)[ \\t]*)*(\\d{1,2}|iii|ii)$notBeforeWord',
      ),
      _aNumber = unicodeRegExp('${notAfterWord}a(\\d{1,2})$notBeforeWord'),
      _askOpener = unicodeRegExp(
        '^${anyOf(lexicon.words('askOpener'))}$notBeforeWord',
      ),
      _alsoWord = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('also'))}$notBeforeWord',
      ),
      _notDay = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('notWord'))}[ \\t]+'
        '(?=(?:(?:${anyOf([...lexicon.words('dateLink'), ...lexicon.words('article'), ...lexicon.words('beforeDay')])})[ \\t]+)*'
        '(?:${anyOf([
          for (final c in ['weekdays', 'today', 'tomorrow', 'dayAfter']) ...lexicon.words(c),
        ])}$notBeforeWord'
        '|\\d{1,2}(?:[/.\\-]\\d|st|nd|rd|th|[ \\t]+${anyOf(lexicon.words('months'))})))',
      ),
      _notBefore = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('notWord'))}[ \\t]+'
        '(?:(?:${anyOf([...lexicon.words('dateLink'), ...lexicon.words('article')])})[ \\t]+)*\$',
      ),
      // What may follow "no quiz" when it calls the quiz off.
      _dayFollows = unicodeRegExp(
        '^(?:[^\\p{L}\\p{N}]*\$|[ \\t]*'
        '(?:(?:${anyOf([...lexicon.words('dateLink'), ...lexicon.words('article'), ...lexicon.words('beforeDay')])})[ \\t]+)*'
        '(?:\\p{N}|${anyOf([
          for (final c in ['weekdays', 'today', 'tomorrow', 'dayAfter', 'months', 'dayWord']) ...lexicon.words(c),
        ])}$notBeforeWord))',
      ),
      _weekdayWord = unicodeRegExp(anyOf(lexicon.words('weekdays'))),
      _closingTag = unicodeRegExp(
        '(?:[,;][ \\t]*|[ \\t]+|^)$notAfterWord'
        '${anyOf(lexicon.words('closingTag'))}[ \\t]*\\?+[^\\p{L}\\p{N}]*\$',
        caseSensitive: false,
      ),
      _illaEnd = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('illa'))}\$',
      ),
      // "no 2" is a number, not a refusal.
      _negation = unicodeRegExp(
        '$notAfterWord(?!${anyOf(lexicon.words('noWord'))}[ \\t]*\\.?[ \\t]*'
        '(?:\\d|ii))${anyOf(lexicon.words('negation'))}$notBeforeWord',
      ),
      _noBefore = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('noWord'))}[ \\t]+\$',
      ),
      _newDateCue = _dateCue(lexicon, [
        ...lexicon.words('rangeWord'),
        ...lexicon.words('isNow'),
      ]),
      _oldDateCueBefore = _dateCue(lexicon, lexicon.words('rangeStart')),
      _oldDateCueAfter = unicodeRegExp(
        '^[ \\t]+${anyOf([...lexicon.words('oldDateMarker'), ...lexicon.words('isNow')])}'
        '$notBeforeWord',
      );

  /// One of [words], then perhaps "the", right before a date.
  static RegExp _dateCue(Lexicon lexicon, List<String> words) => unicodeRegExp(
    '$notAfterWord${anyOf(words)}[ \\t]+'
    '(?:${anyOf(lexicon.words('article'))}[ \\t]+)?\$',
  );

  /// The clauses of [message] that say something about a deadline.
  List<Clause> read(ChatMessage message) {
    if (isDeletedPlaceholder(message.text)) return const [];
    final clauses = <Clause>[];
    var previous = _noTopic;
    var header = _noTopic;
    for (final sentence in _splitter.sentences(message.text)) {
      // The tag only asks for a nod; the clause still keeps it in its text.
      final bare = sentence.replaceFirst(_closingTag, '').trim();
      if (bare.isEmpty) continue;
      final whole = _readPiece(bare, message.sentAt);
      // A list number or an emoji says nothing, so the topic carries past it.
      if (!_anyLetter.hasMatch(bare) && whole.dates.isEmpty) continue;
      final heading = _topics.header(whole);
      if (heading != null) {
        header = previous = heading;
        continue;
      }

      final parts = _splitter.parts(
        bare,
        (text) => _readPiece(text, message.sentAt),
        _traits,
        _topics.moreNumbers,
      );
      final topics = [for (final part in parts) _topics.topic(part)];
      if (_hasSubject(header) &&
          topics.any((t) => _hasSubject(t) && !_sameSubject(t, header))) {
        header = _noTopic;
      }
      _share(parts, topics, header);

      // A final "?" asks about the whole sentence, unless the last part
      // opens a question of its own.
      final last = parts.last.normalised.replaceFirst(_leadingMarks, '');
      var doubt =
          _endsAsking.hasMatch(whole.normalised) &&
              !(parts.length > 1 && _askOpener.hasMatch(last))
          ? MessageClass.question
          : null;

      final types = <MessageClass>[];
      for (var i = 0; i < parts.length; i++) {
        // A topic from an earlier sentence needs something to happen to it.
        if (isEmptyTopic(topics[i]) && _acts(parts[i])) topics[i] = previous;
        // A doubt covers its own part and every later one.
        final own = _doubt(parts[i]);
        doubt = own ?? doubt;
        types.add(doubt ?? _classify(parts[i], topics[i]));
        previous = topics[i];
      }

      final found = <Clause>[];
      for (var i = 0; i < parts.length; i++) {
        var type = types[i];
        var source = parts[i];
        if (type == MessageClass.unrelated) {
          final donor = _donor(parts, types, i);
          if (donor == null) continue;
          type = types[donor];
          source = parts[donor];
        }
        final text = parts.length == 1 ? sentence : parts[i].text;
        final topic = topics[i];
        final numbers = [
          topic.number,
          if (topic.number != null) ..._topics.moreNumbers(parts[i]),
        ];
        for (final number in numbers) {
          final numbered = Topic(
            subject: topic.subject,
            kind: topic.kind,
            number: number,
            unknownSubject: topic.unknownSubject,
          );
          final clause = _clause(type, numbered, source, text, message.sentAt);
          if (!found.any((c) => _saysTheSame(c, clause))) found.add(clause);
        }
      }
      clauses.addAll(found);
    }
    return clauses;
  }

  /// A part with no subject takes the one before; a part with a subject but no
  /// kind takes the kind of the next or, when it has its own date and no later
  /// part has a kind, of the one before. A [header] line fills what is missing.
  void _share(List<Piece> parts, List<Topic> topics, Topic header) {
    for (var i = 0; i < topics.length; i++) {
      final from = i == 0 ? header : topics[i - 1];
      final t = topics[i];
      if (isEmptyTopic(t)) {
        topics[i] = from;
        continue;
      }
      topics[i] = Topic(
        subject: _hasSubject(t) ? t.subject : from.subject,
        kind: t.kind ?? header.kind,
        number: t.number,
        unknownSubject: _hasSubject(t) ? t.unknownSubject : from.unknownSubject,
      );
    }
    for (var i = topics.length - 2; i >= 0; i--) {
      final t = topics[i];
      if (!_hasSubject(t) || t.kind != null) continue;
      topics[i] = Topic(
        subject: t.subject,
        kind: topics[i + 1].kind,
        number: t.number,
        unknownSubject: t.unknownSubject,
      );
    }
    for (var i = 1; i < topics.length; i++) {
      final t = topics[i];
      if (!_hasSubject(t) ||
          t.kind != null ||
          parts[i].dates.isEmpty && !_alsoWord.hasMatch(parts[i].normalised) ||
          _lexicon.has('classWord', parts[i].normalised)) {
        continue;
      }
      topics[i] = Topic(
        subject: t.subject,
        kind: topics[i - 1].kind,
        number: t.number,
        unknownSubject: t.unknownSubject,
      );
    }
  }

  /// The part that says what becomes of part [i], which only names a topic:
  /// a later one, as for "DBMS" in "DBMS and OS assignment friday", or for
  /// "OS also" the one before.
  int? _donor(List<Piece> parts, List<MessageClass> types, int i) {
    if (parts[i].dates.isNotEmpty ||
        isEmptyTopic(_topics.topic(parts[i])) ||
        !_topics.isBare(parts[i])) {
      return null;
    }
    bool says(int j) =>
        types[j] != MessageClass.unrelated &&
        (types[j] != MessageClass.question || parts[j].dates.isNotEmpty);
    for (var j = i + 1; j < parts.length; j++) {
      if (says(j)) return j;
    }
    if (!_alsoWord.hasMatch(parts[i].normalised)) return null;
    for (var j = i - 1; j >= 0; j--) {
      if (says(j)) return j;
    }
    return null;
  }

  bool _saysTheSame(Clause a, Clause b) =>
      a.type == b.type &&
      a.topic == b.topic &&
      a.date?.due == b.date?.due &&
      a.oldDate == b.oldDate &&
      a.extendByDays == b.extendByDays;

  PartTraits _traits(Piece piece) {
    final text = piece.normalised;
    final changes =
        _changeWords(text) ||
        _refuses(text) ||
        _illaCancels(piece) ||
        _noKind(text);
    final topic = _topics.topic(piece);
    final doubt = _doubt(piece);
    var rest = piece.text;
    for (final (pattern, _) in _subjects) {
      rest = rest.replaceAll(pattern, '');
    }
    return (
      topic: topic,
      acts: changes || _lexicon.has('submit', text),
      changes: changes,
      negates: _negated(text),
      asks: doubt == MessageClass.question && piece.dates.isEmpty,
      doubts: _lexicon.has('hearsay', text),
      onlySubject: _hasSubject(topic) && !_anyLetter.hasMatch(rest),
    );
  }

  bool _acts(Piece piece) => _traits(piece).acts;

  /// Whether [text] says no to something other than a day, as "not on
  /// Thursday" does.
  bool _negated(String text) =>
      _negation.hasMatch(text.replaceAll(_notDay, ''));

  /// "Postpone panna mudiyathu", "no chance of extension".
  bool _refuses(String text) =>
      _lexicon.has('noExtension', text) ||
      _splitter
          .segments(text)
          .any(
            (s) =>
                _negated(s) &&
                (_changeWords(s) || _lexicon.has('refusable', s)),
          );

  bool _changeWords(String text) =>
      _lexicon.has('change', text) ||
      _lexicon.has('postponed', text) ||
      _lexicon.has('extend', text) ||
      _lexicon.has('cancel', text);

  Piece _readPiece(String text, DateTime sentAt) {
    final normalised = _lexicon.normalise(text).replaceAll(_spaces, ' ');
    return (
      text: text,
      normalised: normalised,
      dates: _dates.read(_topics.withoutListed(normalised), sentAt),
    );
  }

  /// [MessageClass.question] or [MessageClass.hearsay], or null for neither.
  MessageClass? _doubt(Piece piece) {
    final text = piece.normalised;
    final start = text.replaceFirst(_leadingMarks, '');
    if (_questionStart.hasMatch(start) ||
        _endsAsking.hasMatch(text) ||
        _lexicon.has('question', text)) {
      return MessageClass.question;
    }
    return _lexicon.has('hearsay', text) ? MessageClass.hearsay : null;
  }

  MessageClass _classify(Piece piece, Topic topic) {
    final text = piece.normalised;
    if (_refuses(text)) return MessageClass.confirmation;
    // A class that moves or is off is not a task.
    final onlyClass =
        _lexicon.has('classWord', text) && _topics.kindWords(text).isEmpty;
    if (_lexicon.has('cancel', text) || _illaCancels(piece) || _noKind(text)) {
      return onlyClass ? MessageClass.unrelated : MessageClass.cancellation;
    }
    final postponed = _lexicon.has('postponed', text);
    if (_changeWords(text)) {
      if (onlyClass) return MessageClass.unrelated;
      final dated =
          _newDate(piece) != null || _dates.extendByDays(text) != null;
      if (dated) return MessageClass.change;
      return postponed ? MessageClass.postponedNoDate : MessageClass.unrelated;
    }
    if (piece.dates.isEmpty) return MessageClass.unrelated;
    return _lexicon.has('submit', text) ||
            topic.kind != null ||
            _isTopicDashDate(piece, topic)
        ? MessageClass.newDeadline
        : MessageClass.unrelated;
  }

  Clause _clause(
    MessageClass type,
    Topic topic,
    Piece piece,
    String text,
    DateTime sentAt,
  ) {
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
      date: type == MessageClass.change
          ? _afterOld(piece, date, oldDate, sentAt)
          : date,
      oldDate: oldDate,
      extendByDays: type == MessageClass.change
          ? _dates.extendByDays(piece.normalised)
          : null,
      text: text,
    );
  }

  /// "Friday quiz moved to Monday", sent on a Monday: the new day cannot be
  /// today, so it is the first Monday after the old date.
  DateReading? _afterOld(
    Piece piece,
    DateReading? date,
    DueDate? old,
    DateTime sentAt,
  ) {
    if (date == null || old == null || !old.day.isAfter(date.due.day)) {
      return date;
    }
    final today = DateTime(sentAt.year, sentAt.month, sentAt.day);
    final words = piece.normalised.substring(date.start, date.end);
    if (date.due.day != today || !_weekdayWord.hasMatch(words)) return date;
    final gap = (date.due.day.weekday - old.day.weekday) % 7;
    final day = DateTime(
      old.day.year,
      old.day.month,
      old.day.day + (gap == 0 ? 7 : gap),
    );
    return DateReading(
      due: DueDate(day: day, minuteOfDay: date.due.minuteOfDay),
      alternative: null,
      start: date.start,
      end: date.end,
    );
  }

  bool _isOld(Piece piece, DateReading date) =>
      _oldDateCueBefore.hasMatch(piece.normalised.substring(0, date.start)) ||
      _oldDateCueAfter.hasMatch(piece.normalised.substring(date.end)) ||
      _notBefore.hasMatch(piece.normalised.substring(0, date.start)) ||
      // "Friday quiz postponed", "Friday quiz moved to Monday": a date right
      // before the topic names which one, unless it is the last of several.
      (piece.dates.length == 1 || date != piece.dates.last) &&
          _startsTopic(piece.normalised.substring(date.end));

  bool _startsTopic(String after) {
    if (!after.startsWith(' ')) return false;
    final text = after.trimLeft();
    if (_subjects.any((s) => s.$1.matchAsPrefix(text) != null)) return true;
    final words = _word.allMatches(text).take(2).map((m) => m[0]!).toList();
    if (words.isEmpty) return false;
    bool isKind(String w) =>
        _lexicon.kindOf(w) != null || _aNumber.matchAsPrefix(w) != null;
    // The second word allows for a subject not on the list, as in "DSA quiz".
    final mayBeSubject =
        !_lexicon.knows(words.first) ||
        _lexicon.words('capitalAlias').contains(words.first);
    return isKind(words.first) ||
        words.length > 1 && mayBeSubject && isKind(words[1]);
  }

  /// The date a change moves to: the one after "to" or "is now", else the last
  /// that is not marked as the old one.
  DateReading? _newDate(Piece piece) {
    DateReading? last;
    for (final date in piece.dates) {
      if (_newDateCue.hasMatch(piece.normalised.substring(0, date.start))) {
        return date;
      }
      if (!_isOld(piece, date)) last = date;
    }
    return last;
  }

  DueDate? _oldDate(Piece piece) {
    final chosen = _newDate(piece);
    for (final date in piece.dates) {
      if (date != chosen && _isOld(piece, date)) return date.due;
    }
    return null;
  }

  /// "Quiz illa", "assignment 2 illa", "quiz Friday illa": "illa" closing a
  /// statement about a task. Elsewhere it only means "no".
  bool _illaCancels(Piece piece) {
    final text = piece.normalised.replaceFirst(_trailingMarks, '');
    final illa = _illaEnd.firstMatch(text);
    if (illa == null) return false;
    final before = text.substring(0, illa.start).trimRight();
    final kinds = _topics.kindWords(before).toList();
    final numbered = _aNumber.allMatches(before).toList();
    if (kinds.isEmpty && numbered.isEmpty) return false;
    final last = _word.allMatches(before).lastOrNull;
    if (last == null) return false;
    return kinds.any((k) => k.end == before.length) ||
        numbered.any((n) => n.end == before.length) ||
        piece.dates.any((d) => d.end >= before.length) ||
        _kindNumber.hasMatch(' ${last[0]}') && kinds.isNotEmpty;
  }

  /// "No quiz tomorrow".
  bool _noKind(String text) => _topics.kindWords(text).any((word) {
    if (!_dayFollows.hasMatch(text.substring(word.end))) return false;
    final upTo = text.substring(0, word.end);
    return _word
        .allMatches(upTo)
        .toList()
        .reversed
        .take(2)
        .any(
          (start) =>
              _lexicon.kindOf(upTo.substring(start.start)) != null &&
              _noBefore.hasMatch(upTo.substring(0, start.start)),
        );
  });

  /// "DBMS - Friday": a topic, a dash or colon and nothing but a date.
  bool _isTopicDashDate(Piece piece, Topic topic) => piece.dates.any((date) {
    final before = piece.normalised.substring(0, date.start);
    return _dashBefore.hasMatch(before) &&
        !_anyLetter.hasMatch(piece.normalised.substring(date.end)) &&
        !isEmptyTopic(topic);
  });
}
