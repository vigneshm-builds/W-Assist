/// Keeps the reminders on the phone in step with the list, and tells the
/// student what changed while the app was not open.
library;

import 'package:deadline_engine/deadline_engine.dart';

import '../data/alerts.dart';
import '../data/radar_store.dart';
import 'changes.dart';
import 'choices.dart';
import 'home_list.dart';
import 'alarms.dart';
import 'reminders.dart';
import 'wording.dart';

class Notice {
  final int id;
  final NoticeKind kind;
  final String title;
  final String body;

  /// Where a tap leads.
  final Map<String, Object?> payload;
  final bool canUndo;

  const Notice({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.payload,
    this.canUndo = false,
  });

  @override
  String toString() => 'Notice($title | $body)';
}

/// More changes at once than this are told in one notification.
const _mostNotices = 3;

class Notices {
  final RadarStore store;
  final Alerts alerts;
  final DateTime Function() clock;
  Future<void> _last = Future.value();

  Notices({
    required this.store,
    required this.alerts,
    this.clock = DateTime.now,
  });

  Future<ReminderTimes> times() async {
    final json = await store.setting('reminders');
    return json == null
        ? const ReminderTimes()
        : ReminderTimes.fromJson((json as Map).cast());
  }

  Future<void> setTimes(ReminderTimes times) =>
      store.setSetting('reminders', times.toJson());

  Future<Overrides> overrides() async => {
    for (final MapEntry(:key, :value)
        in (await store.setting('reminders-off') as Map? ?? const {}).entries)
      key as String: {
        for (final name in value as List)
          ReminderKind.values.byName(name as String),
      },
  };

  Future<void> setOff(Deadline d, Set<ReminderKind> off) async {
    final all = await overrides()
      ..removeWhere((id, _) => d.messageIds.any(id.startsWith))
      ..[d.id] = off;
    await store.setSetting('reminders-off', {
      for (final MapEntry(:key, :value) in all.entries)
        key: [for (final kind in value) kind.name],
    });
  }

  Future<AlarmChoices> alarms() async => {
    for (final MapEntry(:key, :value)
        in (await store.setting('alarms') as Map? ?? const {}).entries)
      key as String: AlarmChoice.fromJson((value as Map).cast()),
  };

  /// Null turns the alarm of [d] off.
  Future<void> setAlarm(Deadline d, AlarmChoice? choice) async {
    final all = await alarms()
      ..removeWhere((id, _) => id == d.id || d.messageIds.any(id.startsWith));
    if (choice != null) all[d.id] = choice;
    await store.setSetting('alarms', {
      for (final MapEntry(:key, :value) in all.entries) key: value.toJson(),
    });
  }

  Future<void> _setAlarms(List<Deadline> deadlines, Set<String> failed) async {
    final now = clock();
    final set = alarmsIn(deadlines, await alarms(), now);
    await alerts.setAlarms(
      [
        for (final MapEntry(key: d, value: choice) in set.entries)
          if (choice.at(d.due).isAfter(now)) AlarmCall.of(d, choice),
      ],
      kept: {for (final d in set.keys) d.id},
      unknown: failed,
    );
  }

