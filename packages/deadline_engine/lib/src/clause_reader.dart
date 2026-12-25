/// Splits a message into clauses and says what each one does.
library;

import 'clause.dart';
import 'clause_action.dart';
import 'clause_dates.dart';
import 'clause_doubt.dart';
import 'clause_headings.dart';
import 'clause_sharing.dart';
import 'clause_splitter.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'correction_reader.dart';
import 'date_reader.dart';
import 'export_parser.dart';
import 'lexicon.dart';
import 'model.dart';

final _endsInColon = unicodeRegExp(r'[:\-–—][^\p{L}\p{N}]*$');

/// The commas in "6, 7 and 8 Jan".
final _dayListComma = RegExp(
  r'(?<=\b\d{1,2}(?:st|nd|rd|th)?),[ \t]*'
  r'(?=(?:\d{1,2}(?:st|nd|rd|th)?,[ \t]*)*\d{1,2}(?:st|nd|rd|th)?[ \t]*'
  r'(?:and|&)[ \t]*\d{1,2}(?:st|nd|rd|th)?[ \t]*[a-z]{3})',
  caseSensitive: false,
);

/// Reads the clauses of a message.
class ClauseReader {
  final Lexicon _lexicon;
  final SubjectPatterns _subjects;

  late final _dates = DateReader(_lexicon);
  late final _corrections = CorrectionReader(
    _lexicon,
    _dates,
    namesWork: (text) {
      final topic = _topics.topic(_readPiece(text, DateTime(2000)));
      return hasSubject(topic) || topic.kind != null;
    },
  );
  late final _splitter = ClauseSplitter(_lexicon, _subjects);
  late final _topics = TopicReader(_lexicon, _subjects);
  late final _actions = ActionReader(_lexicon, _topics, _splitter);
  late final _doubts = DoubtReader(_lexicon, _topics, _actions);
  late final _chooser = DateChooser(_lexicon, _topics, _dates);
  late final _sharer = Sharer(_lexicon, _topics, _actions, _doubts, _chooser);

