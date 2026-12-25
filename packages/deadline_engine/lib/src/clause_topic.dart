/// Reads what a clause is about: subject, kind of work and number.
library;

import 'dart:math';

import 'clause_words.dart';
import 'everyday_words.dart';
import 'lexicon.dart';
import 'model.dart';

/// A word with what is joined to it, such as "sir's".
final _wordInLine = unicodeRegExp(r"[\p{L}\p{M}\p{N}]+(?:['’][\p{L}]+)?");
final _onlyLetters = unicodeRegExp(r'^\p{L}{2,}$');
const _ofWhat = {'for', 'of', 'in'};
final _digits = unicodeRegExp(r'^\d+$');
final _capitalised = unicodeRegExp(r'^\p{Lu}');
final _betweenNames = unicodeRegExp(r'^[ \t*_]+(?:[\-–—:][ \t*_]*)?$');

final _capitals = unicodeRegExp('$notAfterWord[A-Z]{2,6}$notBeforeWord');
final _ordinal = unicodeRegExp(r'^\d+(?:st|nd|rd|th)$');
final _headerColon = unicodeRegExp(r'[:\-–—][ \t]*$');

/// A capital word opening a line, then a dash or a colon.
final _lineLabel = unicodeRegExp(r'^[^\p{L}\p{N}]*([A-Z]{2,6})[ \t]*[\-–—:]');

final _possessive = unicodeRegExp(r"^'s(?=[ \t])");

final _clauseEnd = RegExp(r'[,;.\n]');

class TopicReader {
  final Lexicon _lexicon;
  final SubjectPatterns _subjects;
  final RegExp _changeStart, _kindNumber, _notNumber;
  final RegExp _paperAfter, _groupBefore, _groupAfter, _linking;
  final RegExp _nextInList, _monthAfter, _daysAfter;
  final RegExp _change, _otherThing;
  final RegExp _notTheEvent, _dayBeside, _dayBefore, _ownBefore;
  final Set<String> _fillers, _headerWords, _loose, _doubtful, _ofSubject;

