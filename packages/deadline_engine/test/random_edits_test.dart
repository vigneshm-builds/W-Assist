import 'dart:math';

import 'package:deadline_engine/src/announcement.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// Random chats. The student acts on the list that a part of each gives, and
/// then the rest is imported.
void main() {
  test('edits hold in any order and after the rest is imported', () {
    for (var seed = 0; seed < 30; seed++) {
      final random = Random(seed);
      final chat = _chat(random);
      final part = [
        for (final m in chat)
          if (random.nextInt(4) != 0) m,
      ];
      final before = run(part);
      final possible = _edits(before, chat.last.sentAt, random);
      if (possible.isEmpty) continue;
      final edit = possible[random.nextInt(possible.length)];
      final story = [for (final m in chat) '$m', '$edit'].join('\n');

      for (final messages in [part, chat]) {
        final result = run(messages, [edit]);
        final shuffled = [...messages, ...part]..shuffle(random);
        expect(run(shuffled, [edit, edit]), result, reason: story);
        _expectHeld(edit, before, result, story);
        _expectOthersKept(edit, before, run(messages), result, story);
      }
    }
  });

  test('a missed message never takes an edit to what was kept', () {
    for (var seed = 900; seed < 1100; seed++) {
      final random = Random(seed);
      final chat = _similar(random);
      final missed = chat[random.nextInt(chat.length)];
      final part = [
        for (final m in chat)
          if (m != missed) m,
      ];
      final before = run(part);
      final alone = run(chat);
      for (final edit in _edits(before, chat.last.sentAt, random)) {
        final story = [
          for (final m in chat) '${m == missed ? 'missed ' : ''}$m',
          '$edit',
        ].join('\n');
        final result = run(chat, [edit]);
        _expectOthersKept(edit, before, alone, result, story);
      }
    }
  });

  test('an edit of the only entry leaves no copy of it', () {
    for (var seed = 0; seed < 600; seed++) {
      final chat = _similar(Random(seed));
      final before = run(chat);
      final only = before.deadlines.singleOrNull;
      if (only == null || only.status != DeadlineStatus.open) continue;
      final now = chat.last.sentAt.add(const Duration(minutes: 1));
      for (final edit in [
        Tick(deadlineId: only.id, madeAt: now, ticked: true),
        Dismiss(deadlineId: only.id, madeAt: now),
      ]) {
        if (_canBeAnother(chat, only, isTick: edit is Tick)) continue;
        expect(
          run(chat, [edit]).deadlines.where((d) => !d.ticked),
          isEmpty,
          reason: [...chat, edit].join('\n'),
        );
      }
    }
  });

  test('many edits give the same result in any order', () {
    for (var seed = 100; seed < 112; seed++) {
      final random = Random(seed);
      final chat = _chat(random);
      final edits = <StudentEdit>[];
      for (var i = 0; i < 4; i++) {
        final now = chat.last.sentAt.add(Duration(minutes: i));
        final possible = _edits(run(chat, edits), now, random);
        if (possible.isEmpty) break;
        edits.add(possible[random.nextInt(possible.length)]);
      }
      final result = run(chat, edits);
      expect(
        run([...chat]..shuffle(random), [...edits]..shuffle(random)),
        result,
        reason: '$chat\n$edits',
      );
      final listedIds = {for (final d in result.deadlines) d.id};
      for (final question in result.questions) {
        expect(listedIds.containsAll(question.deadlineIds), isTrue);
      }
    }
  });
}

List<ChatMessage> _chat(Random random) {
  T pick<T>(List<T> from) => from[random.nextInt(from.length)];
  var time = at(4, 8);
  return [
    for (var i = 0; i < 4 + random.nextInt(6); i++)
      () {
        time = time.add(Duration(minutes: pick([0, 1, 40, 300, 1500])));
        final work = pick([
          'DBMS assignment 1',
          'DBMS assignment 2',
          'DBMS assignment',
          'DBMS quiz',
          'OS record',
          'Assignment 2',
          'Quiz',
        ]);
        final day = 5 + random.nextInt(11);
        final text = pick([
          '$work due $day Jan',
          '$work due $day Jan',
          '$work moved to $day Jan',
          '$work moved to $day Jan',
          '$work extended by 2 days',
          '$work cancelled',
          '$work is not cancelled',
          '$work postponed, date later',
          '$work due next Friday',
          'No extension for $work, $day Jan only',
        ]);
        return say(text, time, by: pick(['Arun', 'Bala', 'Priya']), id: 'm$i');
      }(),
  ];
}

