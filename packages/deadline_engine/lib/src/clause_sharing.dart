/// Gives the parts of a sentence what they leave out: the topic of a part
/// beside them, or its day.
library;

import 'clause.dart';
import 'clause_action.dart';
import 'clause_dates.dart';
import 'clause_doubt.dart';
import 'clause_topic.dart';
import 'clause_words.dart';
import 'lexicon.dart';
import 'model.dart';

class Sharer {
  final Lexicon _lexicon;
  final TopicReader _topics;
  final ActionReader _actions;
  final DoubtReader _doubts;
  final DateChooser _chooser;

  Sharer(
    this._lexicon,
    this._topics,
    this._actions,
    this._doubts,
    this._chooser,
  );

  late final _alsoWord = wholeWord(_lexicon.words('also'));

  late final _besideDate = besideDay(_lexicon);
  late final _reasonFirst = opensWith(_lexicon, 'reasonWord');

  /// Also the "of" that is left when the line is cut at "because".
  late final _causeFirst = unicodeRegExp(
    '^(?:of|${anyOf(_lexicon.words('reasonWord'))})$notBeforeWord',
  );

  /// "Done", but not "to be done", after the task.
  late final _finished = unicodeRegExp(
    '$notAfterWord(?<!be[ \\t]+)${anyOf(_lexicon.words('finishedWord'))}'
    '$notBeforeWord',
  );

  /// "Is tough", but not "is there", right after the task.
  late final _described = unicodeRegExp(
    '^[ \\t]+${anyOf(_lexicon.words('linkingWord'))}[ \\t]+'
    '(?!${anyOf(_lexicon.words('stillDue'))}$notBeforeWord)\\p{L}+'
    '(?:[^\\p{L}\\p{N}]|${anyOf(_lexicon.words('vocative'))}$notBeforeWord)*\$',
  );

  /// "Uploaded", but not "to be uploaded", anywhere.
  late final _handedOut = unicodeRegExp(
    '$notAfterWord(?<!be[ \\t]+)${anyOf(_lexicon.words('handedOut'))}'
    '$notBeforeWord',
  );

  /// "Corrected", "will be announced", "not needed", anywhere.
  late final _handledWord = unicodeRegExp(
    '$notAfterWord(?:(?<!be[ \\t]+)${anyOf(_lexicon.words('handedBack'))}'
    '|will[ \\t]+be[ \\t]+${anyOf(_lexicon.words('handedOut'))}'
    '|(?:(?:will|to)(?:[ \\t]+be)?'
    '|${anyOf(_lexicon.words('negation'))}(?:[ \\t]+(?:yet|been))*)[ \\t]+'
    '${anyOf(_lexicon.words('announceWord'))}'
    '|${anyOf(_lexicon.words('negation'))}[ \\t]+(?:be[ \\t]+)?'
    '${anyOf(_lexicon.words('needWord'))})$notBeforeWord',
  );
  late final _noBefore = unicodeRegExp(
    '$notAfterWord${anyOf(_lexicon.words('noWord'))}[ \\t]+\$',
  );

  /// What a part may say beside its task and still share the day.
  late final _harmless = singleWords(_lexicon, const [
    'bareWord',
    'harmlessWord',
    'polite',
    'vocative',
    'dateLink',
    'timeSuffix',
    'clockWord',
    'orderWord',
  ]);

  late final _opening = {..._harmless, ..._lexicon.words('openingWord')};

  /// What may stand beside a day that opens a sentence about a task.
  late final _besideDay = {
    ..._opening.difference({..._lexicon.words('classWord')}),
    ...singleWords(_lexicon, const [
      'lastDay',
      'submit',
      'linkingWord',
      'itIs',
      'article',
      'beforeDay',
      'besideDay',
    ]),
  };

