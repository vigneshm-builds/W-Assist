/// Splits a message into clauses and says what each one does.
library;

import 'clause.dart';
import 'clause_action.dart';
import 'clause_dates.dart';
import 'clause_doubt.dart';
import 'clause_headings.dart';
import 'clause_splitter.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'export_parser.dart';
import 'lexicon.dart';
import 'model.dart';

final _dashBefore = unicodeRegExp(r'[\-–—:][ \t]*$');
final _numberFirst = unicodeRegExp(r'^(\d{1,2})[ \t]+(?=\p{L})');
final _endsInColon = unicodeRegExp(r'[:\-–—][^\p{L}\p{N}]*$');

/// Reads the clauses of a message.
class ClauseReader {
  final Lexicon _lexicon;
  final SubjectPatterns _subjects;

  late final _dates = DateReader(_lexicon);
  late final _splitter = ClauseSplitter(_lexicon, _subjects);
  late final _topics = TopicReader(_lexicon, _subjects);
  late final _actions = ActionReader(_lexicon, _topics, _splitter);
  late final _doubts = DoubtReader(_lexicon, _topics, _actions);
  late final _chooser = DateChooser(_lexicon, _topics, _dates);

  late final _alsoWord = wholeWord(_lexicon.words('also'));

  /// What may stand beside a date in a line that holds nothing else.
  late final _besideDate = unicodeRegExp(
    '^(?:[^\\p{L}\\p{N}]|'
    '${anyOf(wordsOf(_lexicon, ['dateLink', 'article', 'beforeDay']))}'
    '$notBeforeWord)*\$',
  );
  late final _besideGuess = unicodeRegExp(
    '^(?:[^\\p{L}\\p{N}]|or$notBeforeWord|'
    '${anyOf(wordsOf(_lexicon, ['dateLink', 'article', 'beforeDay', 'vocative', 'closingTag']))}'
    '$notBeforeWord)*\$',
  );
  late final _besideNewDay = unicodeRegExp(
    '^(?:[^\\p{L}\\p{N}]|'
    '${anyOf(wordsOf(_lexicon, ['dateLink', 'article', 'beforeDay', 'heldWord', 'onlyWord', 'vocative', 'isNow', 'newDate', 'newDay']))}'
    '$notBeforeWord)*\$',
  );
  late final _reasonFirst = unicodeRegExp(
    '^[^\\p{L}\\p{N}]*${anyOf(_lexicon.words('reasonWord'))}$notBeforeWord',
  );
  late final _described = unicodeRegExp(
    '$notAfterWord(?:(?<!be[ \\t]+)${anyOf(_lexicon.words('finishedWord'))}'
    '|^[ \\t]+${anyOf(_lexicon.words('linkingWord'))}[ \\t]+'
    '(?!${anyOf(_lexicon.words('stillDue'))}$notBeforeWord)\\p{L}+)'
    '(?:[^\\p{L}\\p{N}]|${anyOf(_lexicon.words('vocative'))}$notBeforeWord)*\$',
  );
  late final _closingTag = unicodeRegExp(
    '(?:[,;][ \\t]*|[ \\t]+|^)$notAfterWord'
    '${anyOf(_lexicon.words('closingTag'))}[ \\t]*\\?+[^\\p{L}\\p{N}]*\$',
    caseSensitive: false,
  );

  ClauseReader(Lexicon lexicon, List<Subject> subjects)
    : _lexicon = lexicon,
      _subjects = [
        for (final s in subjects)
          for (final alias in [s.name, ...s.aliases])
            if (alias.trim().isNotEmpty)
              (TopicReader.aliasPattern(lexicon, alias.trim()), s.name),
      ];

