import 'package:deadline_radar/core/notices.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:deadline_radar/core/reminders.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:deadline_radar/data/radar_store.dart';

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
  Set<String> apps = {}, off = {};
  List<String> installed = ['com.google.android.gm'];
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
    this.apps = apps;
    this.off = off;
  }

  @override
  Future<List<String>> mailApps() async => installed;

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
    apps = {};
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