  /// "Bring", "dont forget": the class is told to do the task.
  late final _toldToDo = unicodeRegExp(
    '$notAfterWord(?:${anyOf(wordsOf(_lexicon, ['toldToDo', 'toldVerb']))}'
    '|${anyOf(_lexicon.words('negation'))}[ \\t]+'
    '${anyOf(_lexicon.words('forgetWord'))})$notBeforeWord',
  );

  /// "Dont forget", "remember".
  late final _reminds = unicodeRegExp(
    '$notAfterWord(?:${anyOf(_lexicon.words('remindWord'))}'
    '|${anyOf(_lexicon.words('negation'))}[ \\t]+'
    '${anyOf(_lexicon.words('forgetWord'))})$notBeforeWord',
  );

  late final _ordered = wholeWord(
    wordsOf(_lexicon, ['orderVerb', 'toldVerb', 'mustWord']),
  );

  /// "In classroom", "to Priya mam", but not "is in classroom", after the task.
  late final _handedIn = unicodeRegExp(
    '$notAfterWord(?:(?<!${anyOf(_lexicon.words('linkingWord'))}[ \\t]+)'
    '${anyOf(_lexicon.words('handInPlace'))}'
    '|to[ \\t]+(?:\\p{L}+[ \\t]+){1,2}${anyOf(_lexicon.words('teacher'))})'
    '$notBeforeWord',
  );

  /// "Later", "marks", "dont bring": not for the day of the task beside it.
  late final _notToday = unicodeRegExp(
    '$notAfterWord(?:${anyOf(wordsOf(_lexicon, ['notToday', 'resultWord']))}'
    '|(?!${anyOf(_lexicon.words('noWord'))}$notBeforeWord)'
    '${anyOf(_lexicon.words('negation'))}'
    '(?![ \\t]+${anyOf(_lexicon.words('forgetWord'))}))$notBeforeWord',
  );