  /// The clauses of [message] that say something about a deadline.
  List<Clause> read(ChatMessage message) {
    if (isDeletedPlaceholder(message.text)) return const [];
    final clauses = <Clause>[];
    final headings = Headings();
    var previous = noTopic;
    // Where the clauses of the sentence before start.
    var latest = 0;
    // The tasks named by the lines right above, still without a day.
    final undated = <Topic>[];
    for (final sentence in _splitter.sentences(message.text)) {
      // The tag only asks for a nod; the clause still keeps it in its text.
      final bare = sentence.replaceFirst(_closingTag, '').trim();
      if (bare.isEmpty) continue;
      Piece read(String text) => _readPiece(text, message.sentAt);
      final whole = read(bare);
      // A list number or an emoji says nothing, so the topic carries past it.
      if (!anyLetter.hasMatch(bare) && whole.dates.isEmpty) continue;
      // "Quiz moved to friday. Not sure though."
      if (_doubts.isHedge(whole)) {
        for (var i = latest; i < clauses.length; i++) {
          clauses[i] = _asHearsay(clauses[i]);
        }
        continue;
      }

      final parts = _tasksOnly(
        _splitter.parts(
          bare,
          read,
          _traits,
          _topics.moreNumbers,
          (text) =>
              _topics.startsWithTopic(text) ||
              _topics.startsWithTopic(_lexicon.normalise(text)),
        ),
      );
      if (parts.isEmpty) continue;
      final off = [
        for (final clause in clauses.skip(latest))
          if (clause.type == MessageClass.postponedNoDate ||
              clause.type == MessageClass.cancellation)
            clause,
      ];
      if (off.isNotEmpty && _isNewDay(whole)) {
        latest = clauses.length;
        for (final clause in off) {
          clauses.add(_moved(clause, whole, sentence, message.sentAt));
        }
        // A line with only a day may also be one for the lines below.
        headings.day = _isOnlyDate(whole) ? whole : null;
        continue;
      }

      final own = [for (final part in parts) _topics.topic(part)];
      for (var i = 1; i < parts.length; i++) {
        final number = _loneNumber(parts[i]);
        if (number == null || own[i - 1].number == null) continue;
        own[i] = joinTopic(
          subject: noTopic,
          kind: own[i - 1].kind,
          number: number,
        );
      }

      final heading = _topics.header(whole);
      if (heading != null && !_traits(whole).changes) {
        latest = clauses.length;
        if (parts.length > 1) _share(parts, own, noTopic);
        for (final topic in parts.length > 1 ? own : [heading]) {
          previous = headings.add(topic);
          final day = headings.day;
          // "Friday:", then "DBMS": perhaps a timetable, not a task.
          if (day == null || previous.kind == null) {
            if (hasSubject(previous) && previous.kind != null) {
              undated.add(previous);
            }
            continue;
          }
          clauses.addAll(
            _numbered(
              MessageClass.newDeadline,
              previous,
              whole,
              day,
              sentence,
              message.sentAt,
            ),
          );
          headings.use();
        }
        continue;
      }
      // "DBMS assignment 2 is uploaded", then "Due friday".
      final completes =
          _lexicon.has('submit', whole.normalised) &&
          previous.kind != null &&
          clauses.skip(latest).every((c) => c.date == null);
      latest = clauses.length;
      if (!headings.awaitsDate && !completes && _isDayLine(whole, own)) {
        headings.day = whole;
        continue;
      }
      if (whole.dates.isNotEmpty && !_chooser.hasOnlyTime(whole)) {
        headings.day = null;
      }

      if (hasSubject(headings.current) &&
          own.any((t) => hasSubject(t) && !sameSubject(t, headings.current))) {
        headings.clear();
      }
      final found = <Clause>[];
      for (final header
          in own.any(hasSubject)
              ? [headings.current]
              : headings.above(namesTask: !own.every(isEmptyTopic))) {
        final topics = [...own];
        _share(parts, topics, header);
        previous = _classifyAll(
          parts,
          topics,
          previous,
          headings.day,
          asksAll: _asksAll(whole, parts),
          emit: (type, i, source) {
            for (final clause in _numbered(
              type,
              topics[i],
              parts[i],
              source,
              parts.length == 1 ? sentence : parts[i].text,
              message.sentAt,
            )) {
              if (!found.any((c) => _saysTheSame(c, clause))) found.add(clause);
            }
          },
        );
      }
      if (found.isNotEmpty) headings.use();
      // "DBMS assignment", then "OS record due friday": both are.
      final due = found.firstOrNull;
      if (due != null && due.type == MessageClass.newDeadline) {
        for (final topic in undated) {
          if (found.any((c) => _isSameTask(c.topic, topic))) continue;
          clauses.add(_withTopic(due, topic));
        }
      }
      undated.clear();
      clauses.addAll(found);
    }
    return clauses;
  }

  /// [parts] without those about another thing, such as "seminar moved to
  /// friday", which would borrow the task beside them.
  List<Piece> _tasksOnly(List<Piece> parts) => [
    for (final part in parts)
      if (!_isOfAnother(part, alone: parts.length == 1)) part,
  ];

