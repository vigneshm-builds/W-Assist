/// What the screens show, and everything the student can do.
library;

import 'dart:isolate';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:flutter/foundation.dart';

import '../data/radar_store.dart';
import 'changes.dart';
import 'choices.dart';
import 'update_service.dart';
import 'wording.dart';

/// Runs work that takes long off the thread that draws the screen.
typedef Runner = Future<T> Function<T>(T Function() work);

Future<T> _inIsolate<T>(T Function() work) => Isolate.run(work);

/// An export that was read but not imported yet.
class ChatFile {
  /// The group it came from, by its file name.
  final String? groupName;
  final String text;
  final int messages;
  final DateTime first;
  final DateTime last;

  /// Whether 03/04 can be 3 April as well as 4 March, and when the chat would
  /// start in each case.
  final bool dayOrderUnclear;
  final DateTime firstDayFirst;
  final DateTime firstMonthFirst;

  const ChatFile({
    required this.groupName,
    required this.text,
    required this.messages,
    required this.first,
    required this.last,
    required this.dayOrderUnclear,
    required this.firstDayFirst,
    required this.firstMonthFirst,
  });
}

/// An older message that was not known when the student set a date, and that
/// gives another one.
typedef MissedDate = ({Deadline deadline, DueDate said, String sender});

typedef Imported = ({int added, List<Change> changes, List<MissedDate> missed});

String? groupNameOf(String fileName) => RegExp(
  r'^WhatsApp Chat (?:with|-) (.+?)(?: ?\(\d+\))?\.(?:txt|zip)$',
  caseSensitive: false,
).firstMatch(fileName)?.group(1)?.trim();

ParsedExport _parse(String text, String groupId, bool? dayFirst) =>
    parseExport(text, groupId: groupId, dayFirst: dayFirst);

class Radar extends ChangeNotifier {
  final RadarStore store;
  final UpdateService service;
  final DateTime Function() clock;
  final Runner run;

  Radar({
    required this.store,
    required this.service,
    this.clock = DateTime.now,
    this.run = _inIsolate,
  });

  List<Group> _groups = const [];
  List<Subject> _subjects = const [];
  final _updates = <String, Update>{};
  final _messages = <String, Map<String, ChatMessage>>{};
  bool _isReady = false;

  /// False until the list was worked out for the first time.
  bool get isReady => _isReady;

  DateTime get now => clock();

  DateTime _lastEdit = DateTime(0);

  /// The time of a new edit: later than the last one, whose place in the
  /// order it would otherwise share.
  DateTime _editTime() {
    final time = now;
    return _lastEdit = time.isAfter(_lastEdit)
        ? time
        : _lastEdit.add(const Duration(microseconds: 1));
  }

  /// The WhatsApp groups, without the one for what the student added.
  List<Group> get chats => [
    for (final g in _groups)
      if (g.id != ownGroup.id) g,
  ];

  List<Subject> get subjects => _subjects;

  /// Words in the chats that may be subjects the student has not entered.
  List<String> get foundSubjects {
    final names = <String, String>{};
    for (final d in deadlines) {
      final word = d.topic.unknownSubject;
      if (word != null && d.status != DeadlineStatus.dismissed) {
        names.putIfAbsent(word.toLowerCase(), () => titleInWords(word));
      }
    }
    return names.values.toList()..sort();
  }

  Future<void> setSubjects(List<Subject> subjects) async {
    await store.setSubjects(subjects);
    _subjects = await store.subjects();
    for (final group in _groups) {
      await _update(group.id);
    }
    if (_isReady) notifyListeners();
  }

  List<Deadline> get deadlines => [
    for (final u in _updates.values) ...u.result.deadlines,
  ];

  Deadline? deadline(String id) {
    for (final d in deadlines) {
      if (d.id == id) return d;
    }
    // An older message can give it another id.
    for (final d in deadlines) {
      if (d.messageIds.any((m) => id.startsWith(m))) return d;
    }
    return null;
  }

  ChatMessage? message(String groupId, String id) => _messages[groupId]?[id];

  /// The questions that still matter, about the nearest dates first.
  List<Asked> get questions {
    final asked = [
      for (final MapEntry(key: groupId, value: update) in _updates.entries)
        for (final q in update.result.questions)
          Asked(
            groupId: groupId,
            question: q,
            message: message(groupId, q.messageId),
            about: [
              for (final id in q.deadlineIds)
                ...update.result.deadlines.where((d) => d.id == id),
            ],
          ),
    ].where((a) => !isLongPast(a, now)).toList();
    final far = DueDate(day: DateTime(9999), minuteOfDay: null);
    DueDate first(Asked a) =>
        datesOf(a).firstOrNull ?? a.about.firstOrNull?.due ?? far;
    return asked..sort((a, b) => first(a).compareTo(first(b)));
  }

  /// Reads what came in and works out the list of every group.
  Future<void> load() async {
    _groups = await store.groups();
    _subjects = await store.subjects();
    for (final group in _groups) {
      await _update(group.id);
    }
    _isReady = true;
    notifyListeners();
  }

  Future<Update> _update(String groupId, {List<ChatMessage>? imported}) async {
    final update = await service.update(groupId, imported: imported);
    _updates[groupId] = update;
    _messages[groupId] = {for (final m in update.messages) m.id: m};
    _groups = await store.groups();
    if (_isReady) notifyListeners();
    return update;
  }

  Future<void> _edit(String groupId, StudentEdit edit) async {
    await store.addEdit(groupId, edit);
    await _update(groupId);
  }

