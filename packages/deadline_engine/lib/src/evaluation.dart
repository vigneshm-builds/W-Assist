/// Compares the engine's answer with hand-made labels.
library;

import 'dart:convert';

import 'model.dart';

/// A deadline as a person labelled it.
class Expected {
  final Topic topic;
  final DueDate due;

  const Expected({required this.topic, required this.due});
}

/// The contents of one label file.
class Labels {
  final List<Subject> subjects;
  final List<Expected> deadlines;

  const Labels({required this.subjects, required this.deadlines});
}

/// How a result compares with the labels.
class Score {
  /// Deadlines with the labelled date.
  final int correct;

  /// Labels the engine has no deadline for.
  final int missed;

  /// Deadlines no label asks for.
  final int falseDeadlines;

  /// Deadlines on another day, or at another time than the labelled one.
  final int wrongDates;

  /// The part of [wrongDates] where the engine's day is later, or its time on
  /// the right day. A missing time is not later.
  final int wrongLaterDates;

  /// Deadlines with an open question, plus questions naming no open deadline.
  final int questions;

  const Score({
    required this.correct,
    required this.missed,
    required this.falseDeadlines,
    required this.wrongDates,
    required this.wrongLaterDates,
    required this.questions,
  });

  @override
  String toString() =>
      'correct: $correct\n'
      'missed: $missed\n'
      'false deadlines: $falseDeadlines\n'
      'wrong dates: $wrongDates\n'
      'wrong dates that are later: $wrongLaterDates\n'
      'questions: $questions';
}

/// Scores the open deadlines of [result] against [expected].
///
/// A deadline named in an open question counts only as a question.
Score evaluate(ReplayResult result, List<Expected> expected) {
  final open = [
    for (final deadline in result.deadlines)
      if (deadline.status == DeadlineStatus.open) deadline,
  ];
  final asked = {for (final q in result.questions) ...q.deadlineIds};
  final pairs = _pair(open, expected, asked);

  var correct = 0;
  var falseDeadlines = 0;
  var wrongDates = 0;
  var wrongLaterDates = 0;
  final openIds = {for (final deadline in open) deadline.id};
  var questions = result.questions
      .where((q) => !q.deadlineIds.any(openIds.contains))
      .length;

  for (var i = 0; i < open.length; i++) {
    final label = pairs[i];
    if (asked.contains(open[i].id)) {
      questions++;
    } else if (label == null) {
      falseDeadlines++;
    } else if (_sameDue(open[i].due, label.due)) {
      correct++;
    } else {
      wrongDates++;
      if (_isLater(open[i].due, label.due)) wrongLaterDates++;
    }
  }

  return Score(
    correct: correct,
    missed: expected.length - pairs.length,
    falseDeadlines: falseDeadlines,
    wrongDates: wrongDates,
    wrongLaterDates: wrongLaterDates,
    questions: questions,
  );
}

/// Whether [actual] is what the label asks for. A label without a time
/// accepts any time on its day.
bool _sameDue(DueDate actual, DueDate label) =>
    actual.day == label.day &&
    (label.minuteOfDay == null || actual.minuteOfDay == label.minuteOfDay);

/// Whether [actual] would remind too late: a later day, or a later time on
/// the same day when both have one.
bool _isLater(DueDate actual, DueDate label) {
  if (actual.day != label.day) return actual.day.isAfter(label.day);
  final time = actual.minuteOfDay;
  final labelled = label.minuteOfDay;
  return time != null && labelled != null && time > labelled;
}

/// Pairs deadlines with labels on the same topic, closest dates first.
/// Among equally close pairs, a deadline that is not in [asked] goes first,
/// then a pair where the deadline is late, so that a tie cannot hide lateness.
/// The rest is ordered by date and id, never by the order of the input.
/// The keys are indexes into [deadlines].
Map<int, Expected> _pair(
  List<Deadline> deadlines,
  List<Expected> expected,
  Set<String> asked,
) {
  final candidates = [
    for (var d = 0; d < deadlines.length; d++)
      for (var e = 0; e < expected.length; e++)
        if (_sameTopic(deadlines[d].topic, expected[e].topic))
          (
            deadline: d,
            label: e,
            distance: _distance(deadlines[d].due, expected[e].due),
          ),
  ];
  candidates.sort((a, b) {
    for (var i = 0; i < a.distance.length; i++) {
      final order = a.distance[i].compareTo(b.distance[i]);
      if (order != 0) return order;
    }
    final first = deadlines[a.deadline];
    final second = deadlines[b.deadline];
    final firstAsked = asked.contains(first.id);
    if (firstAsked != asked.contains(second.id)) return firstAsked ? 1 : -1;
    final firstLate = _isLater(first.due, expected[a.label].due);
    if (firstLate != _isLater(second.due, expected[b.label].due)) {
      return firstLate ? -1 : 1;
    }
    var order = first.due.compareTo(second.due);
    if (order == 0) order = first.id.compareTo(second.id);
    // Labels on one topic with one date are interchangeable.
    if (order == 0) {
      order = expected[a.label].due.compareTo(expected[b.label].due);
    }
    return order;
  });

  final pairs = <int, Expected>{};
  final usedLabels = <int>{};
  for (final c in candidates) {
    if (pairs.containsKey(c.deadline) || usedLabels.contains(c.label)) continue;
    pairs[c.deadline] = expected[c.label];
    usedLabels.add(c.label);
  }
  return pairs;
}