/// A short chat in which the messages can all be about the same work or not.
List<ChatMessage> _similar(Random random) {
  T pick<T>(List<T> from) => from[random.nextInt(from.length)];
  final works = pick([
    ['Quiz', 'DBMS quiz'],
    ['Quiz', 'DBMS quiz', 'OS quiz'],
    ['DBMS quiz'],
    ['DBMS assignment', 'DBMS assignment 2'],
    ['DBMS assignment', 'DBMS assignment 1', 'DBMS assignment 2'],
    ['Assignment 2', 'DBMS assignment 2', 'DBMS assignment'],
  ]);
  var time = at(4, 8);
  return [
    for (var i = 0; i < 3 + random.nextInt(3); i++)
      () {
        time = time.add(Duration(minutes: pick([3, 40, 300, 900, 1500])));
        final work = pick(works);
        final day = pick([5, 9, 12, 12, 14]);
        final text = pick([
          '$work due $day Jan',
          '$work due $day Jan',
          '$work due $day Jan',
          '$work due next Friday',
          '$work moved to $day Jan',
          '$work moved to $day Jan',
          '$work extended by 2 days',
          '$work cancelled',
        ]);
        return say(text, time, by: pick(['Arun', 'Bala', 'Priya']), id: 'm$i');
      }(),
  ];
}

/// What the student could do with [shown] at [seen] or just after.
List<StudentEdit> _edits(ReplayResult shown, DateTime seen, Random random) {
  final now = seen.add(const Duration(minutes: 1));
  return [
    for (final Deadline(:id, :history) in shown.deadlines) ...[
      Tick(madeAt: now, deadlineId: id, ticked: true),
      Dismiss(madeAt: now, deadlineId: id),
      SetDate(madeAt: now, deadlineId: id, due: jan(5 + random.nextInt(11))),
      for (final entry in history.skip(1))
        if (entry.messageId.isNotEmpty)
          UndoChange(madeAt: now, deadlineId: id, messageId: entry.messageId),
    ],
    for (final q in shown.questions)
      if (q.kind case QuestionKind.whichDate || QuestionKind.conflict)
        if (q.proposed case final proposed?)
          AnswerDate(madeAt: now, questionId: q.id, due: proposed)
        else
          ...const <StudentEdit>[]
      else
        for (final id in [null, ...q.deadlineIds])
          AnswerDeadline(
            madeAt: now,
            questionId: q.id,
            deadlineId: id,
            isNew: false,
          ),
  ];
}

/// Whether an announcement in [chat], where [only] is listed, can be of other
/// work: by another name, or after a cancellation or a date that has passed.
bool _canBeAnother(
  List<ChatMessage> chat,
  Deadline only, {
  required bool isTick,
}) {
  final change = RegExp(' (due|moved|extended|cancelled)');
  if ({for (final m in chat) m.text.split(change).first}.length > 1) {
    return true;
  }
  final announced = chat.where((m) => m.text.contains(' due ')).skip(1);
  return announced.any((m) {
    final earlier = chat.takeWhile((e) => e != m);
    final dates = [
      for (final e in earlier) ?_firstDay(e.text),
      for (final h in only.history)
        if (h.at.isBefore(m.sentAt)) ?h.to?.day,
    ];
    final day = m.text.contains('next Friday')
        ? DateTime(2027, 1, 15)
        : _firstDay(m.text)!;
    return earlier.any((e) => e.text.endsWith('cancelled')) ||
        dates.any(
          (date) =>
              _isOver(date, m.sentAt) &&
              (!isTick || day.difference(date).inDays >= 6),
        );
  });
}

DateTime? _firstDay(String text) {
  if (text.contains('next Friday')) return DateTime(2027, 1, 8);
  final day = RegExp(r'(\d+) Jan').firstMatch(text)?.group(1);
  return day == null ? null : DateTime(2027, 1, int.parse(day));
}

bool _isOver(DateTime day, DateTime time) =>
    !time.isBefore(DateTime(day.year, day.month, day.day + 1));