  bool _isOfAnother(Piece part, {required bool alone}) {
    final topic = _topics.topic(part);
    return topic.kind == null &&
        topic.number == null &&
        topic.unknownSubject == null &&
        !(alone && topic.subject != null) &&
        _actions.isOfAnother(part);
  }

  /// Decides what each part does and hands every one that says something to
  /// [emit], with the part that holds its date. Returns the last topic.
  Topic _classifyAll(
    List<Piece> parts,
    List<Topic> topics,
    Topic previous,
    Piece? day, {
    required bool asksAll,
    required void Function(MessageClass type, int part, Piece source) emit,
  }) {
    var last = previous;
    MessageClass? doubt = asksAll ? MessageClass.question : null;
    var reach = DoubtReach.sentence;
    var asksChange = false, open = false;
    final types = <MessageClass>[];
    for (var i = 0; i < parts.length; i++) {
      // A topic from an earlier sentence needs something to happen to it.
      if (isEmptyTopic(topics[i]) && _acts(parts[i])) topics[i] = last;
      if (!isEmptyTopic(topics[i])) last = topics[i];
      final own = _doubts.read(parts[i]);
      final kind = switch (own?.kind) {
        DoubtKind.question => MessageClass.question,
        DoubtKind.hearsay => MessageClass.hearsay,
        null => null,
      };
      final free =
          !asksAll &&
          (_escapes(parts[i], reach, asksChange) ||
              open && topics[i].kind != null && _states(parts[i]));
      types.add(
        kind ?? (free ? null : doubt) ?? _classify(parts[i], topics[i]),
      );
      if (own == null || i > 0 && _isRemark(parts[i])) continue;
      if (own.reach == DoubtReach.itself) continue;
      doubt = kind;
      reach = own.reach;
      asksChange = _actions.mentionsChange(parts[i].normalised);
      open = _isOpen(parts[i]);
    }
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (types[i] == MessageClass.newDeadline && _chooser.hasOnlyTime(part)) {
        // "DBMS quiz tomorrow 10 am, OS quiz 8 pm" is not about tonight.
        final from = _dayBefore(parts, types, i) ?? day;
        emit(
          types[i],
          i,
          from == null ? part : _chooser.withTimeOf(part, from),
        );
        continue;
      }
      // "DBMS quiz tomorrow 10 am, changed to 2 pm".
      if (_movesTime(part, types[i])) {
        final from = _dayBefore(parts, types, i);
        if (from != null) {
          emit(MessageClass.change, i, _chooser.withTimeOf(part, from));
          continue;
        }
      }
      if (types[i] != MessageClass.unrelated) {
        emit(types[i], i, part);
        continue;
      }
      if (!_namesTask(part)) continue;
      final donor = _donor(parts, types, i);
      if (donor != null) {
        emit(types[donor], i, _chooser.withTimeOf(part, parts[donor]));
      } else if (day != null && topics[i].kind != null) {
        emit(MessageClass.newDeadline, i, _chooser.withTimeOf(part, day));
      }
    }
    return last;
  }

  /// Whether [part] is a statement although a part before it is in doubt. What
  /// follows a request is one when it says what has happened or is due; what
  /// follows a question, when it tells everyone to submit and the question is
  /// not about a change.
  bool _escapes(Piece part, DoubtReach reach, bool asksChange) =>
      switch (reach) {
        DoubtReach.request =>
          _acts(part) && _actions.pendingVerb(part.normalised) == null,
        DoubtReach.question => !asksChange && _doubts.isOrder(part),
        DoubtReach.itself || DoubtReach.sentence => false,
      };

  /// Whether a doubt in [part] is about no day and no change, so that a day
  /// stated after it stands. "Not sure" alone is about what follows.
  bool _isOpen(Piece part) =>
      part.dates.isEmpty &&
      !_actions.mentionsChange(part.normalised) &&
      !_doubts.isHedge(part);

  /// "Submission is tomorrow": a day and more than a day, and no change.
  /// After "when is the quiz", "friday or monday" is still the question.
  bool _states(Piece part) =>
      !_actions.mentionsChange(part.normalised) &&
      _chooser.first(part) != null &&
      !_isOnlyDate(part, _besideGuess);

  /// A final "?" asks about the whole sentence, unless the last part opens a
  /// question of its own.
  bool _asksAll(Piece whole, List<Piece> parts) =>
      DoubtReader.endsAsking(whole.normalised) &&
      !(parts.length > 1 && _doubts.opensOwnQuestion(parts.last));

  /// "Might be tough", "anyone done?": a doubt about nothing named in it.
  bool _isRemark(Piece part) =>
      part.dates.isEmpty &&
      isEmptyTopic(_topics.topic(part)) &&
      !_traits(part).changes;

  /// "It will be on friday", "Date: friday": only the day of what was called
  /// off or postponed right before.
  bool _isNewDay(Piece whole) =>
      !_endsInColon.hasMatch(whole.text) &&
      _doubts.read(whole) == null &&
      _chooser.first(whole) != null &&
      _isOnlyDate(whole, _besideNewDay);

  /// "Friday:", "Due tomorrow:": a day for the lines below.
  bool _isDayLine(Piece whole, List<Topic> topics) {
    if (whole.dates.length != 1 || !topics.every(isEmptyTopic)) return false;
    if (_isOnlyDate(whole)) return true;
    return _endsInColon.hasMatch(whole.text) &&
        !_traits(whole).changes &&
        _doubts.read(whole) == null &&
        !_lexicon.has('classWord', whole.normalised) &&
        _chooser.first(whole) != null;
  }

  /// The 2 of "2 monday", or null.
  int? _loneNumber(Piece piece) {
    final match = _numberFirst.firstMatch(piece.normalised);
    final day = piece.dates.firstOrNull;
    if (match == null || day == null || day.start < match.end) return null;
    final rest = piece.normalised.substring(match.end, day.start);
    return _besideDate.hasMatch(rest) ? int.parse(match[1]!) : null;
  }

  bool _isOnlyDate(Piece piece, [RegExp? beside]) {
    if (piece.dates.isEmpty) return false;
    var rest = piece.normalised;
    for (final date in piece.dates.reversed) {
      rest = rest.replaceRange(date.start, date.end, ' ');
    }
    return (beside ?? _besideDate).hasMatch(rest);
  }

  /// A part with no subject takes the one before; a part with a subject but no
  /// kind takes the kind of the next or, when it has its own date or nothing
  /// else to say and no later part has a kind, of the one before. A [header]
  /// line fills what is missing.
  void _share(List<Piece> parts, List<Topic> topics, Topic header) {
    for (var i = 0; i < topics.length; i++) {
      final from = i == 0 ? header : topics[i - 1];
      final t = topics[i];
      topics[i] = isEmptyTopic(t)
          ? from
          : joinTopic(
              // A fee is owed for the year, not for the subject before it.
              subject: hasSubject(t) || t.kind == TaskKind.fee ? t : from,
              kind: t.kind ?? header.kind,
              number: t.number,
            );
    }
    for (var i = topics.length - 2; i >= 0; i--) {
      final t = topics[i];
      final ofClass =
          _lexicon.has('classWord', parts[i].normalised) &&
          !_topics.isBare(parts[i]);
      if (!hasSubject(t) || t.kind != null || ofClass) continue;
      topics[i] = joinTopic(
        subject: t,
        kind: topics[i + 1].kind,
        number: t.number,
      );
    }
    for (var i = 1; i < topics.length; i++) {
      final t = topics[i];
      if (!hasSubject(t) ||
          t.kind != null ||
          parts[i].dates.isEmpty &&
              !_alsoWord.hasMatch(parts[i].normalised) &&
              !_topics.isBare(parts[i]) ||
          _lexicon.has('classWord', parts[i].normalised)) {
        continue;
      }
      topics[i] = joinTopic(
        subject: t,
        kind: topics[i - 1].kind,
        number: t.number,
      );
    }
  }

  /// Whether [part] names a task without its day: a kind of work of its own,
  /// whatever else it says of it, or a subject alone.
  bool _namesTask(Piece part) {
    final topic = _topics.topic(part);
    if (part.dates.isNotEmpty || isEmptyTopic(topic)) return false;
    final bare = _topics.isBare(part);
    if (_lexicon.has('classWord', part.normalised)) {
      return bare && topic.kind != null;
    }
    return bare ||
        topic.kind != null &&
            !_actions.mentionsChange(part.normalised) &&
            _doubts.read(part) == null &&
            !_isSettled(part);
  }

  /// "Record done", "record is tough", "due to the exam": a task that is over,
  /// only described, or the reason for something else.
  bool _isSettled(Piece part) {
    final text = part.normalised;
    return _reasonFirst.hasMatch(text) ||
        _topics
            .kindWords(text)
            .any((k) => _described.hasMatch(text.substring(k.end)));
  }

  /// Whether [part], read as [type], moves a task to another time and names
  /// no day.
  bool _movesTime(Piece part, MessageClass type) =>
      _chooser.hasOnlyTime(part) &&
      _doubts.read(part) == null &&
      (type == MessageClass.change ||
          _actions.read(part).moves &&
              !_lexicon.has('classWord', part.normalised));

  /// The last deadline before part [i] that names a day.
  Piece? _dayBefore(List<Piece> parts, List<MessageClass> types, int i) {
    for (var j = i - 1; j >= 0; j--) {
      if (types[j] == MessageClass.newDeadline &&
          !_chooser.hasOnlyTime(parts[j])) {
        return parts[j];
      }
    }
    return null;
  }

  /// The part that says what becomes of part [i], which only names a task: a
  /// later one, as for "DBMS" in "DBMS and OS assignment friday", or the one
  /// before, as in "submit DBMS assignment by friday and OS record". Only "OS
  /// also" takes more than the date of a deadline from the one before.
  int? _donor(List<Piece> parts, List<MessageClass> types, int i) {
    bool says(int j) =>
        types[j] != MessageClass.unrelated &&
        (types[j] != MessageClass.question || parts[j].dates.isNotEmpty);
    final also = _alsoWord.hasMatch(parts[i].normalised);
    int? before;
    for (var j = i - 1; j >= 0 && before == null; j--) {
      if (!says(j)) continue;
      if (!also && types[j] != MessageClass.newDeadline) break;
      before = j;
    }
    for (var j = i + 1; j < parts.length; j++) {
      if (!says(j)) continue;
      // "Tomorrow DBMS quiz, OS record, friday CN quiz": days come first.
      final daysFirst =
          before != null &&
          parts[j].dates.isNotEmpty &&
          _opensWithDate(parts[before]) &&
          _opensWithDate(parts[j]);
      return daysFirst ? before : j;
    }
    return before;
  }

  bool _opensWithDate(Piece part) =>
      part.dates.isNotEmpty &&
      _besideDate.hasMatch(
        part.normalised.substring(0, part.dates.first.start),
      );

  bool _isSameTask(Topic a, Topic b) =>
      sameSubject(a, b) &&
      a.kind == b.kind &&
      (a.number == b.number || a.number == null || b.number == null);

  Clause _withTopic(Clause c, Topic topic) => Clause(
    type: c.type,
    topic: topic,
    date: c.date,
    oldDate: c.oldDate,
    extendByDays: c.extendByDays,
    text: c.text,
  );

  bool _saysTheSame(Clause a, Clause b) =>
      a.type == b.type &&
      a.topic == b.topic &&
      a.date?.due == b.date?.due &&
      a.oldDate == b.oldDate &&
      a.extendByDays == b.extendByDays;

  PartTraits _traits(Piece piece) {
    final text = piece.normalised;
    final action = _actions.read(piece);
    final topic = _topics.topic(piece);
    final doubt = _doubts.read(piece);
    var rest = piece.text;
    for (final (pattern, _) in _subjects) {
      rest = rest.replaceAll(pattern, '');
    }
    return (
      topic: topic,
      changes: action.refuses || action.cancels || action.moves,
      negates: action.negates,
      refuses: action.refuses,
      asks: doubt?.kind == DoubtKind.question && piece.dates.isEmpty,
      doubted: doubt != null,
      remarks: _lexicon.has('hearsay', text) && !_doubts.isHedge(piece),
      orders: _doubts.isOrder(piece),
      supposes: _doubts.supposes(piece),
      open: doubt != null && _isOpen(piece),
      states: doubt == null && _states(piece),
      pending: _actions.pendingVerb(text) != null,
      deniesDay:
          piece.dates.isNotEmpty &&
          _chooser.first(piece) == null &&
          !action.refuses &&
          !action.cancels &&
          !action.moves,
      hasDate: piece.dates.isNotEmpty,
      onlyDate: _isOnlyDate(piece),
      complete:
          doubt == null && _classify(piece, topic) != MessageClass.unrelated,
      numberAndDate: _loneNumber(piece) != null,
      onlySubject: hasSubject(topic) && !anyLetter.hasMatch(rest),
    );
  }

  /// Whether [piece] says that something happens to a task.
  bool _acts(Piece piece) =>
      _traits(piece).changes || _lexicon.has('submit', piece.normalised);

  Piece _readPiece(String text, DateTime sentAt) {
    final normalised = _lexicon
        .normalise(straightApostrophes(text))
        .replaceAll(spaces, ' ');
    return (
      text: text,
      normalised: normalised,
      dates: _dates.read(_topics.withoutListed(normalised), sentAt),
    );
  }

  MessageClass _classify(Piece piece, Topic topic) {
    final text = piece.normalised;
    final action = _actions.read(piece);
    if (action.refuses) return MessageClass.confirmation;
    final dated =
        action.moves &&
        (_chooser.change(piece, action).date != null ||
            _dates.extendByDays(text) != null);
    if (action.cancels || action.moves) {
      // A class that moves or is off is not a task.
      if (_lexicon.has('classWord', text) && _topics.kindWords(text).isEmpty) {
        return MessageClass.unrelated;
      }
      if (dated) return MessageClass.change;
      if (action.cancels) return MessageClass.cancellation;
      return action.postpones
          ? MessageClass.postponedNoDate
          : MessageClass.unrelated;
    }
    if (_chooser.first(piece) == null) return MessageClass.unrelated;
    return _lexicon.has('submit', text) ||
            topic.kind != null ||
            _isTopicDashDate(piece, topic)
        ? MessageClass.newDeadline
        : MessageClass.unrelated;
  }

  /// One clause for each number in [part], as in "assignment 2 and 3", with
  /// the dates of [source].
  Iterable<Clause> _numbered(
    MessageClass type,
    Topic topic,
    Piece part,
    Piece source,
    String text,
    DateTime sentAt,
  ) sync* {
    final numbers = [
      topic.number,
      if (topic.number != null) ..._topics.moreNumbers(part),
    ];
    for (final number in numbers) {
      yield _clause(
        type,
        joinTopic(subject: topic, kind: topic.kind, number: number),
        source,
        text,
        sentAt,
      );
    }
  }

  Clause _clause(
    MessageClass type,
    Topic topic,
    Piece piece,
    String text,
    DateTime sentAt,
  ) {
    final any = _chooser.dates(piece).firstOrNull;
    final (:date, old: oldDate) = switch (type) {
      MessageClass.cancellation => (date: null, old: any?.due),
      MessageClass.change || MessageClass.postponedNoDate => _chooser.change(
        piece,
        _actions.read(piece),
      ),
      _ => (date: _chooser.first(piece) ?? any, old: null),
    };
    final change = type == MessageClass.change;
    return Clause(
      type: type,
      topic: topic,
      date: change ? _chooser.afterOld(piece, date, oldDate, sentAt) : date,
      oldDate: oldDate,
      extendByDays: change ? _dates.extendByDays(piece.normalised) : null,
      text: text,
    );
  }

  /// The task that [off] calls off or postpones, moved to the day in [piece].
  Clause _moved(Clause off, Piece piece, String text, DateTime sentAt) {
    final old = off.oldDate;
    final date = _chooser.afterOld(piece, _chooser.first(piece), old, sentAt);
    return Clause(
      type: MessageClass.change,
      topic: off.topic,
      date: date,
      oldDate: old?.day == date?.due.day ? null : old,
      extendByDays: null,
      text: text,
    );
  }

  Clause _asHearsay(Clause c) => switch (c.type) {
    MessageClass.newDeadline ||
    MessageClass.change ||
    MessageClass.cancellation ||
    MessageClass.postponedNoDate => Clause(
      type: MessageClass.hearsay,
      topic: c.topic,
      date: c.date,
      oldDate: null,
      extendByDays: null,
      text: c.text,
    ),
    _ => c,
  };

  /// "DBMS - Friday": a topic, a dash or colon and nothing but a date.
  bool _isTopicDashDate(Piece piece, Topic topic) => piece.dates.any((date) {
    final before = piece.normalised.substring(0, date.start);
    return _dashBefore.hasMatch(before) &&
        !anyLetter.hasMatch(piece.normalised.substring(date.end)) &&
        !isEmptyTopic(topic);
  });
}
