/// Reads what a clause does to a task: moves it, calls it off, postpones it,
/// or refuses to do any of these.
library;

import 'clause_splitter.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'lexicon.dart';
import 'model.dart';

/// What a clause does.
typedef ClauseAction = ({
  /// Only says that something will not change.
  bool refuses,
  bool cancels,

  /// Has a word for moving a date, whether or not it names one.
  bool moves,
  bool postpones,

  /// Has a "no" about anything but a day.
  bool negates,

  /// Where a date stops being the day the task leaves and starts being the day
  /// it moves to, or null when position says nothing.
  int? turn,
});

/// A word for a change. A noun, such as "extension", can be denied after it.
typedef _Mention = ({int start, int end, String word});

final _trailingMarks = unicodeRegExp(r'[^\p{L}\p{N}]+$');

/// A word, with its apostrophe: "don't".
final _written = unicodeRegExp(r"[\p{L}\p{M}\p{N}']+");
final _opensBracket = unicodeRegExp(r'\([ \t]*$');

class ActionReader {
  final Lexicon _lexicon;
  final TopicReader _topics;
  final ClauseSplitter _splitter;

  final Set<String> _nouns,
      _bare,
      _loose,
      _silent,
      _statements,
      _postponing,
      _new,
      _noTask,
      _passing;
  final RegExp _mention, _negation, _negationAfter, _negatedVerb, _absent;
  final RegExp _weak,
      _noTo,
      _noBefore,
      _chance,
      _occurs,
      _notDay,
      _anyNoun,
      _between,
      _otherThing,
      _otherAfter;
  final RegExp _toBefore,
      _kuAfter,
      _dayFollows,
      _restFollows,
      _noneBefore,
      _illaEnd,
      _otherDay;
  final RegExp _kindNumber, _reason, _objectAfter, _newStart;

