import 'package:deadline_radar/core/alarms.dart';
import 'package:deadline_radar/core/wake.dart';
import 'package:deadline_radar/core/notices.dart';
import 'package:deadline_radar/core/past.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:deadline_radar/core/reminders.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:deadline_radar/data/radar_store.dart';
import 'package:flutter/services.dart';

import 'helpers.dart';

/// The notifications of a phone, in memory.
class FakeAlerts implements Alerts {
  final waiting = <int, Reminder>{};
  final inBar = <int, Reminder>{};
  final notices = <Notice>[];
  final summaries = <int, Summary>{};
  bool allowed = true;

  /// The phone shows what is due by [now].
  void passTime(DateTime now) {
    for (final r in [...waiting.values]) {
      if (r.at.isAfter(now)) continue;
      waiting.remove(r.id);
      inBar[r.id] = r;
    }
  }

  @override
  Future<List<Pending>> pending() async => [
    for (final r in waiting.values) Pending.read(r.id, r.payload)!,
  ];

  @override
  Future<Set<int>> shown() async => inBar.keys.toSet();

  @override
  Future<void> schedule(Reminder r) async => waiting[r.id] = r;

  @override
  Future<void> scheduleSummary(Summary s) async => summaries[s.id] = s;

  @override
  Future<void> showReminder(Reminder r) async => inBar[r.id] = r;

  @override
  Future<void> showNotice(Notice n) async => notices.add(n);

  @override
  Future<void> cancel(int id) async {
    summaries.remove(id);
    waiting.remove(id);
    inBar.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    summaries.clear();
    waiting.clear();
    inBar.clear();
  }

  List<AlarmCall> alarms = [];
  Set<String> kept = {}, unknown = {};
  final tried = <AlarmCall>[];
  final dropped = <String>[];

  @override
  Future<void> setAlarms(
    List<AlarmCall> alarms, {
    required Set<String> kept,
    required Set<String> unknown,
  }) async {
    this.alarms = alarms;
    this.kept = kept;
    this.unknown = unknown;
  }

  @override
  Future<void> tryAlarm(AlarmCall alarm) async => tried.add(alarm);

  @override
  Future<void> dropAlarm(String deadlineId) async => dropped.add(deadlineId);

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> ask() async => allowed = true;

  @override
  Future<Tapped?> openedBy() async => null;
}

/// The Android side, in memory.
class FakePhone extends Phone {
  final inbox = <Heard>[];
  Map<String, String> groups = {};
  Set<String> read = {}, off = {};
  List<PhoneApp> installed = [
    (id: 'com.whatsapp', name: 'WhatsApp'),
    (id: 'com.google.android.gm', name: 'Gmail'),
    (id: 'com.instagram.android', name: 'Instagram'),
    (id: 'com.google.android.apps.classroom', name: 'Classroom'),
  ];
  List<String> seen = [];
  PhoneState now = const PhoneState(
    canRead: true,
    isListening: true,
    isBatteryFree: true,
  );
  final opened = <PhonePage>[];
  final sent = <String>[];
  int restarts = 0;
  var _seq = 0;

  void hear(
    String text,
    DateTime at, {
    String by = 'Priya',
    String group = 'cse',
  }) => inbox.add((
    seq: ++_seq,
    groupId: group,
    sender: by,
    text: text,
    sentAt: at,
  ));

  @override
  void onChanged(void Function() listener) {}

  @override
  Future<List<Heard>> heard() async => [...inbox];

  @override
  Future<void> taken(int seq) async => inbox.removeWhere((h) => h.seq <= seq);

  @override
  Future<void> setGroups(Map<String, String> groups) async =>
      this.groups = groups;

  @override
  Future<void> setMail({
    required Set<String> apps,
    required Set<String> off,
  }) async {
    read = apps;
    this.off = off;
  }

  PastChoice history = PastBook.nothing;
  final kept = <Past>[];

