/// Remembers the lines that only name a topic or a day, for the lines below.
library;

import 'clause_words.dart';
import 'model.dart';

/// Lines such as "DBMS:" and "Assignment 2", which wait for a date, and
/// "Friday:", whose date waits for tasks.
class Headings {
  /// The last topic line, completed from the ones before it.
  Topic current = noTopic;

  /// The date of the last line that was nothing but one.
  Piece? day;

  final _waiting = <Topic>[];
  bool _used = false;

  /// Whether a line names a task whose date has not come yet.
  bool get awaitsDate => !_used && _waiting.any(_isTask);

  /// The topics that a line without a subject is about: every task waiting
  /// for a date or, when the line [namesTask] itself, every subject.
  List<Topic> above({required bool namesTask}) {
    final all = [..._waiting.where((t) => _isTask(t) != namesTask)];
    final mixed = namesTask && all.length < _waiting.length;
    return _used || mixed || all.length < 2 ? [current] : all;
  }

  static bool _isTask(Topic t) => t.kind != null || t.number != null;

  /// Takes in a topic line and returns its topic, with a missing subject or
  /// kind taken from the line before: "DBMS", then "Assignment 2".
  Topic add(Topic heading) {
    final last = current;
    final completes = !_used && _isTask(last) != _isTask(heading);
    final fitting = hasSubject(heading) != hasSubject(last);
    if (hasSubject(heading)) {
      final takesTask = completes && fitting;
      current = joinTopic(
        subject: heading,
        kind: heading.kind ?? (takesTask ? last.kind : null),
        number: heading.number ?? (takesTask ? last.number : null),
      );
    } else {
      current = joinTopic(
        subject: last,
        kind: heading.kind,
        number: heading.number,
      );
    }
    if (_used) _waiting.clear();
    _used = false;
    final replaces =
        completes &&
        (fitting || sameSubject(heading, last)) &&
        _waiting.isNotEmpty;
    if (replaces) _waiting.removeLast();
    _waiting.add(current);
    return current;
  }

  /// A date or a change has reached the waiting lines.
  void use() => _used = true;

  /// Another subject has taken over.
  void clear() {
    current = noTopic;
    _waiting.clear();
  }
}