  TopicReader(Lexicon lexicon, this._subjects)
    : _lexicon = lexicon,
      _fillers = {
        for (final phrase in wordsOf(lexicon, [
          'article',
          'submit',
          'bareWord',
        ]))
          ...phrase.split(' '),
      },
      _headerWords = {
        ...wordsOf(lexicon, ['headerLabel', 'bareWord']),
      }.difference(lexicon.words('noWord').toSet()),
      _nextInList = unicodeRegExp(
        '^[ \\t]*(?:(?:${lexicon.words('listJoiner').map(RegExp.escape).join('|')})'
        '[ \\t]*)+(\\d{1,2})$notBeforeWord',
      ),
      _daysAfter = unicodeRegExp(
        '^[ \\t]*\\d{1,2}(?:[ \\t]*(?:[,&]|and)[ \\t]*(?:and[ \\t]*)?\\d{1,2})+'
        '[ \\t]*${anyOf(lexicon.words('months'))}$notBeforeWord',
      ),
      _monthAfter = unicodeRegExp(
        '^[ \\t]*${anyOf(lexicon.words('months'))}$notBeforeWord',
      ),
      _changeStart = unicodeRegExp(
        '^${anyOf([...lexicon.words('change'), ...lexicon.words('postponed'), ...lexicon.words('extend'), ...lexicon.words('cancel')])}$notBeforeWord',
      ),
      _kindNumber = kindNumber(lexicon),
      _loose = lexicon.words('looseKind').toSet(),
      _doubtful = lexicon.words('doubtfulKind').toSet(),
      _ofSubject = lexicon.words('subjectKind').toSet(),
      _change = unicodeRegExp(
        '$notAfterWord${anyOf(wordsOf(lexicon, _changing))}$notBeforeWord',
      ),
      _otherThing = unicodeRegExp(
        '^[ \\t]+${anyOf(lexicon.words('otherThing'))}$notBeforeWord',
      ),
      _notTheEvent = unicodeRegExp(
        '^[ \\t]+${anyOf(wordsOf(lexicon, ['classWord', 'kindMaterial']))}'
        '$notBeforeWord',
      ),
      _dayBeside = unicodeRegExp(
        '^[^\\p{L}\\p{N}]*(?:${anyOf(wordsOf(lexicon, _besideDay))}'
        '[^\\p{L}\\p{N}]+)*(?:${anyOf(wordsOf(lexicon, _changing))}'
        '$notBeforeWord.*)?$notAfterWord${_day(lexicon)}$notBeforeWord',
      ),
      _ownBefore = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('ownWord'))}[ \\t]+\$',
      ),
      _dayBefore = unicodeRegExp(
        '$notAfterWord${_day(lexicon)}[^\\p{L}\\p{N}]+'
        '(?:${anyOf(wordsOf(lexicon, _besideDay))}[^\\p{L}\\p{N}]+)*\$',
      ),
      _notNumber = unicodeRegExp(
        '^(?:[/.:\\-]\\p{N}|[ \\t]*'
        '${anyOf([
          for (final c in ['countNoun', 'dayCount', 'clockWord', 'timeSuffix']) ...lexicon.words(c),
        ])}'
        '$notBeforeWord)',
      ),
      _paperAfter = unicodeRegExp(
        '^[ \\t\\-]*${anyOf(lexicon.words('paperWord'))}$notBeforeWord',
      ),
      _groupBefore = unicodeRegExp(
        '$notAfterWord${anyOf(lexicon.words('notDate'))}[ \\t\\-]*\$',
      ),
      _groupAfter = unicodeRegExp(
        '^[ \\t\\-]*${anyOf(lexicon.words('notDate'))}$notBeforeWord',
      ),
      _linking = unicodeRegExp(
        '^${anyOf(lexicon.words('linkingWord'))}$notBeforeWord[ \\t]*',
      );

  static const _besideDay = ['dateLink', 'linkingWord', 'beforeDay', 'article'];
  static const _changing = ['change', 'postponed', 'cancel', 'extend'];

  /// The name of a day, or a number that can only be one.
  static String _day(Lexicon lexicon) =>
      '(?:${anyOf(wordsOf(lexicon, const ['weekdays', 'today', 'tomorrow', 'dayAfter']))}'
      '|\\d{1,2}(?:st|nd|rd|th|[/.\\-]\\d{1,2}'
      '|[ \\t]*${anyOf(lexicon.words('months'))}))';

  /// The topic of a line that only names one, such as "DBMS:", or null.
  Topic? header(Piece piece) {
    if (piece.dates.isNotEmpty) return null;
    var rest = piece.text.replaceFirst(_headerColon, '');
    final label = _lineLabel.firstMatch(piece.text);
    final unknown =
        label != null &&
            label.end == piece.text.length &&
            !_lexicon.knows(label[1]!)
        ? label[1]
        : null;
    final own = topic(piece);
    for (final name in [?unknown, ?own.unknownSubject]) {
      rest = rest.replaceFirst(name, '');
    }
    if (!_onlyNames(rest, _headerWords)) return null;
    final heading = Topic(
      subject: own.subject,
      kind: own.kind,
      number: own.number,
      unknownSubject: unknown ?? own.unknownSubject,
    );
    return isEmptyTopic(heading) ? null : heading;
  }

  /// Whether [piece] names a topic and says nothing else, apart from "the"
  /// or "submit".
  bool isBare(Piece piece) => namesOnly(piece, _fillers);

  /// Whether [piece] holds no words but its topic and [others].
  bool namesOnly(Piece piece, Set<String> others) {
    final unknown = topic(piece).unknownSubject;
    return _onlyNames(
      unknown == null ? piece.text : piece.text.replaceFirst(unknown, ''),
      others,
    );
  }

  /// Whether [text] holds no words but subjects, kinds of work, "A2" and
  /// [others].
  bool _onlyNames(String text, Set<String> others) {
    var rest = text;
    for (final (pattern, _) in _subjects) {
      rest = rest.replaceAll(pattern, '');
    }
    return word
        .allMatches(_lexicon.normalise(rest))
        .map((m) => m[0]!)
        .every(
          (w) =>
              others.contains(w) ||
              _lexicon.kindOf(w) != null ||
              aNumber.stringMatch(w) == w ||
              !anyLetter.hasMatch(w) ||
              _ordinal.hasMatch(w),
        );
  }

  /// The subjects that [piece] names, normalised as its text is.
  Set<String> subjectsIn(Piece piece) => {
    for (final (pattern, _) in _subjects)
      for (final m in pattern.allMatches(piece.text)) _lexicon.normalise(m[0]!),
    ?topic(piece).unknownSubject?.toLowerCase(),
  };

  /// Whether a subject is written at [at] in [text].
  bool subjectAt(String text, int at) =>
      _subjects.any((s) => s.$1.matchAsPrefix(text, at) != null);

  /// Whether the text after a space, or after "'s", opens with a topic.
  bool startsWithTopic(String after) {
    final rest = after.replaceFirst(_possessive, '');
    if (!rest.startsWith(' ')) return false;
    final text = rest.trimLeft();
    if (subjectAt(text, 0)) return true;
    final words = word.allMatches(text).take(2).map((m) => m[0]!).toList();
    if (words.isEmpty) return false;
    bool isKind(String w) =>
        _lexicon.kindOf(w) != null &&
            (!_doubtful.contains(w) || kindWords(text).isNotEmpty) ||
        aNumber.matchAsPrefix(w) != null;
    // The second word allows for a subject not on the list, as in "DSA quiz".
    final mayBeSubject =
        !_lexicon.knows(words.first) ||
        _lexicon.words('capitalAlias').contains(words.first);
    return isKind(words.first) ||
        words.length > 1 && mayBeSubject && isKind(words[1]);
  }

  /// The numbers listed after the first, as 3 is in "assignment 2 and 3".
  List<int> moreNumbers(Piece piece) {
    final text = piece.normalised;
    return [
      for (final (start, end) in _listed(text))
        ?_numberAt(piece, text.substring(start, end), start, end),
    ];
  }

  /// [normalised] with listed numbers blanked out, so that "2 and 3 by
  /// Friday" is not read as 3 o'clock.
  String withoutListed(String normalised) {
    var text = normalised;
    for (final (start, end) in _listed(normalised)) {
      text = text.replaceRange(start, end, ' ' * (end - start));
    }
    return text;
  }

  /// Where each further number of a list after a kind of work lies, stopping
  /// at one that belongs to a date, a time or a count.
  Iterable<(int, int)> _listed(String text) sync* {
    for (final kind in kindWords(text)) {
      final first = _kindNumber.firstMatch(text.substring(kind.end));
      if (first == null) continue;
      // "Exam 6, 7 and 8 Jan" lists days.
      if (heldOnce.contains(kind.kind) &&
          _daysAfter.hasMatch(text.substring(kind.end))) {
        continue;
      }
      var end = kind.end + first.end;
      while (true) {
        final next = _nextInList.firstMatch(text.substring(end));
        if (next == null) break;
        end += next.end;
        final after = text.substring(end);
        if (_notNumber.hasMatch(after) || _monthAfter.hasMatch(after)) break;
        yield (end - next[1]!.length, end);
      }
    }
  }

  /// Every word or pair of words that names a kind of work, and where it lies.
  Iterable<({TaskKind kind, int start, int end})> kindWords(String text) sync* {
    final words = word.allMatches(text).toList();
    for (var i = 0; i < words.length; i++) {
      if (i + 1 < words.length) {
        final pair = _lexicon.kindOf('${words[i][0]} ${words[i + 1][0]}');
        if (pair != null) {
          yield (kind: pair, start: words[i].start, end: words[++i].end);
          continue;
        }
      }
      final kind = _lexicon.kindOf(words[i][0]!);
      if (kind != null && _isWork(text, words[i])) {
        yield (kind: kind, start: words[i].start, end: words[i].end);
      }
    }
  }

  /// Whether the kind of work at [found] is meant as one: not in "practical
  /// class" or "presentation topic", and a "cat" only beside a subject, a
  /// number or a day. A "seminar" is the subject's own only when it is
  /// announced: any seminar can be moved, and the replay knows whose it is.
  bool _isWork(String text, RegExpMatch found) {
    final name = found[0]!;
    // A few words tell, however long the line is.
    final after = text.substring(found.end, min(found.end + 60, text.length));
    if (_loose.contains(name)) return !_notTheEvent.hasMatch(after);
    final isOfSubject = _ofSubject.contains(name);
    if (!isOfSubject && !_doubtful.contains(name)) return true;
    final before = text.substring(max(0, found.start - 60), found.start);
    bool followsSubject() {
      final at = before.trimRight().length;
      return _subjects.any(
        (s) => s.$1.allMatches(before).any((m) => m.end == at),
      );
    }

    if (isOfSubject) {
      final clause =
          before.split(_clauseEnd).last + after.split(_clauseEnd).first;
      return !_change.hasMatch(clause) &&
          !_notTheEvent.hasMatch(after) &&
          !_otherThing.hasMatch(after) &&
          followsSubject();
    }
    if (_kindNumber.hasMatch(after)) return true;
    if (_ownBefore.hasMatch(before)) return false;
    return _dayBeside.hasMatch(after) ||
        _dayBefore.hasMatch(before) ||
        !anyLetter.hasMatch('$before$after') ||
        followsSubject();
  }

  Topic topic(Piece piece) {
    final text = piece.normalised;
    final kinds = kindWords(text).toList();
    TaskKind? kind = kinds.isEmpty ? null : kinds.first.kind;

    int? number;
    for (final found in kinds) {
      final match = _kindNumber.firstMatch(text.substring(found.end));
      if (match == null) continue;
      final end = found.end + match.end;
      number = _numberAt(piece, match[1]!, end - match[1]!.length, end);
      if (number != null) break;
    }
    // "A2" is assignment 2, unless it is a paper size or a batch.
    for (final match in aNumber.allMatches(text)) {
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

    final subject = _firstSubject(piece.text);
    return Topic(
      subject: subject,
      kind: kind,
      number: number,
      unknownSubject: subject == null
          ? _unknownSubject(piece.text) ??
                _labelSubject(piece) ??
                _plainSubject(piece.text)
          : null,
    );
  }

  /// The number written at [start] to [end], unless it belongs to a date, a
  /// time or a count.
  int? _numberAt(Piece piece, String written, int start, int end) {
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
  String? _firstSubject(String text) {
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
      final capitals = match[0]!;
      if (_lexicon.knows(capitals)) continue;
      final after = _lexicon
          .normalise(text.substring(match.end))
          .replaceAll(spaces, ' ')
          .replaceFirst(leadingMarks, '');
      if (_startsWithKindOrChange(after)) return capitals;
    }
    return null;
  }

  /// The words directly before a kind of work that may well be a subject, as in
  /// "Maths assignment" and "data structures lab record". Taking an everyday
  /// word for one costs a question; not seeing a subject would mix up two.
  String? _plainSubject(String text) {
    final words = _wordInLine.allMatches(text).toList();
    final plain = [for (final w in words) _lexicon.normalise(w[0]!)];
    bool isJoined(int i) => _betweenNames.hasMatch(
      text.substring(words[i].end, words[i + 1].start),
    );
    for (var i = 1; i < words.length; i++) {
      final isKind =
          _lexicon.kindOf(plain[i]) != null ||
          i + 1 < words.length &&
              _lexicon.kindOf('${plain[i]} ${plain[i + 1]}') != null;
      if (!isKind) continue;
      var last = i - 1;
      while (last >= 0 &&
          isJoined(last) &&
          describingWords.contains(plain[last])) {
        last--;
      }
      if (last < 0 || !isJoined(last)) continue;
      final isName = _capitalised.hasMatch(words[last][0]!);
      var first = last + 1;
      while (first > 0 &&
          last - first + 1 < (isName ? 3 : 2) &&
          (first > last || isJoined(first - 1)) &&
          _mayBeSubject(words[first - 1][0]!, plain[first - 1]) &&
          (!isName || _capitalised.hasMatch(words[first - 1][0]!))) {
        first--;
      }
      if (first <= last) {
        return text.substring(words[first].start, words[last].end);
      }
    }
    return _subjectAfter(text, words, plain);
  }

  /// "Assignment 2 for physics", "record of Engineering Graphics".
  String? _subjectAfter(
    String text,
    List<RegExpMatch> words,
    List<String> plain,
  ) {
    for (var i = 0; i + 2 < words.length; i++) {
      if (_lexicon.kindOf(plain[i]) == null) continue;
      var at = i + 1;
      if (_digits.hasMatch(plain[at])) at++;
      if (at + 1 >= words.length || !_ofWhat.contains(plain[at])) continue;
      final first = at + 1;
      if (!_mayBeSubject(words[first][0]!, plain[first])) continue;
      var last = first;
      while (last + 1 < words.length &&
          last - first < 2 &&
          _betweenNames.hasMatch(
            text.substring(words[last].end, words[last + 1].start),
          ) &&
          _capitalised.hasMatch(words[first][0]!) &&
          _capitalised.hasMatch(words[last + 1][0]!) &&
          _mayBeSubject(words[last + 1][0]!, plain[last + 1])) {
        last++;
      }
      return text.substring(words[first].start, words[last].end);
    }
    return null;
  }

  bool _mayBeSubject(String written, String plain) =>
      _onlyLetters.hasMatch(written) &&
      (!_lexicon.knows(plain) || surelySubjects.contains(plain)) &&
      _lexicon.kindOf(plain) == null &&
      !describingWords.contains(plain) &&
      !everydayWords.contains(plain);

  /// The unknown subject of a line such as "DSA - Friday".
  String? _labelSubject(Piece piece) {
    final label = _lineLabel.firstMatch(piece.text);
    if (label == null || piece.dates.isEmpty || _lexicon.knows(label[1]!)) {
      return null;
    }
    return label[1];
  }

  bool _startsWithKindOrChange(String text) {
    final words = word.allMatches(text).take(2).map((m) => m[0]!).toList();
    if (words.isEmpty) return false;
    if (_lexicon.kindOf(words.first) != null ||
        _lexicon.kindOf(words.join(' ')) != null ||
        aNumber.matchAsPrefix(words.first) != null) {
      return true;
    }
    // "DSA is moved", "DSA has been cancelled".
    return _changeStart.hasMatch(text.replaceFirst(_linking, ''));
  }

  static RegExp aliasPattern(Lexicon lexicon, String alias) {
    final capitalsOnly = lexicon
        .words('capitalAlias')
        .contains(alias.toLowerCase());
    return unicodeRegExp(
      '$notAfterWord${anyOf([capitalsOnly ? alias.toUpperCase() : alias])}'
      '$notBeforeWord',
      caseSensitive: capitalsOnly,
    );
  }
}

final _dashBefore = unicodeRegExp(r'[\-–—:][ \t]*$');

/// "DBMS - Friday": a topic, a dash or colon and nothing but a date.
bool isTopicDashDate(Piece piece, Topic topic) => piece.dates.any((date) {
  final before = piece.normalised.substring(0, date.start);
  return _dashBefore.hasMatch(before) &&
      !anyLetter.hasMatch(piece.normalised.substring(date.end)) &&
      !isEmptyTopic(topic);
});
