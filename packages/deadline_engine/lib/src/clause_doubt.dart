/// Tells questions, requests and hearsay from statements.
library;

import 'clause_action.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'date_reader.dart';
import 'lexicon.dart';

enum DoubtKind { question, hearsay }

/// How far a doubt reaches into the later parts of its sentence: not at all,
/// or to all of them, but for the statements a request or a question lets by.
enum DoubtReach { itself, request, question, sentence }

/// Why a clause is no statement.
typedef Doubt = ({DoubtKind kind, DoubtReach reach});

final _endsAsking = unicodeRegExp(r'\?[^\p{L}\p{N}]*$');

class DoubtReader {
  final Lexicon _lexicon;
  final TopicReader _topics;
  final ActionReader _actions;

  final RegExp _opening, _always, _verb, _modal, _notAsked, _askedOf;
  final RegExp _anyStatement, _absentee, _end, _lastOpener;
  final RegExp _request,
      _requestAfter,
      _toPlace,
      _completed,
      _teacherEnd,
      _if,
      _hedge;
  final RegExp _order,
      _classOrder,
      _asksAfter,
      _wish,
      _attempt,
      _truth,
      _fakeNews,
      _wrong,
      _onlyWrong,
      _mayWe;
  final Set<String> _hedgeWords, _asking, _submitWords;