  /// Takes back the last thing the student did in [groupId].
  Future<void> takeBack(String groupId) async {
    await store.removeLastEdit(groupId);
    await _update(groupId);
  }

  Future<void> tick(Deadline d, bool ticked) {
    // At once: a long chat takes a moment to work out again.
    final update = _updates[d.groupId]!;
    _updates[d.groupId] = Update(
      result: ReplayResult(
        deadlines: [
          for (final other in update.result.deadlines)
            other.id == d.id ? other.copyWith(ticked: ticked) : other,
        ],
        questions: update.result.questions,
      ),
      messages: update.messages,
      changes: update.changes,
      added: update.added,
    );
    notifyListeners();
    return _edit(
      d.groupId,
      Tick(madeAt: _editTime(), deadlineId: d.id, ticked: ticked),
    );
  }

  Future<void> setDate(Deadline d, DueDate due) => _edit(
    d.groupId,
    SetDate(madeAt: _editTime(), deadlineId: d.id, due: due),
  );

  Future<void> dismiss(Deadline d) =>
      _edit(d.groupId, Dismiss(madeAt: _editTime(), deadlineId: d.id));

  Future<void> undo(Deadline d, HistoryEntry change) => _edit(
    d.groupId,
    UndoChange(
      madeAt: _editTime(),
      deadlineId: d.id,
      messageId: change.messageId,
    ),
  );

  Future<void> add(String groupId, String title, DueDate due) {
    final at = _editTime();
    return _edit(
      groupId,
      AddByHand(
        madeAt: at,
        id: 'own-${at.microsecondsSinceEpoch}',
        groupId: groupId,
        title: title,
        due: due,
      ),
    );
  }

  /// Carries out [choice]. False when the engine could not: then nothing is
  /// kept, so the question stays as it was.
  Future<bool> answer(Asked asked, Choice choice) async {
    if (choice.newSubject case final word?) {
      await setSubjects([..._subjects, Subject(name: word, aliases: const [])]);
      return true;
    }
    await store.addEdit(asked.groupId, choice.edit!(_editTime()));
    final update = await _update(asked.groupId);
    if (!update.result.questions.contains(asked.question)) return true;
    await takeBack(asked.groupId);
    return false;
  }

  // Importing.

  /// Reads an export without storing any of it. Throws an
  /// [ExportFormatException] when it is not one.
  Future<ChatFile> read(String fileName, List<int> bytes) async {
    final runner = run;
    final (text, parsed, starts) = await runner(
      () => _readFile(bytes, fileName),
    );
    final times = [for (final m in parsed.messages) m.sentAt]..sort();
    return ChatFile(
      groupName: groupNameOf(fileName),
      text: text,
      messages: times.length,
      first: times.first,
      last: times.last,
      dayOrderUnclear: parsed.dayOrderUnclear,
      firstDayFirst: starts.$1,
      firstMonthFirst: starts.$2,
    );
  }

  static (String, ParsedExport, (DateTime, DateTime)) _readFile(
    List<int> bytes,
    String fileName,
  ) {
    final text = readExportText(bytes, fileName);
    final parsed = _parse(text, '', null);
    DateTime start(bool dayFirst) => parsed.dayOrderUnclear
        ? _parse(text, '', dayFirst).messages.first.sentAt
        : parsed.messages.first.sentAt;
    if (parsed.messages.isEmpty) {
      throw const ExportFormatException('This chat has no messages in it.');
    }
    return (text, parsed, (start(true), start(false)));
  }

  /// The id of the chosen group called [name], made when there is none yet.
  Future<String> chooseGroup(String name) async {
    for (final group in chats) {
      if (group.name == name) return group.id;
    }
    final id = 'chat-${now.microsecondsSinceEpoch}';
    await store.addGroup(Group(id: id, name: name));
    return id;
  }

  Future<Imported> import(
    ChatFile file,
    String groupId, {
    bool? dayFirst,
  }) async {
    final runner = run;
    final messages = await _parseIn(runner, file.text, groupId, dayFirst);
    final before = _messages[groupId]?.keys.toSet() ?? {};
    final edits = await store.edits(groupId);
    final update = await _update(groupId, imported: messages);
    return (
      added: update.added,
      changes: update.changes,
      missed: _missed(update, before, edits),
    );
  }

  static Future<List<ChatMessage>> _parseIn(
    Runner run,
    String text,
    String groupId,
    bool? dayFirst,
  ) => run(() => _parse(text, groupId, dayFirst).messages);

  /// An edit does not say what the student had read when making it. So a date
  /// in a message that is new here, but was sent before the student set one,
  /// is shown to them.
  static List<MissedDate> _missed(
    Update update,
    Set<String> before,
    List<StudentEdit> edits,
  ) {
    final missed = <MissedDate>[];
    for (final d in update.result.deadlines) {
      if (d.status != DeadlineStatus.open) continue;
      final own = d.history.lastIndexWhere(
        (h) => h.messageId.isEmpty && h.to == d.due,
      );
      if (own < 0 || !edits.any((e) => e is SetDate && e.due == d.due)) {
        continue;
      }
      for (final h in d.history) {
        final said = h.to;
        if (h.messageId.isEmpty ||
            before.contains(h.messageId) ||
            said == null ||
            said == d.due ||
            h.at.isAfter(d.history[own].at)) {
          continue;
        }
        missed.add((deadline: d, said: said, sender: h.sender));
      }
    }
    return missed;
  }
}