  /// A part with no subject takes the one before; a part with a subject but no
  /// kind takes the kind of the next or, when it has its own date or nothing
  /// else to say and no later part has a kind, of the one before. A [header]
  /// line fills what is missing.
  void share(List<Piece> parts, List<Topic> topics, Topic header) {
    for (var i = 0; i < topics.length; i++) {
      // "Quiz postponed due to OS exam on friday, new date monday": the quiz.
      var before = i - 1;
      while (before > 0 && _causeFirst.hasMatch(parts[before].normalised)) {
        before--;
      }
      final from = i == 0 ? header : topics[before];
      final t = topics[i];
      // "Quiz postponed due to exam on friday": perhaps of another subject.
      if (i > 0 &&
          t.kind != null &&
          _causeFirst.hasMatch(parts[i].normalised)) {
        continue;
      }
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

  /// Whether [part] says when on the day, or tells the class to do its task or
  /// where to hand it in.
  bool _isForTheDay(Piece part) {
    final text = part.normalised;
    final task = _topics.kindWords(text).firstOrNull;
    return (_chooser.hasOnlyTime(part) ||
            _toldToDo.hasMatch(text) ||
            task != null && _handedIn.hasMatch(text.substring(task.end))) &&
        !_notToday.hasMatch(text);
  }

  /// Whether part [i] names a task without its day. On a line under a day,
  /// with no [donor], it may say anything that does not settle the task; beside
  /// a dated task it must be for the day too, or add nothing. Before the day it
  /// may open the message: "reminder: DBMS quiz and OS record tomorrow".
  bool namesTask(
    List<Piece> parts,
    List<MessageClass> types,
    int i,
    int? donor,
  ) {
    final part = parts[i], alone = donor == null;
    final opens =
        donor != null && donor > i && types[donor] == MessageClass.newDeadline;
    final topic = _topics.topic(part);
    if (part.dates.isNotEmpty ||
        isEmptyTopic(topic) ||
        isSettled(part, alone: alone)) {
      return false;
    }
    final bare = _topics.isBare(part);
    final forTheDay = _isForTheDay(part);
    if (_lexicon.has('classWord', part.normalised) && !forTheDay) {
      return bare && topic.kind != null;
    }
    return bare ||
        topic.kind != null &&
            !_actions.mentionsChange(part.normalised) &&
            _doubts.read(part) == null &&
            (alone ||
                forTheDay ||
                _topics.namesOnly(part, opens ? _opening : _harmless));
  }

  /// "Record done", "record is tough", "uploaded", "not needed", "no quiz",
  /// "due to the exam": a task that is over, only spoken of, or the reason for
  /// something else. On a line [alone] an assignment that was given out is still
  /// to be done, unless only its answers or marks were.
  bool isSettled(Piece part, {bool alone = false}) {
    final text = part.normalised;
    return _handedOut.hasMatch(text) &&
            (!alone || _lexicon.has('resultWord', text)) ||
        _reasonFirst.hasMatch(text) ||
        _handledWord.hasMatch(text) ||
        _topics.kindWords(text).any((k) {
          final after = text.substring(k.end);
          return _finished.hasMatch(after) ||
              _described.hasMatch(after) ||
              _noBefore.hasMatch(text.substring(0, k.start));
        });
  }

  /// Whether part [i] has the day of [from], another part or the line above,
  /// though nothing shows that it was said of this task too. It was in a list
  /// that ends in the day, for a plain name under "Friday:" and for "same day".
  /// With no [from] it has a day of its own.
  bool borrowsDay(List<Piece> parts, int i, Piece? from) {
    final part = parts[i];
    if (from == null) return _opensWithOther(part);
    if (_reminds.hasMatch(part.normalised)) return true;
    final at = parts.indexOf(from);
    if (at > i) {
      if (_actions.mentionsChange(from.normalised)) return true;
      // "Submit OS record, DBMS quiz friday": nobody submits a quiz.
      final kind = _topics.topic(from).kind;
      return _isForTheDay(part) &&
          kind != null &&
          kind != _topics.topic(part).kind &&
          ActionReader.isEvent(kind);
    }
    final plain =
        _topics.isBare(part) || _chooser.hasOnlyTime(part) && !isSettled(part);
    return !(plain && (at < 0 || _isHeading(from)) ||
        _lexicon.has('sameDay', part.normalised));
  }

  /// "Seminar on friday, submit OS record", "friday sir on leave, ...": before
  /// the comma after its day [part] names something, and no task.
  bool _opensWithOther(Piece part) {
    final day = _chooser.first(part);
    if (day == null) return false;
    final text = part.normalised;
    final task = _topics
        .kindWords(text)
        .where((k) => k.start >= day.end)
        .firstOrNull;
    final comma = task == null ? -1 : text.lastIndexOf(',', task.start);
    if (comma < day.end) return false;
    var lead = text.substring(0, comma);
    if (_topics.kindWords(lead).isNotEmpty) return false;
    for (final date in part.dates.reversed.where((d) => d.end <= comma)) {
      lead = lead.replaceRange(date.start, date.end, ' ');
    }
    for (final name in _topics.subjectsIn(part)) {
      lead = lead.replaceAll(name, ' ');
    }
    return word
        .allMatches(lead)
        .any(
          (w) =>
              anyLetter.matchAsPrefix(w[0]!) != null &&
              !_besideDay.contains(w[0]),
        );
  }

  /// "Friday: DBMS quiz", "submissions on friday: DBMS assignment".
  bool _isHeading(Piece part) {
    final day = part.dates.firstOrNull;
    final text = part.normalised;
    return day != null &&
        text.substring(day.end).trimLeft().startsWith(':') &&
        _topics.kindWords(text.substring(0, day.start)).isEmpty;
  }

  /// The last deadline before part [i] that names a day.
  Piece? dayBefore(List<Piece> parts, List<MessageClass> types, int i) {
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
  /// also" takes more than the date of a deadline from the one before. A part
  /// that tells the class to do its task is complete with the day before it,
  /// or with the new day of a change, unless it is part of a list: "submit OS
  /// record and CN record by monday".
  int? donor(List<Piece> parts, List<MessageClass> types, int i) {
    bool says(int j) =>
        types[j] != MessageClass.unrelated &&
        (types[j] != MessageClass.question || parts[j].dates.isNotEmpty);
    final also = _isAlso(parts[i]);
    int? before;
    for (var j = i - 1; j >= 0 && before == null; j--) {
      if (!says(j)) continue;
      // "OS quiz at 2 pm" has its day from a part before it.
      if (_chooser.hasOnlyTime(parts[j]) &&
          dayBefore(parts, types, j) != null) {
        continue;
      }
      final lends =
          types[j] == MessageClass.newDeadline ||
          _isOrdered(parts, i) && _movesToDay(parts[j], types[j]);
      if (!also && !lends) break;
      before = j;
    }
    final told = before != null && _isForTheDay(parts[i]);
    if (told && !_topics.isBare(parts[i])) return before;
    final kind = _topics.topic(parts[i]).kind;
    for (var j = i + 1; j < parts.length; j++) {
      if (!says(j)) continue;
      // "Submit OS record, DBMS quiz cancelled": the record is not.
      if (_isOrderBeside(parts, types, i, j) &&
          !_movesToDay(parts[j], types[j])) {
        return before;
      }
      if (told && kind != null && kind != _topics.topic(parts[j]).kind) {
        return before;
      }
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

  bool _movesToDay(Piece part, MessageClass type) =>
      type == MessageClass.change &&
      _chooser.change(part, _actions.read(part)).date != null;

  /// Whether part [i] is an order and part [j] changes another task.
  bool _isOrderBeside(
    List<Piece> parts,
    List<MessageClass> types,
    int i,
    int j,
  ) {
    if (types[j] != MessageClass.change &&
            types[j] != MessageClass.cancellation &&
            types[j] != MessageClass.postponedNoDate ||
        !_isOrdered(parts, i)) {
      return false;
    }
    final own = _topics.topic(parts[i]), other = _topics.topic(parts[j]);
    // "Submit OS record, date extended to friday" is about one task.
    return !isEmptyTopic(other) &&
        (hasSubject(other)
            ? own != other
            : own.kind != other.kind ||
                  other.number != null && own.number != other.number);
  }

  /// "Bring OS record", "OS record is compulsory", or "CN record" after them.
  bool _isOrdered(List<Piece> parts, int i) =>
      _ordered.hasMatch(parts[i].normalised)
      ? _isForTheDay(parts[i])
      : i > 0 && _topics.isBare(parts[i]) && _isOrdered(parts, i - 1);

  /// What part [i] takes from its [donor]: what becomes of it and the day. An
  /// order beside a change is new: "quiz moved to friday, bring your record".
  (MessageClass, Piece) taken(
    List<Piece> parts,
    List<MessageClass> types,
    int i,
    int donor,
    DateTime sentAt,
  ) {
    final from = parts[donor];
    final lent =
        types[donor] == MessageClass.change &&
            (donor < i
                ? !_isAlso(parts[i])
                : _isOrderBeside(parts, types, i, donor))
        ? _chooser.newDay(from, _actions.read(from), sentAt)
        : null;
    return (
      lent == null ? types[donor] : MessageClass.newDeadline,
      _chooser.withTimeOf(parts[i], lent ?? from),
    );
  }

  /// "OS record also": what was said before goes for it too. "Submit OS record
  /// also" is an order of its own.
  bool _isAlso(Piece part) =>
      _alsoWord.hasMatch(part.normalised) &&
      !_ordered.hasMatch(part.normalised);

  bool _opensWithDate(Piece part) =>
      part.dates.isNotEmpty &&
      _besideDate.hasMatch(
        part.normalised.substring(0, part.dates.first.start),
      );
}
