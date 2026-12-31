/// When to remind for what, worked out without touching the phone.
library;

import 'dart:convert';

import 'package:deadline_engine/deadline_engine.dart';

import '../data/edit_codec.dart';
import 'home_list.dart';
import 'wording.dart';

/// [week] and [days] are for what takes long to prepare, see [isBig]. [soon] is
/// for a deadline that was read when its other reminders were over, [snooze]
/// for "Remind me in 1 hour".
enum ReminderKind { week, days, evening, hours, morning, soon, snooze }

/// Whether an evening is too short to get ready for [d].
bool isBig(Deadline d) => const {
  TaskKind.exam,
  TaskKind.retest,
  TaskKind.project,
  TaskKind.viva,
  TaskKind.practical,
  TaskKind.presentation,
  TaskKind.seminar,
}.contains(d.topic.kind);

/// The times the student chose. Null turns a reminder off.
class ReminderTimes {
  /// Minutes after midnight, the day before.
  final int? evening;

  /// Before a deadline that has a time.
  final int? hoursBefore;

  /// Minutes after midnight, on the day of a deadline without a time.
  final int? morning;

  /// Whether an evening tells everything at once.
  final bool isOneSummary;

  /// Whether what takes long to prepare is told a week and three days before.
  final bool isEarly;

  static const _usualEvening = 19 * 60;

  const ReminderTimes({
    this.evening = _usualEvening,
    this.hoursBefore = 3,
    this.morning = 8 * 60,
    this.isOneSummary = true,
    this.isEarly = true,
  });

  factory ReminderTimes.fromJson(Map<String, Object?> json) => ReminderTimes(
    evening: json['evening'] as int?,
    hoursBefore: json['hours'] as int?,
    morning: json['morning'] as int?,
    isOneSummary: json['summary'] as bool? ?? true,
    isEarly: json['early'] as bool? ?? true,
  );

  Map<String, Object?> toJson() => {
    'evening': evening,
    'hours': hoursBefore,
    'morning': morning,
    'summary': isOneSummary,
    'early': isEarly,
  };

  /// The kinds that [d] gets when it is due at [due].
  Set<ReminderKind> kindsFor(Deadline d, DueDate due) => {
    if (isEarly &&
        isBig(d) &&
        !d.flags.contains(DeadlineFlag.postponedNoDate)) ...[
      ReminderKind.week,
      ReminderKind.days,
    ],
    if (evening != null) ReminderKind.evening,
    if (due.minuteOfDay != null && hoursBefore != null) ReminderKind.hours,
    if (due.minuteOfDay == null && morning != null) ReminderKind.morning,
  };

  /// The time of day for [ReminderKind.week] and [ReminderKind.days].
  int get early => evening ?? _usualEvening;
}

/// The student chose other reminders for one deadline than for the rest.
typedef Overrides = Map<String, Set<ReminderKind>>;

/// What is turned off for [d], whose id an older message can have changed.
Set<ReminderKind> offFor(Deadline d, Overrides overrides) {
  final own = overrides[d.id];
  if (own != null) return own;
  for (final MapEntry(:key, :value) in overrides.entries) {
    if (d.messageIds.any(key.startsWith)) return value;
  }
  return const {};
}

class Reminder {
  final int id;
  final String deadlineId;
  final String groupId;
  final ReminderKind kind;
  final DueDate due;
  final DateTime at;
  final String title;
  final String body;

  const Reminder({
    required this.id,
    required this.deadlineId,
    required this.groupId,
    required this.kind,
    required this.due,
    required this.at,
    required this.title,
    required this.body,
  });

  String get payload => jsonEncode({
    'deadline': deadlineId,
    'group': groupId,
    'kind': kind.name,
    'due': dueToJson(due),
    'at': at.millisecondsSinceEpoch,
    'title': title,
    'body': body,
  });

  @override
  String toString() => 'Reminder(${kind.name}, $title, $at)';
}

/// A reminder that the phone holds and has not shown.
class Pending {
  final int id;
  final String title;
  final String body;
  final String deadlineId;
  final String groupId;
  final ReminderKind kind;
  final DueDate due;
  final DateTime at;

  const Pending({
    required this.id,
    required this.title,
    required this.body,
    required this.deadlineId,
    required this.groupId,
    required this.kind,
    required this.due,
    required this.at,
  });

  /// Null for what is not a reminder of this app version.
  static Pending? read(int id, String? payload) {
    try {
      final json = (jsonDecode(payload!) as Map).cast<String, Object?>();
      return Pending(
        id: id,
        title: json['title']! as String,
        body: json['body']! as String,
        deadlineId: json['deadline']! as String,
        groupId: json['group']! as String,
        kind: ReminderKind.values.byName(json['kind']! as String),
        due: dueFromJson((json['due']! as Map).cast<String, Object?>()),
        at: DateTime.fromMillisecondsSinceEpoch(json['at']! as int),
      );
    } catch (_) {
      return null;
    }
  }

