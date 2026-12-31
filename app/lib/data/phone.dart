import 'dart:convert';

import 'package:flutter/services.dart';

import '../core/past.dart';
import '../core/wake.dart';

/// A message that the listener kept until this side has stored it.
typedef Heard = ({
  int seq,
  String groupId,
  String sender,
  String text,
  DateTime sentAt,
});

/// What the phone lets the app do.
class PhoneState {
  final bool canRead;

  /// Whether Android has the listener running just now.
  final bool isListening;
  final bool isBatteryFree;

  /// The maker, for the hints about its own battery settings.
  final String brand;

  /// Whether an alarm may show over the lock screen.
  final bool canFillScreen;

  /// Whether the alarm volume is above zero.
  final bool isAlarmLoud;

  const PhoneState({
    required this.canRead,
    required this.isListening,
    required this.isBatteryFree,
    this.brand = '',
    this.canFillScreen = true,
    this.isAlarmLoud = true,
  });
}

/// The settings pages of Android that the setup leads to.
enum PhonePage { access, appInfo, battery, notifications, fullScreen, sound }

/// The Android side: the messages it heard, and the phone's settings.
/// This app: [folder] is where a new version of it is loaded to.
typedef PhoneApp = ({String id, String name});

typedef AppVersion = ({int code, String name, String folder});

/// Android asks the student now, or they have to allow it first, or the file
/// is no newer version of this app.
enum InstallStep { asked, allowFirst, refused }

class Phone {
  static const _channel = MethodChannel('radar/phone');

  /// Waits for an update without a screen to end. From then on this app does
  /// the updates, for two at once would undo each other's work.
  Future<void> claim() => _channel.invokeMethod<void>('claim');

  /// Called when a message came in or the time zone changed.
  void onChanged(void Function() listener) => _on('changed', listener);

  /// Called without a screen when the app was opened and waits for the end.
  void onHurry(void Function() listener) => _on('hurry', listener);

  void _on(String method, void Function() listener) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == method) listener();
      });

  /// Ends an update without a screen.
  Future<void> finished() => _channel.invokeMethod<void>('finished');

  Future<List<Heard>> heard() async => [
    for (final row
        in await _channel.invokeListMethod<Map<Object?, Object?>>('heard') ??
            const <Map<Object?, Object?>>[])
      (
        seq: row['seq']! as int,
        groupId: row['group']! as String,
        sender: row['sender']! as String,
        text: row['text']! as String,
        sentAt: DateTime.fromMillisecondsSinceEpoch(row['sent']! as int),
      ),
  ];

  /// The messages up to [seq] are stored here now.
  Future<void> taken(int seq) => _channel.invokeMethod<void>('taken', seq);

  /// The groups to read, names by id. All others are dropped unread.
  Future<void> setGroups(Map<String, String> groups) =>
      _channel.invokeMethod<void>('setGroups', groups);

  /// The [apps] to read besides WhatsApp, and the mail accounts in them that are [off].
  Future<void> setMail({required Set<String> apps, required Set<String> off}) =>
      _channel.invokeMethod<void>('setMail', {
        'apps': [...apps],
        'off': [...off],
      });

  /// Who and what calls the student. The phone compares them itself.
  Future<void> setWakes(List<Wake> wakes) =>
      _channel.invokeMethod<void>('setWakes', jsonEncode(wakes));

  /// The apps on this phone, by name.
  Future<List<PhoneApp>> apps() async => [
    for (final a
        in await _channel.invokeListMethod<Map<Object?, Object?>>('apps') ??
            const <Map<Object?, Object?>>[])
      (id: a['id']! as String, name: a['name']! as String),
  ];

  /// The icon of an app as a PNG, or null when there is none.
  Future<Uint8List?> appIcon(String app) =>
      _channel.invokeMethod<Uint8List>('appIcon', app);

  Future<void> openApp(String app) =>
      _channel.invokeMethod<void>('openApp', app);

  /// The names of groups that had a message since access was given.
  Future<List<String>> groupNames() async =>
      await _channel.invokeListMethod<String>('groupNames') ?? const [];

  Future<PhoneState> state() async {
    final map = (await _channel.invokeMapMethod<String, Object?>('state'))!;
    return PhoneState(
      canRead: map['canRead']! as bool,
      isListening: map['isListening']! as bool,
      isBatteryFree: map['isBatteryFree']! as bool,
      brand: map['brand']! as String,
      canFillScreen: map['canFillScreen']! as bool,
      isAlarmLoud: map['isAlarmLoud']! as bool,
    );
  }

  /// Asks Android to start the listener again.
  Future<void> restartListener() => _channel.invokeMethod<void>('restart');

  Future<void> open(PhonePage page) =>
      _channel.invokeMethod<void>('open', page.name);

  /// Gives the widget on the home screen what is due next, as JSON.
  Future<void> showNext(String json) =>
      _channel.invokeMethod<void>('showNext', json);

  /// The deadline whose line in the widget opened the app, once.
  Future<String?> wanted() => _channel.invokeMethod<String>('wanted');

  /// Whether the notifications of all apps are kept, and for how long.
  Future<PastChoice> pastChoice() async {
    final map = (await _channel.invokeMapMethod<String, Object?>(
      'historyState',
    ))!;
    final first = map['first'] as int?;
    return (
      isOn: map['on']! as bool,
      days: map['days']! as int,
      off: {...(map['off']! as List).cast<String>()},
      first: first == null ? null : DateTime.fromMillisecondsSinceEpoch(first),
    );
  }

  /// Turning it off deletes what was kept.
  Future<void> setPastChoice({
    required bool isOn,
    required int days,
    required Set<String> off,
  }) => _channel.invokeMethod<void>('setHistory', {
    'on': isOn,
    'days': days,
    'off': [...off],
  });

  /// What came from [from] up to [to], the newest first.
  Future<List<Past>> past(DateTime from, DateTime to) => _past('past', {
    'from': from.millisecondsSinceEpoch,
    'to': to.millisecondsSinceEpoch,
  });

  Future<List<Past>> findPast(String words) => _past('findPast', words);

  Future<List<Past>> _past(String method, Object argument) async => [
    for (final row
        in await _channel.invokeListMethod<Map<Object?, Object?>>(
              method,
              argument,
            ) ??
            const <Map<Object?, Object?>>[])
      Past.fromMap(row),
  ];

  Future<void> deletePast(List<int> ids) =>
      _channel.invokeMethod<void>('deletePast', ids);

  /// Deletes what the listener kept.
  Future<void> forget() => _channel.invokeMethod<void>('forget');

  Future<AppVersion> version() async {
    final v = (await _channel.invokeMapMethod<String, Object?>('version'))!;
    return (
      code: v['code']! as int,
      name: v['name']! as String,
      folder: v['folder']! as String,
    );
  }

  /// Has Android install the app file at [path].
  Future<InstallStep> install(String path) async => InstallStep.values.byName(
    (await _channel.invokeMethod<String>('install', path))!,
  );

  /// Opens the share sheet with [text]. False when no app takes it.
  Future<bool> shareText(String text) async =>
      await _channel.invokeMethod<bool>('shareText', text) ?? false;

  /// Hands a calendar file to another app: with the share sheet, or to a
  /// calendar app. False when no app on the phone takes it.
  Future<bool> sendCalendar(String ics, {required bool toCalendarApp}) async =>
      await _channel.invokeMethod<bool>('sendCalendar', {
        'ics': ics,
        'open': toCalendarApp,
      }) ??
      false;
}
