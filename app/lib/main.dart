import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'core/buttons.dart';
import 'core/notices.dart';
import 'core/radar.dart';
import 'core/update_service.dart';
import 'core/updates.dart';
import 'data/alerts.dart';
import 'data/chat_files.dart';
import 'data/phone.dart';
import 'data/radar_store.dart';
import 'data/releases.dart';

Future<String> _storePath() async => join(await getDatabasesPath(), 'radar.db');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Starting());
  try {
    await _start();
  } catch (_) {
    runApp(const Starting(hasFailed: true));
    rethrow;
  }
}

Future<void> _start() async {
  final phone = Phone();
  await phone.claim();
  final taps = Taps();
  final radar = await _openRadar(phone, onTap: taps.add, isVisible: _isVisible);
  await radar.readStyle();
  final opened = await radar.notices!.alerts.openedBy();
  if (opened != null) taps.add(opened);
  runApp(
    RadarApp(
      radar: radar,
      files: ChatFiles(),
      taps: taps,
      updates: Updates(store: radar.store, phone: phone),
    ),
  );
}

bool _isVisible() => switch (WidgetsBinding.instance.lifecycleState) {
  AppLifecycleState.paused ||
  AppLifecycleState.hidden ||
  AppLifecycleState.detached => false,
  _ => true,
};

Future<Radar> _openRadar(
  Phone phone, {
  required bool Function() isVisible,
  void Function(Tapped)? onTap,
}) async {
  final store = await RadarStore.open(databaseFactory, await _storePath());
  final lexicon = await rootBundle.loadString(
    'packages/deadline_engine/lexicon.json',
  );
  return Radar(
    store: store,
    service: UpdateService(store: store, lexicon: lexicon),
    phone: phone,
    notices: Notices(
      store: store,
      alerts: await PhoneAlerts.open(
        onBackground: onReminderButton,
        onTap: onTap,
      ),
    ),
    isVisible: isVisible,
  );
}

/// Started by the Android side when a message came in and the app is closed.
@pragma('vm:entry-point')
Future<void> updateInBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  final phone = Phone();
  try {
    final radar = await _openRadar(phone, isVisible: () => false);
    final hurried = Completer<void>();
    phone.onHurry(() {
      radar.hurry();
      if (!hurried.isCompleted) hurried.complete();
    });
    await radar.load();
    await radar.synced;
    await radar.warnIfStopped();
    await Updates(
      store: radar.store,
      phone: phone,
      releases: Releases(patience: const Duration(seconds: 8)),
    ).lookAndTell(radar.notices!.alerts, until: hurried.future);
    await radar.store.close();
  } finally {
    // What failed stays in the inbox or the queue for the next time.
    await phone.finished();
  }
}

/// A button of a reminder was pressed. The app may be open or closed.
@pragma('vm:entry-point')
Future<void> onReminderButton(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final tapped = Tapped.read(response);
  if (tapped == null) return;
  final store = await RadarStore.open(
    databaseFactory,
    await _storePath(),
    isShared: false,
  );
  try {
    await pressButton(
      tapped,
      store: store,
      alerts: PhoneAlerts(),
      now: DateTime.now(),
    );
  } finally {
    await store.close();
  }
}