  ActionReader(Lexicon lexicon, this._topics, this._splitter)
    : _lexicon = lexicon,
      _nouns = lexicon.words('changeNoun').toSet(),
      _bare = {
        ...wordsOf(lexicon, ['bareVerb', 'looseVerb', 'changeNoun']),
      },
      _loose = lexicon.words('looseVerb').toSet(),
      _silent = lexicon.words('silentNoun').toSet(),
      _statements = {
        ...wordsOf(lexicon, ['isNow', 'newDate']),
      },
      _postponing = wordsOf(lexicon, ['postponed', 'postponeVerb']).toSet(),
      _new = lexicon.words('newDate').toSet(),
      _noTask = lexicon.words('noTask').toSet(),
      _passing = {
        ...wordsOf(lexicon, [
          'linkingWord',
          'itLink',
          'dateLink',
          'article',
          'ownWord',
          'beforeDay',
          'onlyWord',
          'dayCount',
          'dayWord',
          'also',
          'moveFiller',
          'replyWord',
        ]),
      }.expand((w) => w.split(' ')).toSet(),
      _objectAfter = unicodeRegExp(
        '^[ \\t]+${anyOf(wordsOf(lexicon, ['taskPronoun', 'article']))}'
        '$notBeforeWord',
      ),
      _newStart = unicodeRegExp(
        '[,.:;!()\\-–—]|$notAfterWord${anyOf(lexicon.words('conjunction'))}'
        '$notBeforeWord',
      ),
      _reason = wholeWord(lexicon.words('reasonWord')),
      _mention = wholeWord(
        wordsOf(lexicon, [
          'change',
          'postponed',
          'cancel',
          'extend',
          'refusable',
          'bareVerb',
          'changeNoun',
          'newDate',
        ]),
      ),
      // "no 2" is a number, not a refusal.
      _negation = unicodeRegExp(
        '$notAfterWord(?!${anyOf(lexicon.words('noWord'))}[ \\t]*\\.?[ \\t]*'
        '(?:\\d|ii))${anyOf(lexicon.words('negation'))}$notBeforeWord',
      ),
      _negationAfter = wholeWord(lexicon.words('negationAfter')),
      _negatedVerb = unicodeRegExp(
        '^[ \\t]*(?:(?:yet|even|been|be)[ \\t]+)*'
        '${anyOf(lexicon.words('negatedVerb'))}$notBeforeWord',
      ),
      _absent = unicodeRegExp(
        '^[ \\t]*(?:(?:yet|even|been|be)[ \\t]+)*'
        '${anyOf(lexicon.words('absentWord'))}$notBeforeWord',
      ),
      _noTo = unicodeRegExp(
        '^[ \\t]*(?:${anyOf(lexicon.words('refusedLink'))}[ \\t]+)?\$',
      ),
      _weak = unicodeRegExp('^${anyOf(lexicon.words('weakNegation'))}\$'),
      _noBefore = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('noWord'))}[ \\t]+\$',
      ),
      // "We won't have any", but not "I don't have".
      _noneBefore = unicodeRegExp(
        '$notAfterWord(?<!$notAfterWord'
        '${anyOf(lexicon.words('personWord'))}[ \\t]+)'
        '${anyOf(lexicon.words('noneOf'))}[ \\t]+(?:any[ \\t]+)?\$',
      ),
      _occurs = unicodeRegExp(
        '^[ \\t]*(?:(?:yet|even|been|be)[ \\t]+)*'
        '${anyOf(lexicon.words('occurWord'))}$notBeforeWord',
      ),
      _chance = wholeWord(lexicon.words('chanceWord')),
      _notDay = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('notWord'))}[ \\t]+'
        '(?=${_dayStart(lexicon, ['weekdays', 'today', 'tomorrow', 'dayAfter'], '\\d{1,2}(?:[/.\\-]\\d|st|nd|rd|th|[ \\t]+${anyOf(lexicon.words('months'))})')})',
      ),
      _anyNoun = wholeWord([
        ...lexicon.words('classWord'),
        ...lexicon.words('changeNoun'),
      ]),
      _otherThing = wholeWord(lexicon.words('otherThing')),
      _otherAfter = unicodeRegExp(
        '^[ \\t]+(?:${anyOf(wordsOf(lexicon, ['article', 'ownWord']))}[ \\t]+)?'
        '${anyOf(lexicon.words('otherThing'))}$notBeforeWord',
      ),
      // What may stand between "class" and "is cancelled".
      _between = unicodeRegExp(
        '^(?:[^\\p{L}\\p{N}]|${anyOf(wordsOf(lexicon, ['linkingWord', 'dateLink', 'article', 'beforeDay', 'weekdays', 'today', 'tomorrow', 'dayAfter', 'vocative']))}'
        '$notBeforeWord)*\$',
      ),
      _toBefore = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('rangeWord'))}[ \\t]+'
        '(?:${anyOf(lexicon.words('article'))}[ \\t]+)?\$',
      ),
      _kuAfter = unicodeRegExp(
        '^[ \\t]*${anyOf(lexicon.words('ordinalSuffixCue'))}$notBeforeWord',
      ),
      // What may follow "no quiz" when it calls the quiz off.
      _dayFollows = unicodeRegExp(
        '^(?:[^\\p{L}\\p{N}]*\$|[ \\t]*'
        '${_dayStart(lexicon, ['weekdays', 'today', 'tomorrow', 'dayAfter', 'months', 'dayWord'], '\\p{N}')})',
      ),
      _restFollows = unicodeRegExp(
        '^[ \\t]*(?:[,;]|'
        '${anyOf([
          ...wordsOf(lexicon, ['vocative', 'conjunction']),
          'or',
        ])}'
        '$notBeforeWord)',
      ),
      _illaEnd = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('illa'))}$notBeforeWord'
        '(?=((?:[ \\t]+${anyOf(lexicon.words('vocative'))}$notBeforeWord)*'
        '[^\\p{L}\\p{N}]*)\$|[ \\t,]+)',
      ),
      _otherDay = unicodeRegExp(
        '$notAfterWord${anyOf(wordsOf(lexicon, ['itIs', 'illa', 'heldWord', 'onlyWord']))}$notBeforeWord'
        '(?:[^\\p{L}\\p{N}]|${anyOf(wordsOf(lexicon, ['itIs', 'linkingWord', 'dateLink', 'article', 'beforeDay', 'vocative', 'onlyWord', 'heldWord']))}$notBeforeWord)*\$',
      ),
      _kindNumber = kindNumber(lexicon);

  /// Perhaps "on the" or "this", then a word of [categories] or [number].
  static String _dayStart(
    Lexicon lexicon,
    List<String> categories,
    String number,
  ) =>
      '(?:${anyOf(wordsOf(lexicon, ['dateLink', 'article', 'beforeDay']))}'
      '[ \\t]+)*'
      '(?:${anyOf(wordsOf(lexicon, categories))}$notBeforeWord|$number)';

  ClauseAction read(Piece piece) {
    final text = piece.normalised;
    final mentions = [
      for (final m in _mention.allMatches(text))
        if (!_ofOther(text, m.start, m.end))
          (start: m.start, end: m.end, word: m[0]!.replaceAll(spaces, ' ')),
    ];
    final denied = <_Mention>{};
    // Where an "illa" that denies a change starts.
    final refusals = <int>{};
    var negates = false;
    for (final (from, to) in _splitter.segments(text)) {
      final here = mentions.where((m) => m.start >= from && m.end <= to);
      for (final (start, end, after) in _negations(text, from, to)) {
        negates = true;
        final target = after
            ? _deniedBefore(piece, here, start)
            : _deniedByEnglish(piece, here, start, end, to);
        if (target == null) continue;
        denied.add(target);
        if (after) refusals.add(start);
      }
    }
    final live = [
      for (final m in mentions)
        if (!denied.contains(m) && _happens(piece, m) && !_ofClass(text, m)) m,
    ];
    final cancelled = live
        .where((m) => _lexicon.has('cancel', m.word))
        .firstOrNull
        ?.end;
    final off = _calledOff(piece) ?? cancelled;
    final other = off == null ? null : _dayInstead(piece, off);
    // "Quiz moved to friday illa": the move is off, not the quiz.
    final called = refusals.contains(off) ? cancelled : off;
    final moves = [
      for (final m in live)
        if (!_lexicon.has('cancel', m.word)) m,
    ];
    final turning = moves.where((m) => !_new.contains(m.word)).firstOrNull;
    return (
      refuses:
          denied.isNotEmpty && live.isEmpty && called == null && other == null,
      cancels: other == null && called != null,
      moves: other != null || moves.isNotEmpty,
      postpones: moves.any((m) => _postponing.contains(m.word)),
      negates: negates,
      turn:
          other ??
          (turning == null ||
                  _opensBracket.hasMatch(text.substring(0, turning.start))
              ? null
              : turning.start),
    );
  }

  /// The first word in [text] for a change that has yet to happen, such as
  /// "extend", or null when there is none or one has happened.
  ({int start, int end})? pendingVerb(String text) {
    final all = _mention.allMatches(text).toList();
    if (all.isEmpty || all.any((m) => !_bare.contains(m[0]))) return null;
    return (start: all.first.start, end: all.first.end);
  }

  bool mentionsChange(String text) => _mention.hasMatch(text);

  /// Whether "change", "move" or "shift" stands in [text] without a day to go
  /// to, as in "move to lab 2".
  bool isIdle(Piece piece, String word) =>
      _loose.contains(word) && !_movesTo(piece);

  bool isNoun(String word) => _nouns.contains(word);

  /// Where each "no" between [from] and [to] lies, and whether it is one that
  /// follows what it denies. "Not friday" denies only a day.
  Iterable<(int, int, bool)> _negations(String text, int from, int to) sync* {
    final part = text.substring(from, to);
    final days = {for (final m in _notDay.allMatches(part)) m.start};
    for (final m in _negation.allMatches(part)) {
      if (!days.contains(m.start)) yield (from + m.start, from + m.end, false);
    }
    for (final m in _negationAfter.allMatches(part)) {
      yield (from + m.start, from + m.end, true);
    }
  }

  /// "Can't be extended" denies the next change word, "extension is not
  /// possible" the noun before it. "Haven't submitted" denies neither.
  _Mention? _deniedByEnglish(
    Piece piece,
    Iterable<_Mention> here,
    int start,
    int end,
    int to,
  ) {
    final text = piece.normalised;
    final rest = text.substring(end, to);
    if (_negatedVerb.hasMatch(rest)) return null;
    final next = here
        .where((m) => m.start >= end && !_statements.contains(m.word))
        .firstOrNull;
    final own = next == null || !_startsAnew(piece, end, next.start);
    if (next != null && own && !_absent.hasMatch(rest)) {
      if (!_weak.hasMatch(text.substring(start, end))) return next;
      // "No problem quiz moved", "dont be late quiz moved": a plain "no" or
      // "don't" denies only a noun or the next word, perhaps after "to".
      final between = text.substring(end, next.start);
      final denies =
          isNoun(next.word) ||
          _noTo.hasMatch(between) ||
          _chance.hasMatch(between);
      return denies ? next : null;
    }
    if (_weak.hasMatch(text.substring(start, end))) return null;
    return here.where((m) => m.end <= start && isNoun(m.word)).lastOrNull;
  }

  /// Whether a task is named after a day between [from] and [to], as in "sir
  /// not here tomorrow DBMS quiz postponed": the "not" is about something else.
  bool _startsAnew(Piece piece, int from, int to) => piece.dates.any(
    (d) =>
        d.start >= from &&
        d.end <= to &&
        _topics.kindWords(piece.normalised.substring(d.end, to)).isNotEmpty,
  );

  /// "Extension kidaiyathu", "postpone panna mudiyathu": the change word at
  /// most two words before, or a noun further back. A day counts as one word.
  _Mention? _deniedBefore(Piece piece, Iterable<_Mention> here, int start) {
    final text = piece.normalised;
    final last = here
        .where((m) => m.end <= start && !_statements.contains(m.word))
        .lastOrNull;
    if (last == null) return null;
    final between = text.substring(last.end, start);
    if (_topics.kindWords(between).isNotEmpty) return null;
    var words = word.allMatches(between).length;
    for (final d in piece.dates) {
      if (d.start < last.end || d.end > start) continue;
      final day = text.substring(d.start, d.end);
      words -= word.allMatches(day).length - 1;
    }
    return isNoun(last.word) || words <= 2 ? last : null;
  }

  /// Whether [m] says that a change happens. "Change" and "move" are everyday
  /// words, so they need a day to move to.
  bool _happens(Piece piece, _Mention m) =>
      _loose.contains(m.word) ? _movesTo(piece) : !_silent.contains(m.word);

  bool _movesTo(Piece piece) => piece.dates.any(
    (d) =>
        _toBefore.hasMatch(piece.normalised.substring(0, d.start)) ||
        _kuAfter.hasMatch(piece.normalised.substring(d.end)),
  );

  /// "Trip moved to friday", "room changed", "cancel marks": what changes is
  /// not a task.
  bool _ofOther(String text, int start, int end) {
    if (_otherAfter.hasMatch(text.substring(end))) return true;
    final before = text.substring(0, start);
    final thing = _otherThing.allMatches(before).lastOrNull;
    return thing != null && _between.hasMatch(before.substring(thing.end));
  }

  /// What changes in [piece] when that is not the task: a known other thing, or
  /// a word that nobody knows or that names no task, which stands nearest before the change. "Seminar
  /// moved to friday" and "Lakshmi moved to friday" may mean anything; in "sir
  /// finally moved to friday" and "Lakshmi moved it" someone moves the task.
  ({String? unknown})? otherThing(Piece piece) {
    final text = piece.normalised;
    final change = _mention.firstMatch(text);
    if (change == null) return null;
    var before = text.substring(0, change.start);
    // "Due to rain postponed to friday".
    if (_reason.hasMatch(before)) return null;
    if (_ofOther(text, change.start, change.end)) return (unknown: null);
    // "No further extensions", "moved it".
    if (isNoun(change[0]!) ||
        _objectAfter.hasMatch(text.substring(change.end))) {
      return null;
    }
    for (final date in piece.dates.reversed) {
      if (date.end <= change.start) {
        before = before.replaceRange(date.start, date.end, ' ');
      }
    }
    for (final name in _topics.subjectsIn(piece)) {
      before = before.replaceAll(name, ' ');
    }
    final nearest = _written
        .allMatches(before.split(_newStart).last)
        .map((m) => m[0]!)
        .where((w) => !_passing.contains(w) && !w.endsWith('ly'))
        .lastOrNull;
    if (nearest == null ||
        _lexicon.knows(nearest) && !_noTask.contains(nearest)) {
      return null;
    }
    final at = piece.text.toLowerCase().indexOf(nearest);
    return (
      unknown: at < 0 ? nearest : piece.text.substring(at, at + nearest.length),
    );
  }

  /// "OS class cancelled quiz on friday": the class is off, not the quiz.
  bool _ofClass(String text, _Mention m) {
    final before = text.substring(0, m.start);
    final noun = _anyNoun.allMatches(before).lastOrNull;
    return noun != null &&
        !isNoun(noun[0]!) &&
        _topics.kindWords(before).isEmpty &&
        _topics.kindWords(text).isNotEmpty &&
        _between.hasMatch(before.substring(noun.end));
  }

  /// Where a task is called off without a word for it, as in "no quiz
  /// tomorrow", "quiz illa" and "quiz won't be there".
  int? _calledOff(Piece piece) =>
      _noKind(piece) ?? _illa(piece) ?? _notThere(piece);

  /// A quiz or a viva takes place or does not; a record is something a student
  /// can lack, so "I don't have the record" calls nothing off.
  static bool isEvent(TaskKind? kind) => switch (kind) {
    TaskKind.quiz ||
    TaskKind.exam ||
    TaskKind.viva ||
    TaskKind.practical ||
    TaskKind.presentation ||
    TaskKind.retest ||
    TaskKind.seminar => true,
    _ => false,
  };

  /// "No quiz tomorrow", "no DBMS quiz", "we won't have a quiz".
  int? _noKind(Piece piece) {
    final text = piece.normalised;
    final names = _topics.subjectsIn(piece);
    for (final found in _topics.kindWords(text)) {
      final rest = text.substring(found.end);
      final event = isEvent(found.kind);
      if (!_dayFollows.hasMatch(rest) &&
          !(event && _restFollows.hasMatch(rest))) {
        continue;
      }
      var before = text.substring(0, found.start).trimRight();
      for (final name in names) {
        if (before.endsWith(name)) {
          before = before.substring(0, before.length - name.length);
          break;
        }
      }
      before = '${before.trimRight()} ';
      if (_noBefore.hasMatch(before) || event && _noneBefore.hasMatch(before)) {
        return found.end;
      }
    }
    return null;
  }

  /// "Quiz illa", "assignment 2 illa da", "quiz Friday illa", "quiz illa
  /// naalaiku": "illa" about a task. Elsewhere it only means "no".
  int? _illa(Piece piece) {
    final text = piece.normalised.replaceFirst(_trailingMarks, '');
    for (final illa in _illaEnd.allMatches(text)) {
      final closes =
          illa[1] != null ||
          piece.dates.any(
            (d) =>
                d.start >= illa.end &&
                !anyLetter.hasMatch(text.substring(illa.end, d.start)),
          );
      if (!closes) continue;
      final before = text.substring(0, illa.start).trimRight();
      final kinds = _topics.kindWords(before).toList();
      final numbered = aNumber.allMatches(before).toList();
      if (kinds.isEmpty && numbered.isEmpty) continue;
      final last = word.allMatches(before).last;
      if (kinds.any((k) => k.end == before.length) ||
          numbered.any((n) => n.end == before.length) ||
          piece.dates.any(
            (d) => d.end >= before.length && d.start < illa.start,
          ) ||
          _kindNumber.hasMatch(' ${last[0]}') && kinds.isNotEmpty) {
        return illa.start;
      }
    }
    return null;
  }

  /// "Quiz won't be there tomorrow", "quiz is not happening".
  int? _notThere(Piece piece) {
    final text = piece.normalised;
    for (final m in _negation.allMatches(text)) {
      final rest = _occurs.firstMatch(text.substring(m.end));
      final kind = _topics.kindWords(text.substring(0, m.start)).lastOrNull;
      if (rest != null &&
          kind != null &&
          isEvent(kind.kind) &&
          _between.hasMatch(text.substring(kind.end, m.start))) {
        return m.end + rest.end;
      }
    }
    return null;
  }

  /// Where "it's on friday" starts in "no quiz tomorrow, it's on friday" and
  /// "will be held" in "quiz tomorrow cancelled, will be held on friday": the
  /// task is moved, not off.
  int? _dayInstead(Piece piece, int from) {
    final text = piece.normalised;
    final dates = piece.dates.where((d) => d.start >= from).toList();
    if (dates.isEmpty || !_between.hasMatch(text.substring(dates.last.end))) {
      return null;
    }
    final gap = _otherDay.firstMatch(text.substring(from, dates.last.start));
    final early = piece.dates.any((d) => d.start < dates.last.start);
    return gap == null || !early ? null : from + gap.start;
  }
}
