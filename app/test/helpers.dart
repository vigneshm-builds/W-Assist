import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/notices.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:deadline_radar/core/update_service.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:deadline_radar/data/radar_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final lexiconJson = File('../packages/deadline_engine/lib/lexicon.json')
    .readAsStringSync();

const classGroup = Group(id: 'cse', name: 'CSE-B');

/// A time in January 2027. The 4th is a Monday.
DateTime at(int day, [int hour = 9, int minute = 0]) =>
    DateTime(2027, 1, day, hour, minute);

DueDate jan(int day, [int? hour]) => DueDate(
  day: DateTime(2027, 1, day),
  minuteOfDay: hour == null ? null : hour * 60,
);

ChatMessage say(
  String text,
  DateTime sentAt, {
  String by = 'Arun',
  MessageSource source = MessageSource.export,
}) => ChatMessage(
  id: messageId(classGroup.id, sentAt, text),
  groupId: classGroup.id,
  sender: by,
  text: text,
  sentAt: sentAt,
  source: source,
  edited: false,
  deleted: false,
);

/// A store in memory with the class group and three subjects.
Future<RadarStore> openStore([String path = inMemoryDatabasePath]) async {
  sqfliteFfiInit();
  final store = await RadarStore.open(databaseFactoryFfiNoIsolate, path);
  await store.addGroup(classGroup);
  await store.setSubjects(const [
    Subject(name: 'DBMS', aliases: ['database']),
    Subject(name: 'OS', aliases: []),
    Subject(name: 'Maths', aliases: []),
  ]);
  return store;
}

UpdateService serviceFor(
  RadarStore store, {
  String? broken,
  DateTime Function() clock = DateTime.now,
}) => UpdateService(
  store: store,
  lexicon: lexiconJson,
  clock: clock,
  replayer: (input) async => input.messages.any((m) => m.groupId == broken)
      ? throw StateError('broken')
      : replayNow(input),
);

Future<Radar> openRadar(
  DateTime Function() clock, {
  Phone? phone,
  Alerts? alerts,
}) async {
  final store = await openStore();
  return Radar(
    store: store,
    service: serviceFor(store),
    clock: clock,
    run: runNow,
    phone: phone,
    notices: alerts == null
        ? null
        : Notices(store: store, alerts: alerts, clock: clock),
    patience: Duration.zero,
  );
}

Future<T> runNow<T>(T Function() work) async => work();