  /// What may stand beside a date in a line that holds nothing else.
  late final _besideDate = besideDay(_lexicon);
  late final _besideGuess = besideDay(
    _lexicon,
    ['vocative', 'closingTag'],
    ['or'],
  );
  late final _besideNewDay = besideDay(_lexicon, [
    'heldWord',
    'onlyWord',
    'vocative',
    'isNow',
    'newDate',
    'newDay',
    'teacher',
    'toldWord',
  ]);
  late final _reasonFirst = opensWith(_lexicon, 'reasonWord');
  late final _insteadFirst = opensWith(_lexicon, 'insteadWord');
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
    Clause? correction(String text) =>
        _corrections.read(text, message.sentAt, message: message.text);
    if (correction(message.text) case final only?) return [only];
    final clauses = _readAt(message.text, message.sentAt);
    final passed = _ofPassedTimes(message, isAll: clauses.isEmpty);
    if (clauses.isEmpty && passed.isEmpty) {
      return [
        ..._splitter.sentences(message.text).map(correction).nonNulls.take(1),
      ];
    }
    return [
      for (final clause in clauses)
        if (clause.date != null || !passed.any((c) => c.text == clause.text))
          clause,
      ...passed,
    ];
  }

  /// "Quiz time changed to 3 pm", sent at 6 pm: for the day that the deadline
  /// already has. Only changes, unless this [isAll] the message says.
  List<Clause> _ofPassedTimes(ChatMessage message, {required bool isAll}) {
    final sent = message.sentAt;
    final text = _lexicon.normalise(straightApostrophes(message.text));
    if (_dates.clockTimes(text).every((t) => t.minute > minuteSent(sent))) {
      return const [];
    }
    final today = DateTime(sent.year, sent.month, sent.day);
    bool counts(Clause c) => switch (c.type) {
      MessageClass.change => !c.isCorrection,
      MessageClass.newDeadline =>
        isAll && (!isEmptyTopic(c.topic) || _lexicon.has('submit', text)),
      _ => false,
    };
    return [
      for (final clause in _readAt(message.text, today).where(counts))
        if (clause.date case final date? when date.dayAssumed)
          if (date.due.minuteOfDay! <= minuteSent(sent)) clause,
    ];
  }

  List<Clause> _readAt(String message, DateTime sentAt) {
    final clauses = <Clause>[];
    final headings = Headings();
    var previous = noTopic;
    // Where the clauses of the sentence before start.
    var latest = 0;
    // The tasks named by the lines right above, still without a day.
    final undated = <Topic>[];
    for (final sentence in _splitter.sentences(message)) {
      // The tag only asks for a nod; the clause still keeps it in its text.
      final bare = sentence
          .replaceFirst(_closingTag, '')
          .replaceAll(_dayListComma, ' and ')
          .trim();
      if (bare.isEmpty) continue;
      Piece read(String text) => _readPiece(text, sentAt);
      final whole = read(bare);
      // A list number or an emoji says nothing, so the topic carries past it.
      if (!anyLetter.hasMatch(bare) && whole.dates.isEmpty) continue;
      // "Quiz moved to friday. Not sure though."
      final takesBack = _doubts.takesBack(whole);
      if (takesBack || _doubts.isHedge(whole)) {
        for (var i = latest; i < clauses.length; i++) {
          clauses[i] = clauses[i].asHearsay(disowns: takesBack);
        }
        // "Fake news, no extension" says more.
        if (!takesBack) continue;
      }
      // "DBMS quiz friday. Sorry, thursday."
      final right = _corrections.after(clauses, sentence, message, sentAt);
      if (right.isNotEmpty) {
        latest = clauses.length;
        clauses.addAll(right);
        continue;
      }

      final all = _splitter.parts(
        bare,
        read,
        _traits,
        _topics.moreNumbers,
        (text) =>
            _topics.startsWithTopic(text) ||
            _topics.startsWithTopic(_lexicon.normalise(text)),
      );
      final cut = [
        for (final part in all)
          if (!_isOfAnother(part.piece)) part,
      ];
      final unknown = _ofUnknown(
        all,
        sentence,
        sentAt,
        asksAll: DoubtReader.endsAsking(whole.normalised),
      ).toList();
      if (cut.isEmpty) {
        if (unknown.isNotEmpty) latest = clauses.length;
        clauses.addAll(unknown);
        continue;
      }
      final parts = [for (final part in cut) part.piece];
      final off = [
        for (final clause in clauses.skip(latest))
          if (clause.type == MessageClass.postponedNoDate ||
              clause.type == MessageClass.cancellation)
            clause,
      ];
      if (off.isNotEmpty && _isNewDay(whole)) {
        latest = clauses.length;
        for (final clause in off) {
          clauses.add(_chooser.moved(clause, whole, sentence, sentAt));
        }
        // A line with only a day may also be one for the lines below.
        headings.day = isOnlyDate(whole, _besideDate) ? whole : null;
        continue;
      }
      if (_isNewDay(whole) && _chooser.keepDay(clauses, latest, whole)) {
        continue;
      }

      final own = [for (final part in parts) _topics.topic(part)];
      for (var i = 1; i < parts.length; i++) {
        final number = loneNumber(parts[i], _besideDate);
        if (number == null || own[i - 1].number == null) continue;
        own[i] = joinTopic(
          subject: noTopic,
          kind: own[i - 1].kind,
          number: number,
        );
      }

      final heading = _topics.header(whole);
      if (heading != null &&
          !_traits(whole).changes &&
          !_sharer.isSettled(whole)) {
        latest = clauses.length;
        if (parts.length > 1) _sharer.share(parts, own, noTopic);
        for (final topic in parts.length > 1 ? own : [heading]) {
          previous = headings.add(topic);
          final day = headings.day;
          // "Friday:", then "DBMS": perhaps a timetable, not a task.
          if (day == null || previous.kind == null) {
            if (hasSubject(previous) &&
                previous.kind != null &&
                !DoubtReader.endsAsking(whole.normalised)) {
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
              sentAt,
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
        _sharer.share(parts, topics, header);
        previous = _classifyAll(
          cut,
          topics,
          previous,
          headings.day,
          sentAt,
          asksAll: _asksAll(whole, parts),
          emit: (type, i, source, [lender]) {
            final borrowed =
                type == MessageClass.newDeadline &&
                _sharer.borrowsDay(parts, i, lender);
            for (final clause in _numbered(
              type,
              topics[i],
              parts[i],
              source,
              parts.length == 1 ? sentence : parts[i].text,
              sentAt,
            )) {
              if (found.any((c) => saysTheSame(c, clause))) continue;
              found.add(clause.copyWith(dayBorrowed: borrowed));
            }
          },
        );
      }
      if (found.isNotEmpty) headings.use();
      // "DBMS assignment", then "OS record due friday": both are.
      final due = found.firstOrNull;
      if (due != null && due.type == MessageClass.newDeadline) {
        for (final topic in undated) {
          if (found.any((c) => isSameTask(c.topic, topic))) continue;
          clauses.add(due.copyWith(topic: topic, dayBorrowed: true));
        }
      }
      undated.clear();
      clauses
        ..addAll(found)
        ..addAll(unknown);
    }
    return clauses;
  }

  /// Whether [part] is about a change to something else than a task. It
  /// borrows no topic from the parts beside it.
  bool _isOfAnother(Piece part) {
    final topic = _topics.topic(part);
    return topic.kind == null &&
        topic.number == null &&
        topic.unknownSubject == null &&
        _actions.otherThing(part) != null;
  }

  /// The changes to things nobody knows in [parts], such as "seminar moved to
  /// friday", with the subject if they name one. What comes before a part may put it in doubt.
  Iterable<Clause> _ofUnknown(
    List<Part> parts,
    String sentence,
    DateTime sentAt, {
    required bool asksAll,
  }) sync* {
    var doubt = asksAll ? DoubtKind.question : null;
    for (final (:piece, apart: _) in parts) {
      doubt ??= _doubts.read(piece)?.kind;
      if (!_isOfAnother(piece)) continue;
      final unknown = _actions.otherThing(piece)?.unknown;
      if (unknown == null) continue;
      final topic = Topic(
        subject: _topics.topic(piece).subject,
        kind: null,
        number: null,
        unknownSubject: unknown,
      );
      final type = switch (doubt) {
        DoubtKind.question => MessageClass.question,
        DoubtKind.hearsay => MessageClass.hearsay,
        null => _classify(piece, topic),
      };
      if (type == MessageClass.unrelated) continue;
      final text = parts.length == 1 ? sentence : piece.text;
      yield _clause(type, topic, piece, text, sentAt);
    }
  }

  /// Decides what each part does and hands every one that says something to
  /// [emit], with the part that holds its date and, when that is another one,
  /// the piece that lends its day. Returns the last topic.
  Topic _classifyAll(
    List<Part> cut,
    List<Topic> topics,
    Topic previous,
    Piece? day,
    DateTime sentAt, {
    required bool asksAll,
    required void Function(MessageClass, int part, Piece source, [Piece?]) emit,
  }) {
    final parts = [for (final part in cut) part.piece];
    var last = previous;
    MessageClass? doubt = asksAll ? MessageClass.question : null;
    var reach = DoubtReach.sentence;
    var asksChange = false, aside = false, dated = false;
    // Where a comma ends the doubt, if what follows then states a day.
    int? end;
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
      if (aside && cut[i].apart) end ??= i;
      final kindBeside = dated ? _topics.topic(parts[i]).kind : topics[i].kind;
      if (end != null &&
          own == null &&
          !asksAll &&
          kindBeside != null &&
          _states(parts[i])) {
        for (var j = end; j < i; j++) {
          if (_doubts.read(parts[j]) == null) {
            types[j] = _classify(parts[j], topics[j]);
          }
        }
        (doubt, aside, end) = (null, false, null);
      }
      final free = !asksAll && _escapes(parts[i], reach, asksChange);
      types.add(
        kind ?? (free ? null : doubt) ?? _classify(parts[i], topics[i]),
      );
      if (own == null || i > 0 && _isRemark(parts[i])) continue;
      if (own.reach == DoubtReach.itself) continue;
      doubt = kind;
      reach = own.reach;
      asksChange = _actions.mentionsChange(parts[i].normalised);
      aside = _doubts.isAside(parts[i]);
      dated = parts[i].dates.isNotEmpty;
      end = null;
    }
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (types[i] == MessageClass.newDeadline && _chooser.hasOnlyTime(part)) {
        // "DBMS quiz tomorrow 10 am, OS quiz 8 pm" is not about tonight.
        final from = _sharer.dayBefore(parts, types, i) ?? day;
        emit(
          types[i],
          i,
          from == null ? part : _chooser.withTimeOf(part, from),
          from,
        );
        continue;
      }
      // "DBMS quiz tomorrow 10 am, changed to 2 pm".
      if (_movesTime(part, types[i])) {
        final from = _sharer.dayBefore(parts, types, i);
        if (from != null) {
          emit(MessageClass.change, i, _chooser.withTimeOf(part, from));
          continue;
        }
      }
      if (types[i] != MessageClass.unrelated) {
        emit(types[i], i, part);
        continue;
      }
      final donor = _sharer.donor(parts, types, i);
      if (!_sharer.namesTask(parts, types, i, donor)) continue;
      if (donor != null) {
        final (type, said) = _sharer.taken(parts, types, i, donor, sentAt);
        emit(type, i, said, parts[donor]);
      } else if (day != null && topics[i].kind != null) {
        emit(MessageClass.newDeadline, i, _chooser.withTimeOf(part, day), day);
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
        DoubtReach.question => !asksChange && _doubts.tellsLastDay(part),
        DoubtReach.itself || DoubtReach.sentence => false,
      };

  /// "Submission is tomorrow": a day and more than a day, and no change.
  /// After "when is the quiz", "friday or monday" is still the question.
  bool _states(Piece part) =>
      !_actions.mentionsChange(part.normalised) &&
      _chooser.first(part) != null &&
      !isOnlyDate(part, _besideGuess);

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
      isOnlyDate(whole, _besideNewDay);

  /// "Due to holiday tomorrow", "instead of OS quiz friday": no task is due on
  /// that day. "Due to OS exam on friday" still announces the exam.
  bool _isReason(Piece part) {
    final text = part.normalised;
    if (!_reasonFirst.hasMatch(text)) return false;
    final kind = _topics.kindWords(text).firstOrNull;
    return kind == null ||
        _insteadFirst.hasMatch(text) && kind.start < part.dates.first.start;
  }

  /// "Friday:", "Due tomorrow:": a day for the lines below.
  bool _isDayLine(Piece whole, List<Topic> topics) {
    if (whole.dates.length != 1 || !topics.every(isEmptyTopic)) return false;
    if (isOnlyDate(whole, _besideDate)) return true;
    return _endsInColon.hasMatch(whole.text) &&
        !_traits(whole).changes &&
        _doubts.read(whole) == null &&
        !_lexicon.has('classWord', whole.normalised) &&
        _chooser.first(whole) != null;
  }

  /// Whether [part], read as [type], moves a task to another time and names
  /// no day.
  bool _movesTime(Piece part, MessageClass type) =>
      _chooser.hasOnlyTime(part) &&
      _doubts.read(part) == null &&
      (type == MessageClass.change ||
          _actions.read(part).moves &&
              !_lexicon.has('classWord', part.normalised));

  PartTraits _traits(Piece piece) {
    final text = piece.normalised;
    final action = _actions.read(piece);
    final topic = _topics.topic(piece);
    final doubt = _doubts.read(piece);
    final changes = action.refuses || action.cancels || action.moves;
    var rest = piece.text;
    for (final (pattern, _) in _subjects) {
      rest = rest.replaceAll(pattern, '');
    }
    return (
      topic: topic,
      changes: changes,
      negates: action.negates,
      refuses: action.refuses,
      asks: doubt?.kind == DoubtKind.question && piece.dates.isEmpty,
      doubted: doubt != null,
      remarks: _doubts.isRumour(text) && !_doubts.isHedge(piece),
      disowns: _doubts.disowns(piece),
      wishes: _doubts.isWish(text),
      orders: _doubts.isOrder(piece),
      tellsLastDay: _doubts.tellsLastDay(piece),
      supposes: _doubts.supposes(piece),
      aside: doubt != null && _doubts.isAside(piece),
      states: doubt == null && _states(piece),
      pending: _actions.pendingVerb(text) != null,
      deniesDay:
          piece.dates.isNotEmpty && _chooser.first(piece) == null && !changes,
      hasDate: piece.dates.isNotEmpty,
      onlyDate: isOnlyDate(piece, _besideDate),
      complete:
          doubt == null && _classify(piece, topic) != MessageClass.unrelated,
      numberAndDate: loneNumber(piece, _besideDate) != null,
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
    final type = _classifyDated(piece, topic);
    return type == MessageClass.unrelated && _hint(piece, topic) != null
        ? MessageClass.change
        : type;
  }

  /// What "DBMS quiz 2 days earlier" says of a task without giving a date.
  TimeHint? _hint(Piece piece, Topic topic) =>
      topic.kind == null || _chooser.first(piece) != null
      ? null
      : _dates.hint(piece.normalised);

  MessageClass _classifyDated(Piece piece, Topic topic) {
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
      return action.postpones || _chooser.hasReasonDay(piece)
          ? MessageClass.postponedNoDate
          : MessageClass.unrelated;
    }
    if (_chooser.first(piece) == null || _isReason(piece)) {
      return MessageClass.unrelated;
    }
    return _lexicon.has('submit', text) ||
            topic.kind != null ||
            isTopicDashDate(piece, topic)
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
    final hearsay = type == MessageClass.hearsay;
    final disowned = hearsay ? _doubts.disowned(piece) : null;
    final (:date, old: oldDate) = switch (type) {
      MessageClass.cancellation => (date: null, old: any?.due),
      MessageClass.change || MessageClass.postponedNoDate => _chooser.change(
        piece,
        _actions.read(piece),
      ),
      MessageClass.confirmation => (
        date: _chooser.kept(piece) ?? any,
        old: null,
      ),
      _ => (date: disowned ?? _chooser.first(piece) ?? any, old: null),
    };
    final change = type == MessageClass.change;
    final days = change ? _dates.extendByDays(piece.normalised) : null;
    return Clause(
      type: type,
      topic: topic,
      date: change ? _chooser.afterOld(piece, date, oldDate, sentAt) : date,
      oldDate: oldDate,
      extendByDays: days,
      text: text,
      hint: change && date == null && days == null ? _hint(piece, topic) : null,
      disownsDay: disowned != null,
    );
  }
}