bool _sameTopic(Topic a, Topic b) =>
    _subjectKey(a) == _subjectKey(b) &&
    a.kind == b.kind &&
    a.number == b.number;

String? _subjectKey(Topic topic) =>
    (topic.subject ?? topic.unknownSubject)?.toLowerCase();

/// How far apart two dates are, compared part by part: an exact match with
/// a labelled time, then any other match, then days, then minutes. A label
/// without a time does not rank times.
List<int> _distance(DueDate actual, DueDate label) {
  final timed = label.minuteOfDay;
  final exact = timed != null && actual == label;
  // UTC, so that a clock change cannot shorten a day.
  int dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return [
    exact ? 0 : 1,
    _sameDue(actual, label) ? 0 : 1,
    (dayNumber(actual.day) - dayNumber(label.day)).abs(),
    timed == null ? 0 : ((actual.minuteOfDay ?? 24 * 60) - timed).abs(),
  ];
}

/// Reads a label file. Throws [FormatException] naming the entry at fault.
Labels parseLabels(String json) {
  final Object? root;
  try {
    root = jsonDecode(json);
  } on FormatException catch (e) {
    throw FormatException('labels: not valid JSON, ${e.message}');
  }
  final labels = _object(root, 'labels', const {'subjects', 'deadlines'});

  final subjects = [
    for (final (i, entry) in _list(labels['subjects'], 'subjects').indexed)
      _subject(entry, 'subjects[$i]'),
  ];
  // Every name and alias in lower case, to the subject's name.
  final names = {
    for (final subject in subjects)
      for (final word in [subject.name, ...subject.aliases])
        word.toLowerCase(): subject.name,
  };

  return Labels(
    subjects: subjects,
    deadlines: [
      for (final (i, entry) in _list(labels['deadlines'], 'deadlines').indexed)
        _expected(entry, 'deadlines[$i]', names),
    ],
  );
}

Subject _subject(Object? entry, String at) {
  final map = _object(entry, at, const {'name', 'aliases'});
  return Subject(
    name: _text(map['name'], '$at.name'),
    aliases: [
      for (final alias in _list(map['aliases'], '$at.aliases'))
        _text(alias, '$at.aliases'),
    ],
  );
}

Expected _expected(Object? entry, String at, Map<String, String> names) {
  final map = _object(entry, at, const {
    'subject',
    'kind',
    'number',
    'due',
    'time',
  });
  final subject = map['subject'];
  final number = map['number'];
  if (number != null && number is! int) {
    throw FormatException('$at.number: expected a whole number');
  }
  final kind = TaskKind.values.asNameMap()[map['kind']];
  if (kind == null && map['kind'] != null) {
    final kinds = TaskKind.values.map((k) => k.name).join(', ');
    throw FormatException('$at.kind: expected one of $kinds');
  }
  final name = subject == null
      ? null
      : names[_text(subject, '$at.subject').toLowerCase()];
  if (subject != null && name == null) {
    throw FormatException('$at.subject: "$subject" is not in subjects');
  }
  return Expected(
    topic: Topic(
      subject: name,
      kind: kind,
      number: number as int?,
      unknownSubject: null,
    ),
    due: DueDate(
      day: _day(map['due'], '$at.due'),
      minuteOfDay: map['time'] == null
          ? null
          : _minuteOfDay(map['time'], '$at.time'),
    ),
  );
}

/// [value] as an object holding no other keys than [keys].
Map<String, Object?> _object(Object? value, String at, Set<String> keys) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$at: expected an object');
  }
  for (final key in value.keys) {
    if (!keys.contains(key)) {
      throw FormatException('$at: unknown key "$key"');
    }
  }
  return value;
}

List<Object?> _list(Object? value, String at) => value is List<Object?>
    ? value
    : throw FormatException('$at: expected a list');

String _text(Object? value, String at) =>
    value is String ? value : throw FormatException('$at: expected text');

DateTime _day(Object? value, String at) {
  final text = _text(value, at);
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) {
    final day = DateTime.parse(text);
    // DateTime rolls 30 February over into March, so check the round trip.
    if (day.month == int.parse(text.substring(5, 7)) &&
        day.day == int.parse(text.substring(8))) {
      return day;
    }
  }
  throw FormatException('$at: expected a real date as yyyy-mm-dd');
}

int _minuteOfDay(Object? value, String at) {
  final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$')
      .firstMatch(_text(value, at));
  if (match == null) throw FormatException('$at: expected a time as hh:mm');
  return int.parse(match[1]!) * 60 + int.parse(match[2]!);
}