  DoubtReader(Lexicon lexicon, this._topics, this._actions)
    : _lexicon = lexicon,
      _opening = unicodeRegExp(
        '^(?:[^\\p{L}\\p{N}]*(?:@[\\p{L}\\p{N}]+|'
        '(?<!@)${anyOf(lexicon.words('vocative'))}$notBeforeWord))*[^\\p{L}\\p{N}]*',
      ),
      _always = _start(lexicon.words('questionStart')),
      _verb = _start(lexicon.words('askVerb')),
      _modal = _start(lexicon.words('askModal')),
      _notAsked = _start(
        wordsOf(lexicon, [
          'notAsked',
          'change',
          'postponed',
          'cancel',
          'extend',
          'submit',
          'negatedVerb',
        ]),
      ),
      _askedOf = _start(
        wordsOf(lexicon, ['askedOf', 'today', 'tomorrow', 'weekdays']),
      ),
      _anyStatement = unicodeRegExp(
        '^(?:any[ \\t]+${anyOf(lexicon.words('anyStatement'))}'
        '|${anyOf(lexicon.words('exclamation'))})$notBeforeWord',
      ),
      _absentee = unicodeRegExp(
        '^(?:who|any)\\p{L}*[^,;?]*?$notAfterWord'
        '${anyOf(lexicon.words('negation'))}$notBeforeWord',
      ),
      _end = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('questionEnd'))}'
        '[^\\p{L}\\p{N}]*\$',
      ),
      _lastOpener = _start(lexicon.words('askOpener')),
      _request = unicodeRegExp(
        '$notAfterWord(?<!${anyOf(lexicon.words('noWord'))}[ \\t])'
        '${anyOf(wordsOf(lexicon, ['requestWord', 'polite']))}$notBeforeWord'
        '(?![ \\t]*note$notBeforeWord)',
      ),
      _requestAfter = unicodeRegExp(
        '^[ \\t]*${anyOf(lexicon.words('requestAfter'))}$notBeforeWord',
      ),
      _toPlace = unicodeRegExp(
        '^[ \\t]+${anyOf(lexicon.words('rangeWord'))}$notBeforeWord',
      ),
      _completed = wholeWord(lexicon.words('completedWord')),
      _teacherEnd = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('teacher'))}[^\\p{L}\\p{N}]*\$',
      ),
      _if = wholeWord(lexicon.words('conditional')),
      _hedge = wholeWord(wordsOf(lexicon, ['hearsay', 'hedge'])),
      _order = unicodeRegExp(
        '^(?:${anyOf(lexicon.words('polite'))}[ \\t]+)?'
        '${anyOf(lexicon.words('orderWord'))}$notBeforeWord',
      ),
      _classOrder = unicodeRegExp(
        '^${anyOf(lexicon.words('askModal'))}[ \\t]+'
        // "Can you bring my record" asks a friend.
        '(?!${anyOf(lexicon.words('classAddress'))}[ \\t]+'
        '(?:${anyOf(lexicon.words('polite'))}[ \\t]+)*'
        '${anyOf(lexicon.words('bringWord'))}$notBeforeWord)'
        '${anyOf(wordsOf(lexicon, ['classAddress', 'wholeClass']))}[ \\t]+'
        '(?:${anyOf(wordsOf(lexicon, ['polite', 'also']))}[ \\t]+)*'
        '${anyOf(wordsOf(lexicon, ['submit', 'bringWord']))}$notBeforeWord',
      ),
      _fakeNews = unicodeRegExp(
        '^${_pointing(lexicon)}${anyOf(lexicon.words('fakeWord'))}(?=[ \\t]+'
        '${anyOf(lexicon.words('newsWord'))}$notBeforeWord|[ \\t]*[,:;.!-])',
      ),
      _wrong = unicodeRegExp(
        '^${_pointing(lexicon)}'
        '${anyOf(wordsOf(lexicon, ['fakeWord', 'wrongWord']))}(?=[ \\t]+'
        '${anyOf(lexicon.words('newsWord'))}$notBeforeWord|(?:[^\\p{L}\\p{N}]|'
        '${anyOf(lexicon.words('vocative'))}$notBeforeWord)*\$)',
      ),
      _onlyWrong = unicodeRegExp(
        '^${_pointing(lexicon)}'
        '${anyOf(wordsOf(lexicon, ['fakeWord', 'wrongWord']))}$notBeforeWord'
        '(?:[ \\t]+${anyOf(lexicon.words('newsWord'))}$notBeforeWord)?'
        '(?:[ \\t]+${anyOf(lexicon.words('vocative'))}$notBeforeWord)*'
        '[ \\t]*(?:[^\\p{L}\\p{N}]*\$|[,;:.!-])',
      ),
      _truth = wholeWord(lexicon.words('truthWord')),
      _submitWords = singleWords(lexicon, const ['submit', 'bringWord']),
      _mayWe = _start(wordsOf(lexicon, ['askModal', 'mayWe'])),
      _asking = singleWords(lexicon, const [
        'questionStart',
        'askVerb',
        'askModal',
        'askedOf',
        'askFiller',
        'conditional',
        'question',
        'questionEnd',
        'classAddress',
        'wholeClass',
        'hearsay',
        'hedge',
        'hedgeWord',
        'heldWord',
        'conjunction',
        'vocative',
        'polite',
        'article',
        'linkingWord',
        'dateLink',
        'beforeDay',
        'onlyWord',
        'today',
        'tomorrow',
        'weekdays',
        'months',
      ]),
      _wish = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('wishWord'))}$notBeforeWord'
        '(?![ \\t]+${anyOf(wordsOf(lexicon, ['classAddress', 'wholeClass']))}$notBeforeWord)',
      ),
      _attempt = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('attemptWord'))}[ \\t]+'
        '(?:${anyOf(lexicon.words('attemptLink'))}[ \\t]+)?'
        '${anyOf(lexicon.words('refusable'))}$notBeforeWord',
      ),
      _asksAfter = unicodeRegExp(
        '$notAfterWord(?:${anyOf(wordsOf(lexicon, ['refusable', 'extend']))}'
        '[ \\t]+(?!${anyOf(lexicon.words('vocative'))}$notBeforeWord)\\p{L}*'
        '|${anyOf(lexicon.words('changeStem'))}\\p{L}*)'
        '${anyOf(lexicon.words('askEnding'))}$notBeforeWord',
      ),
      _hedgeWords = lexicon.words('hedgeWord').toSet();

  /// What may join a hedge to its task: "is not confirmed on friday".
  late final _hedgeLinks = singleWords(_lexicon, const [
    'linkingWord',
    'dateLink',
    'deadlineLink',
    'article',
    'teacher',
  ]);
  late final _changed = wholeWord(
    wordsOf(_lexicon, ['change', 'postponed', 'cancel', 'extend']),
  );
  late final _teacherSays = unicodeRegExp(
    '($notAfterWord${anyOf(_lexicon.words('authority'))}$notBeforeWord.*?)'
    '$notAfterWord${anyOf(_lexicon.words('theySay'))}$notBeforeWord',
  );
  late final _seems = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('seemsWord'))}[ \\t]+'
    '(?:${anyOf(_lexicon.words('seemsLink'))}[ \\t]+)*',
  );

  /// "Maathitanga pola", but not "last year pola".
  late final _seemsAfter = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('seemsAfter'))}$notBeforeWord'
    '(?:[^\\p{L}\\p{N}]|${anyOf(_lexicon.words('vocative'))}$notBeforeWord)*\$',
  );
  late final _itIs = wholeWord(_lexicon.words('itIs'));
  late final _lastDay = unicodeRegExp(
    '$notAfterWord(?!${anyOf(_lexicon.words('reasonWord'))}$notBeforeWord)'
    '${anyOf(_lexicon.words('lastDay'))}$notBeforeWord',
  );
  late final _askingToSubmit = {..._asking, ..._submitWords, 'to'};

  static RegExp _start(Iterable<String> words) =>
      unicodeRegExp('^${anyOf(words)}$notBeforeWord');

  /// What may stand before "wrong" when it is about the day, as in "that is".
  static String _pointing(Lexicon lexicon) =>
      '(?:[^\\p{L}\\p{N}]|\\d|${anyOf(wordsOf(lexicon, ['linkingWord', 'taskPronoun', 'pointWord', 'itIs', 'article', 'oneWord', 'dayFor', 'onlyWord', 'teacher', 'toldWord']))}'
      '$notBeforeWord)*';

  /// Whether [text] ends in a question mark.
  static bool endsAsking(String text) => _endsAsking.hasMatch(text);

  String _opened(String text) => text.replaceFirst(_opening, '');

  Doubt? read(Piece piece) {
    final text = piece.normalised;
    if (_isRequest(piece)) {
      return (kind: DoubtKind.question, reach: DoubtReach.request);
    }
    if (_asks(piece)) {
      return (kind: DoubtKind.question, reach: DoubtReach.question);
    }
    if (_isCondition(text) || isWish(text) || disowns(piece)) {
      return (kind: DoubtKind.hearsay, reach: DoubtReach.itself);
    }
    final isRumour = this.isRumour(text);
    if (!isRumour && !_isHedged(piece)) return null;
    // "OS quiz not confirmed, DBMS quiz friday": only the first is in doubt.
    final onlyItself =
        piece.dates.isEmpty && !isRumour && !isEmptyTopic(_topics.topic(piece));
    return (
      kind: DoubtKind.hearsay,
      reach: onlyItself ? DoubtReach.itself : DoubtReach.sentence,
    );
  }

  /// Whether [text] only passes on what others say. "Mam soldranga" is news, as
  /// is "seems tough, quiz on friday".
  bool isRumour(String text) =>
      _lexicon.has(
        'hearsay',
        text.replaceAllMapped(_teacherSays, (m) => m[1]!),
      ) ||
      _changed.hasMatch(text) && _seemsAfter.hasMatch(text) ||
      _seems.allMatches(text).any((m) {
        final rest = text.substring(m.end);
        return _topics.startsWithTopic(' $rest') ||
            _changed.matchAsPrefix(rest) != null ||
            _itIs.matchAsPrefix(rest) != null;
      });

  /// "Not confirmed, quiz on friday", "quiz moved to friday, not confirmed":
  /// what stands before, between or after the task, its day and its change only
  /// takes them back. In "quiz on friday, venue not confirmed" it says more.
  bool _isHedged(Piece piece) {
    var rest = piece.normalised;
    final names = [
      for (final d in piece.dates) (d.start, d.end),
      for (final k in _topics.kindWords(rest)) (k.start, k.end),
      for (final m in _changed.allMatches(rest)) (m.start, m.end),
      for (final name in _topics.subjectsIn(piece))
        for (final m in name.allMatches(rest)) (m.start, m.end),
    ];
    for (final (start, end) in names) {
      rest = rest.replaceRange(start, end, '|' * (end - start));
    }
    return rest.split('|').any((t) => _isHedge(t, _hedgeLinks));
  }

  bool _asks(Piece piece) =>
      _endsAsking.hasMatch(piece.normalised) ||
      _lexicon.has('question', piece.normalised) ||
      _end.hasMatch(piece.normalised) ||
      _asksAfter.hasMatch(piece.normalised) ||
      _opensQuestion(piece);

  /// "Is the quiz moved", "can sir extend it", "who has the notes". A verb with
  /// no one after it is a statement: "is now friday", "will be on friday".
  bool _opensQuestion(Piece piece) {
    final text = _opened(piece.normalised);
    // "Can you all submit the record by friday" tells the class to.
    if (_classOrder.hasMatch(text)) return false;
    final match =
        _always.firstMatch(text) ??
        _verb.firstMatch(text) ??
        _modal.firstMatch(text);
    if (match == null || _isSubject(piece, match[0]!)) return false;
    final rest = text.substring(match.end).trimLeft();
    if (_always.hasMatch(text)) {
      // "Any doubts ask me", "who have not submitted, submit by friday".
      return !_anyStatement.hasMatch(text) && !_absentee.hasMatch(text);
    }
    if (rest.isEmpty) return false;
    final called = anyLetter.hasMatch(
      piece.normalised.substring(0, piece.normalised.length - text.length),
    );
    // "Sir is taking the quiz" tells, "sir is the quiz friday" asks.
    if (_verb.hasMatch(text) && !_modal.hasMatch(text) && !called) {
      return !_notAsked.hasMatch(rest);
    }
    return _askedOf.hasMatch(rest) ||
        _topics.startsWithTopic(' $rest') ||
        _topics.subjectsIn(piece).any(rest.startsWith);
  }

  /// Whether the [opener] is written as a subject, as in "IS quiz friday".
  bool _isSubject(Piece piece, String opener) {
    final at = piece.text.toLowerCase().indexOf(opener);
    return at >= 0 && _topics.subjectAt(piece.text, at);
  }

  /// "Please extend it to friday", "lets ask sir to postpone", "extend it sir":
  /// the change is wanted, not made.
  bool _isRequest(Piece piece) {
    final text = piece.normalised;
    final verb = _actions.pendingVerb(text);
    if (verb == null || _completed.hasMatch(text)) return false;
    if (_actions.read(piece).refuses) return false;
    final before = text.substring(0, verb.start);
    final asked = text.substring(verb.start, verb.end);
    if (_toPlace.hasMatch(text.substring(verb.end)) &&
        _actions.isIdle(piece, asked)) {
      return false;
    }
    final isNoun = _actions.isNoun(asked);
    return _request.hasMatch(before) ||
        _requestAfter.hasMatch(text.substring(verb.end)) ||
        _modal.hasMatch(_opened(text)) && _opensQuestion(piece) ||
        _teacherEnd.hasMatch(text) ||
        !isNoun && !anyLetter.hasMatch(_opened(before));
  }

  /// "If the quiz is postponed", "sir will extend it if we ask".
  bool _isCondition(String text) {
    final cue = _if.firstMatch(text);
    if (cue == null) return false;
    return _actions.mentionsChange(text.substring(cue.end)) ||
        _actions.pendingVerb(text.substring(0, cue.start)) != null;
  }

  /// "8 Jan is wrong", "due 8 Jan is fake". In "sorry wrong date, it is due 8
  /// Jan" the day is the right one.
  bool disowns(Piece piece) => disowned(piece) != null;

  /// The day that [piece] calls wrong: 8 Jan in "from 6 Jan to 8 Jan is fake".
  DateReading? disowned(Piece piece) {
    final text = piece.normalised;
    final day = piece.dates
        .skip(1)
        .fold(
          piece.dates.firstOrNull,
          (day, next) =>
              text.substring(day!.end, next.start).trim() == 'to' ? next : day,
        );
    if (day == null || _fakeNews.hasMatch(text)) return day;
    var rest = text.substring(day.end);
    // "8 Jan for DBMS assignment 2 is wrong" is about 8 Jan too.
    for (final kind in _topics.kindWords(rest).toList().reversed) {
      rest = rest.replaceRange(kind.start, kind.end, ' ');
    }
    for (final name in _topics.subjectsIn(piece)) {
      rest = rest.replaceAll(name, ' ');
    }
    return _wrong.hasMatch(rest) ? day : null;
  }

  /// "That is fake", "its wrong": what the sentence before says does not hold.
  bool takesBack(Piece piece) =>
      piece.dates.isEmpty &&
      _onlyWrong.hasMatch(piece.normalised) &&
      !_asks(piece);

  /// "Hope the quiz is postponed", "sir is thinking of postponing it": the
  /// change is wished for or tried. "Hope you all know" tells the class.
  bool isWish(String text) {
    final wish = _wish.firstMatch(text);
    return _attempt.hasMatch(text) ||
        wish != null && _actions.mentionsChange(text.substring(wish.end));
  }

  /// Whether the last part of a sentence ending in "?" asks something of its
  /// own, so that the "?" is not about the parts before it.
  bool opensOwnQuestion(Piece piece) =>
      _lastOpener.hasMatch(piece.normalised.replaceFirst(leadingMarks, '')) ||
      _lastOpener.hasMatch(_opened(piece.normalised));

  /// Whether [piece] only casts doubt on what stands before it, as "I think"
  /// and "but not sure" do.
  bool isHedge(Piece piece) =>
      piece.dates.isEmpty &&
      _isHedge(piece.normalised, _hedgeLinks) &&
      !_asks(piece);

  /// Whether a doubt in [piece] is about something else than what follows it,
  /// as in "did you all submit the record, tomorrow is the last date": it says
  /// more than names of tasks and does not ask whether the news is true.
  bool isAside(Piece piece) =>
      !_actions.mentionsChange(piece.normalised) &&
      !_truth.hasMatch(piece.normalised) &&
      !_topics.namesOnly(
        piece,
        // "Can we submit the assignment, the record by friday" is one list.
        _mayWe.hasMatch(_opened(piece.normalised)) ? _askingToSubmit : _asking,
      );

  bool _isHedge(String text, [Set<String> others = const {}]) =>
      _hedge.hasMatch(text) &&
      word
          .allMatches(text.replaceAll(_hedge, ' '))
          .every((m) => _hedgeWords.contains(m[0]) || others.contains(m[0]));

  /// "If any change", "unless it is postponed".
  bool supposes(Piece piece) =>
      _if.matchAsPrefix(_opened(piece.normalised)) != null &&
      _actions.mentionsChange(piece.normalised);

  /// "Submit by friday".
  bool isOrder(Piece piece) =>
      piece.dates.isNotEmpty && _order.hasMatch(_opened(piece.normalised));

  /// "Tomorrow is the last date", "need to submit by friday": the answer to a
  /// question about a task, which it need not name again. "I will submit
  /// friday", "lets submit friday" and "i thought friday is last date" are not.
  bool tellsLastDay(Piece piece) =>
      !_lexicon.has('planWord', piece.normalised) &&
      (isOrder(piece) ||
          piece.dates.length == 1 &&
              _lastDay.hasMatch(piece.normalised) &&
              isEmptyTopic(_topics.topic(piece)) &&
              read(piece) == null);
}