  Reminder toReminder({ReminderKind? kind, DateTime? at}) => Reminder(
    id: reminderId(deadlineId, due, kind ?? this.kind),
    deadlineId: deadlineId,
    groupId: groupId,
    kind: kind ?? this.kind,
    due: due,
    at: at ?? this.at,
    title: title,
    body: body,
  );
}

/// The kinds of notification, kept apart in the top bits of the id.
enum NoticeKind { reminder, change, question, health, summary, update }

/// The same number for the same [parts] each time, also after a restart.
int noticeId(NoticeKind kind, String parts) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(parts)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return kind.index << 28 | hash & 0x0fffffff;
}

int reminderId(String deadlineId, DueDate due, ReminderKind kind) => noticeId(
  NoticeKind.reminder,
  '$deadlineId|${jsonEncode(dueToJson(due))}|${kind.name}',
);

DateTime _onDay(DateTime day, int days, int minute) =>
    DateTime(day.year, day.month, day.day + days, 0, minute);

/// The moment [due] is over. Without a time that is the end of its day.
DateTime endOf(DueDate due) => _onDay(due.day, 0, due.minuteOfDay ?? 24 * 60);

DateTime? _timeOf(ReminderKind kind, DueDate due, ReminderTimes times) =>
    switch (kind) {
      ReminderKind.week => _onDay(due.day, -7, times.early),
      ReminderKind.days => _onDay(due.day, -3, times.early),
      ReminderKind.evening => _onDay(due.day, -1, times.evening!),
      ReminderKind.hours => _onDay(
        due.day,
        0,
        due.minuteOfDay! - times.hoursBefore! * 60,
      ),
      ReminderKind.morning => _onDay(due.day, 0, times.morning!),
      ReminderKind.soon || ReminderKind.snooze => null,
    };

/// Every reminder of [d], also those whose time is over. [isAsked] says that a
/// question about it is open: then even a cancelled one may still be due.
List<Reminder> remindersFor(
  Deadline d,
  ReminderTimes times, {
  required bool isAsked,
  Set<ReminderKind> off = const {},
}) {
  if (d.ticked || d.status == DeadlineStatus.dismissed) return const [];
  final isCancelled = d.status == DeadlineStatus.cancelled;
  if (isCancelled && !isAsked) return const [];
  return [
    for (final due in d.reminderDates)
      for (final kind in times.kindsFor(d, due).difference(off))
        _reminder(d, due, kind, _timeOf(kind, due, times)!),
  ]..sort((a, b) => a.at.compareTo(b.at));
}

Reminder _reminder(Deadline d, DueDate due, ReminderKind kind, DateTime at) {
  final doubt = d.status == DeadlineStatus.cancelled
      ? ' It may be cancelled: open the app to answer.'
      : d.flags.contains(DeadlineFlag.postponedNoDate)
      ? ' It was postponed, without a new date yet.'
      : d.reminderDates.length > 1
      ? ' The date is not certain: open the app to answer.'
      : '';
  return Reminder(
    id: reminderId(d.id, due, kind),
    deadlineId: d.id,
    groupId: d.groupId,
    kind: kind,
    due: due,
    at: at,
    title: titleInWords(d.title),
    body: 'Due ${dueSoonInWords(due, at)}.$doubt',
  );
}

/// "tomorrow, Fri 8 Jan, 5 pm" as read at [now].
String dueSoonInWords(DueDate due, DateTime now) {
  final day = switch (daysBetween(now, due.day)) {
    0 => 'today, ',
    1 => 'tomorrow, ',
    _ => '',
  };
  return '$day${dueInWords(due, now)}';
}

/// What to change on the phone.
class ReminderPlan {
  final List<Reminder> schedule;
  final List<Reminder> showNow;
  final Set<int> cancel;

  /// The reminders that were set or shown, to be kept until the next plan.
  final Set<int> told;

  const ReminderPlan({
    required this.schedule,
    required this.showNow,
    required this.cancel,
    required this.told,
  });
}

/// How far ahead reminders are set, and how many at most: Samsung phones stop
/// an app at 500 alarms.
const reminderDays = 14;
const _most = 150;

/// Android may deliver a reminder this much late.
const _late = Duration(minutes: 90);

