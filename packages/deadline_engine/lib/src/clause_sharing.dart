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

  /// "Uploaded", "will be announced", "not needed", anywhere.
  late final _handledWord = unicodeRegExp(
    '$notAfterWord(?:(?<!be[ \\t]+)${anyOf(_lexicon.words('handedOut'))}'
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

  /// A part with no subject takes the one before; a part with a subject but no
  /// kind takes the kind of the next or, when it has its own date or nothing
  /// else to say and no later part has a kind, of the one before. A [header]
  /// line fills what is missing.
  void share(List<Piece> parts, List<Topic> topics, Topic header) {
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

  /// Whether [part] names a task without its day. On a line [alone] under a
  /// day it may say anything that does not settle the task; beside a dated
  /// task, only words that are known to add nothing.
  bool namesTask(Piece part, {required bool alone}) {
    final topic = _topics.topic(part);
    if (part.dates.isNotEmpty || isEmptyTopic(topic) || isSettled(part)) {
      return false;
    }
    final bare = _topics.isBare(part);
    if (_lexicon.has('classWord', part.normalised)) {
      return bare && topic.kind != null;
    }
    return bare ||
        topic.kind != null &&
            !_actions.mentionsChange(part.normalised) &&
            _doubts.read(part) == null &&
            (alone || _topics.namesOnly(part, _harmless));
  }

  /// "Record done", "record is tough", "uploaded", "not needed", "no quiz",
  /// "due to the exam": a task that is over, only spoken of, or the reason for
  /// something else.
  bool isSettled(Piece part) {
    final text = part.normalised;
    return _reasonFirst.hasMatch(text) ||
        _handledWord.hasMatch(text) ||
        _topics.kindWords(text).any((k) {
          final after = text.substring(k.end);
          return _finished.hasMatch(after) ||
              _described.hasMatch(after) ||
              _noBefore.hasMatch(text.substring(0, k.start));
        });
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
  /// also" takes more than the date of a deadline from the one before.
  int? donor(List<Piece> parts, List<MessageClass> types, int i) {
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
}
