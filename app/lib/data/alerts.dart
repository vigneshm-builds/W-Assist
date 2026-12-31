/// The notifications of this app: reminders, changes in the group, questions.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/alarms.dart';
import '../core/notices.dart';
import '../core/reminders.dart';

const doneAction = 'done';
const laterAction = 'later';
const undoAction = 'undo';

/// What the student tapped: a notification, or one of its buttons.
class Tapped {
  final int? id;
  final String? action;
  final Map<String, Object?> payload;

  /// The reminder it belongs to, if it is one.
  Pending? get reminder => Pending.read(id ?? 0, jsonEncode(payload));

  const Tapped({required this.id, required this.action, required this.payload});

  static Map<String, Object?> payloadOf(String json) =>
      (jsonDecode(json) as Map).cast<String, Object?>();

  /// Null when the notification says nothing about where to go.
  static Tapped? read(NotificationResponse? response) {
    final payload = response?.payload;
    if (payload == null) return null;
    try {
      return Tapped(
        id: response!.id,
        action: response.actionId,
        payload: payloadOf(payload),
      );
    } catch (_) {
      return null;
    }
  }
}

/// What was tapped, kept until the app can go there.
class Taps {
  final _waiting = <Tapped>[];
  void Function()? _listener;

  void add(Tapped tapped) {
    _waiting.add(tapped);
    _listener?.call();
  }

  void listen(void Function() listener) => _listener = listener;

  Tapped? take() => _waiting.isEmpty ? null : _waiting.removeAt(0);
}

abstract class Alerts {
  Future<List<Pending>> pending();

  /// The ids of the reminders in the status bar.
  Future<Set<int>> shown();
  Future<void> schedule(Reminder reminder);
  Future<void> scheduleSummary(Summary summary);
  Future<void> showReminder(Reminder reminder);
  Future<void> showNotice(Notice notice);
  Future<void> cancel(int id);
  Future<void> cancelAll();

  /// The [alarms] still to come. An alarm that was put off goes on only when
  /// its deadline is one of the [kept], or in a group in [unknown].
  Future<void> setAlarms(
    List<AlarmCall> alarms, {
    required Set<String> kept,
    required Set<String> unknown,
  });

  /// Rings at once, to see how it is.
  Future<void> tryAlarm(AlarmCall alarm);

  /// The deadline is done, told where only a part of the app runs.
  Future<void> dropAlarm(String deadlineId);
  Future<bool> isAllowed();

  /// Asks for the permission. False when the student said no.
  Future<bool> ask();

  /// The notification that opened the app, if one did.
  Future<Tapped?> openedBy();
}

class PhoneAlerts implements Alerts {
  final _plugin = FlutterLocalNotificationsPlugin();

  /// [onBackground] must be a top-level function: it runs without the app.
  static Future<PhoneAlerts> open({
    required DidReceiveBackgroundNotificationResponseCallback onBackground,
    void Function(Tapped tapped)? onTap,
  }) async {
    final alerts = PhoneAlerts();
    await alerts._plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notice'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final tapped = Tapped.read(response);
        if (tapped != null) onTap?.call(tapped);
      },
      onDidReceiveBackgroundNotificationResponse: onBackground,
    );
    return alerts;
  }

  AndroidFlutterLocalNotificationsPlugin get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()!;

  static const _reminders = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Before something is due',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(''),
      actions: [
        AndroidNotificationAction(doneAction, 'Done'),
        AndroidNotificationAction(laterAction, 'Remind me in 1 hour'),
      ],
    ),
  );

  static const _summary = NotificationDetails(
    android: AndroidNotificationDetails(
      'summary',
      'Evening summary',
      channelDescription: 'What is due tomorrow, in one',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(''),
    ),
  );

  static NotificationDetails _notice(Notice notice) => NotificationDetails(
    android: AndroidNotificationDetails(
      notice.kind.name,
      switch (notice.kind) {
        NoticeKind.question => 'Questions',
        NoticeKind.health => 'Reading has stopped',
        NoticeKind.update => 'New versions of the app',
        _ => 'Changes in the group',
      },
      styleInformation: const BigTextStyleInformation(''),
      actions: [
        if (notice.canUndo)
          const AndroidNotificationAction(
            undoAction,
            'Undo',
            showsUserInterface: true,
          ),
        if (notice.kind == NoticeKind.update) ...const [
          AndroidNotificationAction(
            'update',
            'Update',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(laterAction, 'Later'),
        ],
      ],
    ),
  );

  @override
  Future<List<Pending>> pending() async {
    final all = <Pending>[];
    _mode = null;
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id >> 28 == NoticeKind.summary.index) continue;
      final read = Pending.read(p.id, p.payload);
      read == null ? await cancel(p.id) : all.add(read);
    }
    return all;
  }

  @override
  Future<Set<int>> shown() async => {
    for (final n in await _plugin.getActiveNotifications())
      if (n.id case final id? when id >> 28 == NoticeKind.reminder.index) id,
  };

  @override
  Future<void> schedule(Reminder r) async => _plugin.zonedSchedule(
    id: r.id,
    title: r.title,
    body: r.body,
    payload: r.payload,
    // The moment is what counts, so the zone it is told in does not matter.
    scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
    notificationDetails: _reminders,
    androidScheduleMode: await _exact(),
  );

  @override
  Future<void> scheduleSummary(Summary s) async => _plugin.zonedSchedule(
    id: s.id,
    title: s.title,
    body: s.body,
    payload: jsonEncode({'open': 'home'}),
    scheduledDate: tz.TZDateTime.from(s.at, tz.UTC),
    notificationDetails: _summary,
    androidScheduleMode: await _exact(),
  );

  Future<AndroidScheduleMode>? _mode;

  /// At the minute, unless the phone does not let this app.
  Future<AndroidScheduleMode> _exact() =>
      _mode ??= _android.canScheduleExactNotifications().then(
        (can) => can ?? false
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );

  @override
  Future<void> showReminder(Reminder r) => _plugin.show(
    id: r.id,
    title: r.title,
    body: r.body,
    payload: r.payload,
    notificationDetails: _reminders,
  );

  @override
  Future<void> showNotice(Notice n) => _plugin.show(
    id: n.id,
    title: n.title,
    body: n.body,
    payload: jsonEncode(n.payload),
    notificationDetails: _notice(n),
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  static const _phone = MethodChannel('radar/phone');

  @override
  Future<void> setAlarms(
    List<AlarmCall> alarms, {
    required Set<String> kept,
    required Set<String> unknown,
  }) => _phone.invokeMethod<void>('setAlarms', {
    'alarms': jsonEncode(alarms),
    'kept': [...kept],
    'unknown': [...unknown],
  });

  @override
  Future<void> tryAlarm(AlarmCall alarm) => _phone.invokeMethod<void>(
    'tryAlarm',
    jsonEncode([
      {...alarm.toJson(), 'round': 0},
    ]),
  );

  /// Alarms.kt looks into this file before it rings.
  @override
  Future<void> dropAlarm(String deadlineId) async =>
      File('${await getDatabasesPath()}/done-alarms')
          .writeAsString('$deadlineId\n', mode: FileMode.append, flush: true);

  @override
  Future<bool> isAllowed() async =>
      await _android.areNotificationsEnabled() ?? false;

  @override
  Future<bool> ask() async =>
      await _android.requestNotificationsPermission() ?? false;

  @override
  Future<Tapped?> openedBy() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return Tapped.read(details.notificationResponse);
  }
}