  /// A notification that went into the history.
  void keep(
    String text,
    DateTime at, {
    String app = 'com.whatsapp',
    String appName = 'WhatsApp',
    String title = 'CSE-B',
    PastState state = PastState.swept,
  }) => kept.add(
    Past(
      id: kept.length + 1,
      tag: '$app $title',
      app: app,
      appName: appName,
      title: title,
      text: text,
      at: at,
      state: state,
    ),
  );

  List<Past> _newest(bool Function(Past) isMeant) =>
      kept.where(isMeant).toList()..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<PastChoice> pastChoice() async => history;

  @override
  Future<void> setPastChoice({
    required bool isOn,
    required int days,
    required Set<String> off,
  }) async {
    history = (isOn: isOn, days: days, off: off, first: history.first);
    if (!isOn) kept.clear();
  }

  @override
  Future<List<Past>> past(DateTime from, DateTime to) async =>
      _newest((p) => !p.at.isBefore(from) && p.at.isBefore(to));

  @override
  Future<List<Past>> findPast(String words) async => _newest(
    (p) => '${p.title} ${p.text}'.toLowerCase().contains(words.toLowerCase()),
  );

  @override
  Future<void> deletePast(List<int> ids) async =>
      kept.removeWhere((p) => ids.contains(p.id));

  List<Wake> wakes = [];

  @override
  Future<void> setWakes(List<Wake> wakes) async => this.wakes = wakes;

  @override
  Future<List<PhoneApp>> apps() async => installed;

  @override
  Future<Uint8List?> appIcon(String app) async => icons[app];

  final icons = <String, Uint8List>{};

  @override
  Future<void> openApp(String app) async => started.add(app);

  final started = <String>[];

  @override
  Future<List<String>> groupNames() async => seen;

  @override
  Future<PhoneState> state() async => now;

  @override
  Future<void> restartListener() async => restarts++;

  @override
  Future<void> open(PhonePage page) async => opened.add(page);

  String? next, tapped;

  AppVersion own = (code: 2, name: '0.2.0', folder: 'none');
  final given = <String>[];
  InstallStep step = InstallStep.asked;

  @override
  Future<AppVersion> version() async => own;

  @override
  Future<InstallStep> install(String path) async {
    given.add(path);
    return step;
  }

  @override
  Future<void> showNext(String json) async => next = json;

  @override
  Future<String?> wanted() async {
    final id = tapped;
    tapped = null;
    return id;
  }

  @override
  Future<void> forget() async {
    inbox.clear();
    groups = {};
    read = {};
    off = {};
  }

  @override
  Future<bool> shareText(String text) async {
    sent.add(text);
    return true;
  }

  @override
  Future<bool> sendCalendar(String ics, {required bool toCalendarApp}) async {
    sent.add(ics);
    return !toCalendarApp;
  }
}

/// A radar on a phone whose clock is [now].
class Rig {
  DateTime now;
  bool isVisible = false;
  final RadarStore store;
  final phone = FakePhone();
  final alerts = FakeAlerts();
  late Radar radar = open();

  Rig._(this.store, this.now);

  static Future<Rig> start(DateTime now) async => Rig._(await openStore(), now);

  /// The app started again, with what is stored.
  /// With the group [broken] every update of it fails.
  Radar open({String? broken}) => radar = Radar(
    store: store,
    service: serviceFor(store, broken: broken, clock: () => now),
    clock: () => now,
    run: runNow,
    phone: phone,
    notices: Notices(store: store, alerts: alerts, clock: () => now),
    isVisible: () => isVisible,
    patience: Duration.zero,
  );

  Future<void> load() async {
    await radar.load();
    await radar.synced;
  }

  Future<void> refresh() async {
    await radar.refresh();
    await radar.synced;
  }

  /// The times that are set, in order.
  List<DateTime> get times =>
      [for (final r in alerts.waiting.values) r.at]..sort();
}