/// What was listed [before] and not edited must still be listed in [result]
/// and not ticked, or be asked about. It may only be cancelled or have a later
/// date by a message that is newer than its own, or as the import [alone] does.
/// A tick may reach it if it is due less than 6 days after a date of the same
/// work that has passed.
void _expectOthersKept(
  StudentEdit edit,
  ReplayResult before,
  ReplayResult alone,
  ReplayResult result,
  String story,
) {
  List<String> askedBy(String questionId) =>
      before.questions.singleWhere((q) => q.id == questionId).deadlineIds;
  final edited = switch (edit) {
    Tick(:final deadlineId) ||
    SetDate(:final deadlineId) ||
    Dismiss(:final deadlineId) ||
    UndoChange(:final deadlineId) => [deadlineId],
    AnswerDeadline(:final questionId, :final deadlineId) =>
      deadlineId == null ? askedBy(questionId) : [deadlineId],
    AnswerDate(:final questionId) => askedBy(questionId),
    AddByHand() || Remark() => const <String>[],
  };
  for (final kept in before.deadlines) {
    if (edited.contains(kept.id) || kept.status == DeadlineStatus.cancelled) {
      continue;
    }
    bool isNewer(HistoryEntry h) =>
        h.messageId.isNotEmpty &&
        h.at.isAfter(kept.history.first.at) &&
        !kept.history.any((k) => k.messageId == h.messageId);
    bool isKept(Deadline d) {
      final isIt =
          d.id == kept.id || d.messageIds.any(kept.messageIds.contains);
      if (d.ticked || !isIt && !sameWork(d.topic, kept.topic)) return false;
      if (d.status != kept.status && d.status != DeadlineStatus.open) {
        // Without the undone change the two can be the same work.
        return (isIt || edit is UndoChange) && d.history.any(isNewer);
      }
      final today = DateTime(
        edit.madeAt.year,
        edit.madeAt.month,
        edit.madeAt.day,
      );
      return d.reminderDates.contains(kept.due) ||
          !edited.contains(d.id) && d.history.any(isNewer) ||
          isIt &&
              d.reminderDates.any(
                (r) => !r.day.isBefore(today) && !r.day.isAfter(kept.due.day),
              );
    }

    bool isLeft(ReplayResult by) =>
        by.deadlines.any(isKept) ||
        by.questions.any(
          (q) =>
              q.id == '${kept.id}?' ||
              q.proposed == kept.due ||
              q.alternative == kept.due,
        );
    // What stands for it after the import. A newer message can have settled the
    // only question about it, with or without the edit.
    final itself = alone.deadlines.where((d) => d.id == kept.id);
    final own = itself.isNotEmpty
        ? itself
        : alone.deadlines.where(
            (d) => d.messageIds.any(kept.messageIds.contains),
          );
    final others = alone.deadlines.where(
      (d) => sameWork(d.topic, kept.topic) && !edited.contains(d.id),
    );
    final now = own.isNotEmpty ? own : others;
    final isAsAlone =
        now.isNotEmpty &&
        now.every(
          (d) => result.deadlines.any(
            (r) =>
                r.id == d.id &&
                !r.ticked &&
                r.status == d.status &&
                r.due == d.due,
          ),
        );
    final latest =
        before.questions
            .where((q) => q.id == '${kept.id}?')
            .firstOrNull
            ?.alternative ??
        kept.due;
    // The dates that kept the two apart when the student looked.
    final passed = [
      for (final d in before.deadlines)
        if (edited.contains(d.id) && d.title == kept.title)
          for (final h in d.history)
            if (h.to case final to? when _isOver(to.day, kept.history.first.at))
              to.day,
    ];
    bool isTickedToo(Deadline d) =>
        d.ticked &&
        d.title == kept.title &&
        d.messageIds.any(kept.messageIds.contains) &&
        passed.isNotEmpty &&
        passed.every((p) => latest.day.difference(p).inDays < 6);

    final isTicked = edit is Tick && result.deadlines.any(isTickedToo);
    expect(
      isLeft(result) || isAsAlone || isTicked,
      isTrue,
      reason: 'lost $kept\n$story',
    );
  }
}

void _expectHeld(
  StudentEdit edit,
  ReplayResult before,
  ReplayResult result,
  String story,
) {
  // The deadline may have an older founder now, but it is the same work.
  Iterable<Deadline> same(String id) {
    final known = result.deadlines.where((d) => d.id == id);
    if (known.isNotEmpty) return known;
    final messageId = id.substring(0, id.lastIndexOf('#'));
    return result.deadlines.where((d) => d.messageIds.contains(messageId));
  }

  switch (edit) {
    case Tick(:final deadlineId):
      expect(same(deadlineId).map((d) => d.ticked), [true], reason: story);
    case SetDate(:final deadlineId, :final due):
      expect(same(deadlineId).map((d) => d.due), [due], reason: story);
    case Dismiss(:final deadlineId):
      expect(
        result.deadlines.where((d) => d.id == deadlineId),
        isEmpty,
        reason: story,
      );
    case UndoChange(:final deadlineId, :final messageId):
      final known = same(deadlineId).single;
      expect(
        known.history
            .skip(1)
            .where((h) => h.messageId == messageId && h.from != h.to),
        isEmpty,
        reason: story,
      );
    case AnswerDeadline(:final questionId) || AnswerDate(:final questionId):
      final asked = before.questions.singleWhere((q) => q.id == questionId);
      expect(
        result.questions.where((q) => q.id == asked.id && q.kind == asked.kind),
        isEmpty,
        reason: story,
      );
    case AddByHand() || Remark():
      break;
  }
}
