import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:deadline_radar/core/reminders.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:deadline_radar/data/radar_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';
import 'helpers.dart';

void main() {
  late Rig rig;

  setUp(() async {
    rig = await Rig.start(at(4, 10));
    addTearDown(rig.store.close);
  });

  test('from the inbox to the list, and nothing twice', () async {
    rig.phone.hear('DBMS assignment due 8 Jan', at(4, 9));
    await rig.load();
    expect(rig.radar.deadlines.single.title, 'DBMS assignment');
    expect(rig.phone.inbox, isEmpty);
    expect(rig.phone.groups, {'cse': 'CSE-B'});
    // The answer that it was stored got lost, so it comes again.
    rig.phone.hear('DBMS assignment due 8 Jan', at(4, 9));
    await rig.refresh();
    expect(await rig.store.messages('cse'), hasLength(1));
  });

  test('a change names the sender and both dates, with an undo', () async {
    rig.phone.hear('DBMS assignment due 8 Jan', at(4, 9));
    await rig.load();
    expect(rig.alerts.notices.single.title, 'New: DBMS assignment');
    expect(rig.alerts.notices.single.canUndo, isFalse);
    rig.phone.hear('DBMS assignment moved to 6 Jan', at(4, 11), by: 'Arun');
    await rig.refresh();
    final notice = rig.alerts.notices.last;
    expect(notice.title, 'DBMS assignment moved to Wed 6 Jan');
    expect(notice.body, 'It was due Fri 8 Jan. From Arun.');
    expect(notice.canUndo, isTrue);
  });

  test('a question is told once', () async {
    rig.phone
      ..hear('DBMS assignment due 8 Jan', at(4, 9))
      ..hear('OS assignment due 12 Jan', at(4, 9, 1));
    await rig.load();
    rig.alerts.notices.clear();
    rig.phone.hear('assignment moved to 14 Jan', at(4, 11));
    await rig.refresh();
    Iterable<Object> questions() =>
        rig.alerts.notices.where((n) => n.kind == NoticeKind.question);
    expect(questions(), hasLength(1));
    rig.phone.hear('ok', at(4, 12));
    await rig.refresh();
    expect(questions(), hasLength(1));
  });

  test('many changes are one notification, none while in the app', () async {
    for (var day = 6; day < 11; day++) {
      rig.phone.hear('OS assignment $day due $day Jan', at(4, 9, day));
    }
    await rig.load();
    expect(rig.alerts.notices.single.title, '5 changes in CSE-B');
    rig.isVisible = true;
    rig.phone.hear('DBMS quiz on 9 Jan', at(4, 12));
    await rig.refresh();
    expect(rig.alerts.notices, hasLength(1));
  });

  test('one broken group does not stop the others', () async {
    rig.phone.hear('DBMS assignment due 8 Jan', at(4, 9));
    await rig.load();
    await rig.radar.addGroup('Hostel');
    final hostel = rig.radar.chats.firstWhere((g) => g.name == 'Hostel').id;
    rig.phone.hear('OS quiz on 9 Jan', at(4, 9), group: hostel);
    rig.open(broken: 'cse');
    await rig.load();
    expect(rig.radar.isReady, isTrue);
    expect(rig.radar.failed.single.id, 'cse');
    expect(rig.radar.deadlines.single.title, 'OS quiz');
    // The reminders of the broken one stay.
    expect(rig.times, [at(7, 19), at(8, 8), at(8, 19), at(9, 8)]);
    rig.open();
    await rig.load();
    expect(rig.radar.failed, isEmpty);
    expect(rig.radar.deadlines, hasLength(2));
  });

  test('Undo takes back the edit made here, not a pressed button', () async {
    rig.phone
      ..hear('DBMS assignment due 8 Jan', at(4, 9))
      ..hear('OS quiz on 9 Jan', at(4, 9, 1));
    await rig.load();
    final [dbms, os] = rig.radar.deadlines;
    await rig.radar.setDate(dbms, jan(11));
    await rig.store.addEdit(
      'cse',
      Tick(madeAt: at(4, 11), deadlineId: os.id, ticked: true),
    );
    await rig.radar.takeBack('cse');
    expect(rig.radar.deadline(dbms.id)!.due, jan(8));
    expect(rig.radar.deadline(os.id)!.ticked, isTrue);
  });

  test('the name of an export and of its group', () {
    expect(isSameGroup('CSE_B 2027', 'CSE/B 2027'), isTrue);
    expect(isSameGroup('CSE-B', 'CSE-C'), isFalse);
    expect(isSameGroup(null, 'CSE'), isFalse);
  });

  test('a removed group and one that is not read', () async {
    await rig.load();
    await rig.radar.addGroup('Hostel');
    final hostel = rig.radar.chats.firstWhere((g) => g.name == 'Hostel');
    expect(rig.phone.groups, {'cse': 'CSE-B', hostel.id: 'Hostel'});
    await rig.radar.setRead(hostel, false);
    expect(rig.phone.groups, {'cse': 'CSE-B'});
    rig.phone.hear('OS quiz on 9 Jan', at(4, 9), group: hostel.id);
    await rig.radar.removeGroup(hostel);
    await rig.refresh();
    expect(rig.radar.chats.single.id, 'cse');
    expect(rig.phone.inbox, isEmpty);
  });

  test('a stopped listener is noticed and told once', () async {
    await rig.load();
    await rig.radar.warnIfStopped();
    expect(rig.radar.isReading, isTrue);
    rig.phone.now = const PhoneState(
      canRead: true,
      isListening: false,
      isBatteryFree: true,
    );
    await rig.radar.warnIfStopped();
    expect(rig.phone.restarts, 1);
    expect(rig.radar.hasStopped, isTrue);
    await rig.radar.warnIfStopped();
    expect(rig.alerts.notices, hasLength(1));
    rig.phone.now = const PhoneState(
      canRead: false,
      isListening: false,
      isBatteryFree: true,
    );
    rig.open();
    await rig.load();
    await rig.radar.check();
    expect(rig.radar.hasStopped, isTrue);
  });

  test('nothing is wanted from who never gave access', () async {
    rig.phone.now = const PhoneState(
      canRead: false,
      isListening: false,
      isBatteryFree: false,
    );
    await rig.load();
    await rig.radar.warnIfStopped();
    expect(rig.radar.hasStopped, isFalse);
    expect(rig.alerts.notices, isEmpty);
  });

  test('delete all data leaves nothing', () async {
    rig.phone.hear('DBMS assignment due 8 Jan', at(4, 9));
    await rig.load();
    await rig.radar.check();
    await rig.radar.deleteAll();
    expect(rig.radar.deadlines, isEmpty);
    expect(rig.radar.chats, isEmpty);
    expect(rig.radar.subjects, isEmpty);
    expect(rig.radar.isReadingWanted, isFalse);
    expect(rig.alerts.waiting, isEmpty);
    expect(rig.phone.groups, isEmpty);
    expect(await rig.store.setting('told'), isNull);
  });

  test('the store of the first version is kept', () async {
    sqfliteFfiInit();
    final folder = await Directory.systemTemp.createTemp('radar_store');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/radar.db';
    final now = await openStore(path);
    await now.setSetting('x', 1);
    await now.close();
    // As version 1 left it.
    final old = await databaseFactoryFfiNoIsolate.openDatabase(path);
    await old.execute('DROP TABLE setting');
    await old.setVersion(1);
    await old.close();
    final store = await RadarStore.open(databaseFactoryFfiNoIsolate, path);
    addTearDown(store.close);
    expect(await store.setting('x'), isNull);
    expect(await store.subjects(), hasLength(3));
  });
}