  /// Sets the reminders for all [deadlines]. One run after another.
  /// Those of the [failed] groups, whose list is not known, are left alone.
  Future<void> sync(
    List<Deadline> deadlines,
    List<Question> questions, {
    List<DateTime> mails = const [],
    Set<String> failed = const {},
  }) {
    final next = _last.then((_) => _sync(deadlines, questions, mails, failed));
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Sets the evenings that are told in one, and gives the reminders that this
  /// makes needless.
  Future<Set<int>> _setSummaries(
    List<Reminder> schedule,
    List<DateTime> mails,
  ) async {
    final now = clock();
    final all = summariesFor(schedule, mails, await times(), now);
    final before = {
      ...(await store.setting('summaries') as Map? ?? const {})
          .cast<String, String>(),
    };
    for (final MapEntry(key: id, value: mark) in before.entries) {
      final at = int.parse(mark.split('\n').first);
      // One that was shown stays until the student wipes it away.
      if (at > now.millisecondsSinceEpoch && !all.any((s) => '${s.id}' == id)) {
        await alerts.cancel(int.parse(id));
      }
    }
    for (final s in all) {
      await alerts.scheduleSummary(s);
    }
    await store.setSetting('summaries', {
      for (final s in all) '${s.id}': s.mark,
    });
    return {for (final s in all) ...s.covers};
  }

  Future<void> _sync(
    List<Deadline> deadlines,
    List<Question> questions,
    List<DateTime> mails,
    Set<String> failed,
  ) async {
    final stored = await store.setting('told') as List? ?? const [];
    final told = {...stored.cast<int>()};
    final plan = planReminders(
      deadlines: deadlines,
      askedAbout: {for (final q in questions) ...q.deadlineIds},
      times: await times(),
      overrides: await overrides(),
      pending: [
        for (final p in await alerts.pending())
          if (!failed.contains(p.groupId)) p,
      ],
      shown: failed.isEmpty ? await alerts.shown() : const {},
      told: told,
      now: clock(),
    );
    // With a group missing, what was put together stays as it is.
    final covered = failed.isEmpty
        ? await _setSummaries(plan.schedule, mails)
        : const <int>{};
    for (final id in {...plan.cancel, ...covered}) {
      await alerts.cancel(id);
    }
    for (final reminder in plan.schedule) {
      if (!covered.contains(reminder.id)) await alerts.schedule(reminder);
    }
    if (plan.showNow.isNotEmpty && !await alerts.isAllowed()) {
      // To be told once the student allows notifications.
      plan.told.removeAll([for (final r in plan.showNow) r.id]);
    } else {
      for (final reminder in plan.showNow) {
        await alerts.showReminder(reminder);
      }
    }
    await store.setSetting('told', [
      ...{...plan.told, if (failed.isNotEmpty) ...told},
    ]);
    // Last, so that the reminders are set whatever becomes of the alarms.
    await _setAlarms(deadlines, failed);
  }

  /// Tells what an update changed in [group]. With [isSeen] the student is
  /// looking at the app, so it is only remembered.
  Future<void> tell({
    required Group group,
    required List<Change> changes,
    required List<Asked> questions,
    required List<Deadline> deadlines,
    required bool isSeen,
    List<Finding> found = const [],
    String Function(Finding)? summaryOf,
  }) async {
    final name = 'asked-${group.id}';
    final before = {...(await store.setting(name) as List? ?? const [])};
    await store.setSetting(name, [for (final a in questions) a.question.id]);
    if (isSeen) return;
    final now = clock();
    final byId = {for (final d in deadlines) d.id: d};
    final notices = [
      for (final c in changes) ?_ofChange(c, byId[c.deadlineId], group, now),
      for (final f in found)
        if (now.difference(f.at).inHours < 24)
          Notice(
            id: noticeId(NoticeKind.change, f.id),
            kind: NoticeKind.change,
            title: 'Important: ${titleInWords(f.title)}',
            body: [
              if (summaryOf?.call(f) case final said? when said.isNotEmpty)
                said,
              'From ${f.sender}, in ${group.name}.',
            ].join('\n'),
            payload: {'finding': f.id, 'group': group.id},
          ),
    ];
    if (notices.length > _mostNotices) {
      await alerts.showNotice(
        Notice(
          id: noticeId(NoticeKind.change, group.id),
          kind: NoticeKind.change,
          title:
              '${notices.length} ${found.isEmpty ? 'changes' : 'new things'} in ${group.name}',
          body: notices.map((n) => n.title).join('\n'),
          payload: const {},
        ),
      );
    } else {
      for (final notice in notices) {
        await alerts.showNotice(notice);
      }
    }
    final asked = [
      for (final a in questions)
        if (!before.contains(a.question.id)) a,
    ];
    if (asked.isEmpty) return;
    await alerts.showNotice(
      Notice(
        id: noticeId(NoticeKind.question, group.id),
        kind: NoticeKind.question,
        title: asked.length == 1
            ? questionInWords(asked.single, now)
            : '${asked.length} questions about ${group.name}',
        body:
            'Until you answer, you are reminded for every date it could be. '
            'Tap to answer.',
        payload: const {'open': 'questions'},
      ),
    );
  }

  Notice? _ofChange(Change c, Deadline? d, Group group, DateTime now) {
    final title = titleInWords(c.title);
    final after = c.after;
    // What was over before it was read is no news.
    if (after != null && endOf(after).isBefore(now)) return null;
    final change = d == null ? null : undoable(d);
    final sender = d?.history.lastOrNull?.sender ?? '';
    final by = sender.isEmpty ? group.name : sender;
    final before = c.before == null ? '' : dueInWords(c.before!, now);
    final (head, body) = switch (c.kind) {
      ChangeKind.added => (
        'New: $title',
        'Due ${dueSoonInWords(after!, now)}.',
      ),
      ChangeKind.earlier || ChangeKind.later => (
        '$title moved to ${dueInWords(after!, now)}',
        'It was due $before.',
      ),
      ChangeKind.restored => (
        '$title is on again',
        'Due ${dueSoonInWords(after!, now)}.',
      ),
      ChangeKind.cancelled => ('$title is cancelled', 'It was due $before.'),
      ChangeKind.removed => (
        '$title is no longer in your list',
        'It was due $before.',
      ),
    };
    return Notice(
      id: noticeId(NoticeKind.change, d?.id ?? '${group.id}|$title'),
      kind: NoticeKind.change,
      title: head,
      body: '$body From $by.',
      payload: {
        'deadline': ?d?.id,
        'group': group.id,
        if (change != null) 'undo': change.messageId,
      },
      canUndo: change != null && c.kind != ChangeKind.added,
    );
  }

  Future<void> forget() => alerts.cancelAll();
}