/// Compares what the [deadlines] need with what is [pending] on the phone and
/// [shown] in its status bar.
ReminderPlan planReminders({
  required List<Deadline> deadlines,
  required Set<String> askedAbout,
  required ReminderTimes times,
  required Overrides overrides,
  required List<Pending> pending,
  required Set<int> shown,
  required Set<int> told,
  required DateTime now,
}) {
  final schedule = <Reminder>[];
  final showNow = <Reminder>[];
  final cancel = <int>{};
  final valid = <int>{};
  final horizon = now.add(const Duration(days: reminderDays));
  final held = {for (final p in pending) p.id: p};

  for (final d in deadlines) {
    final all = remindersFor(
      d,
      times,
      isAsked: askedAbout.contains(d.id),
      off: offFor(d, overrides),
    );
    for (final due in {for (final r in all) r.due}) {
      if (isPast(due, now)) {
        // What is in the status bar stays until the student wipes it away.
        valid.addAll([
          for (final kind in ReminderKind.values) reminderId(d.id, due, kind),
        ]);
        continue;
      }
      final own = [
        for (final r in all)
          if (r.due == due) r,
      ];
      final ahead = own.where((r) => r.at.isAfter(now)).toList();
      final soon = reminderId(d.id, due, ReminderKind.soon);
      final snooze = reminderId(d.id, due, ReminderKind.snooze);
      final ids = {for (final r in own) r.id, soon, snooze};
      valid.addAll(ids);
      schedule.addAll(ahead.where((r) => r.at.isBefore(horizon)));

      // Still on its way, or lost when Android stopped the app.
      Pending? lost;
      for (final id in ids) {
        final waiting = held[id];
        if (waiting == null || ahead.any((r) => r.id == id)) continue;
        if (waiting.at.add(_late).isBefore(now)) lost = waiting;
      }
      final isNews =
          ahead.isEmpty &&
          !ids.any(told.contains) &&
          !ids.any(held.containsKey);
      if (lost != null || isNews) {
        if (lost != null) cancel.add(lost.id);
        final last = own.last;
        showNow.add(
          Reminder(
            id: soon,
            deadlineId: d.id,
            groupId: d.groupId,
            kind: ReminderKind.soon,
            due: due,
            at: now,
            title: last.title,
            body: _reminder(d, due, last.kind, now).body,
          ),
        );
      }
    }
  }
  schedule.sort((a, b) => a.at.compareTo(b.at));
  if (schedule.length > _most) schedule.removeRange(_most, schedule.length);
  cancel
    ..addAll([
      for (final p in pending)
        if (!valid.contains(p.id) ||
            // Asked for by the student, even when it is over by then.
            p.kind != ReminderKind.snooze && isPast(p.due, now))
          p.id,
    ])
    ..addAll(shown.where((id) => !valid.contains(id)));
  return ReminderPlan(
    schedule: schedule,
    showNow: showNow,
    cancel: cancel,
    told: {
      ...told.intersection(valid),
      for (final r in schedule) r.id,
      for (final r in showNow) r.id,
    },
  );
}

/// One evening in one notification.
class Summary {
  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// The reminders it stands for.
  final Set<int> covers;

  const Summary({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    this.covers = const {},
  });

  /// Tells whether it has to be set again.
  String get mark => '${at.millisecondsSinceEpoch}\n$title\n$body';
}

/// Puts the evening reminders of [schedule] together, and on the next evening
/// also the mails to check that came in the day before it, at [mails]. A single
/// reminder stays by itself: it has buttons.
List<Summary> summariesFor(
  List<Reminder> schedule,
  List<DateTime> mails,
  ReminderTimes times,
  DateTime now,
) {
  final evening = times.evening;
  if (evening == null || !times.isOneSummary) return const [];
  final today = _onDay(now, 0, evening);
  final next = today.isAfter(now) ? today : _onDay(now, 1, evening);
  final dayBefore = _onDay(next, -1, evening);
  final toCheck = mails.where((at) => at.isAfter(dayBefore)).length;
  final byTime = <DateTime, List<Reminder>>{next: []};
  for (final r in schedule) {
    if (r.kind == ReminderKind.evening) (byTime[r.at] ??= []).add(r);
  }
  return [
    for (final MapEntry(key: at, value: due) in byTime.entries)
      if (at == next ? toCheck : 0 case final mails
          when due.length > 1 || mails > 0)
        Summary(
          id: noticeId(NoticeKind.summary, dayKey(at)),
          at: at,
          title: [
            if (due.isNotEmpty) '${due.length} due tomorrow',
            if (mails > 0) '${count(mails, 'mail')} to check',
          ].join(', '),
          body: due.isEmpty
              ? 'The app is not sure whether they matter.'
              : [for (final r in due) '${r.title}: ${r.body}'].join('\n'),
          covers: {for (final r in due) r.id},
        ),
  ];
}

String dayKey(DateTime at) => '${at.year}-${at.month}-${at.day}';
