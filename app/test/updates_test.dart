import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:deadline_radar/core/buttons.dart';
import 'package:deadline_radar/core/updates.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:deadline_radar/data/releases.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

/// Stands for the releases, without a network.
class _Fake extends Releases {
  NewVersion? newest;
  String? trouble;
  bool isStuck = false;
  var asked = 0;

  @override
  Future<NewVersion?> latest() async {
    asked++;
    if (isStuck) await Completer<void>().future;
    if (trouble case final trouble?) throw UpdateException(trouble);
    return newest;
  }
}

class _NoVersion extends FakePhone {
  @override
  Future<AppVersion> version() async => throw StateError('none');
}

void main() {
  setUpAll(loadFonts);

  final app = List.generate(300000, (i) => i * 7 % 251);
  Map<String, Object?> info({int code = 3, String name = '0.3.0'}) => {
    'code': code,
    'name': name,
    'size': app.length,
    'sha256': '${sha256.convert(app)}',
    'notes': 'Finds more dates.\nLooks better.',
  };

  group('from a server', () {
    late HttpServer server;
    late Directory folder;
    late Map<String, void Function(HttpResponse)> pages;
    late List<HttpRequest> asked;

    setUp(() async {
      HttpOverrides.global = null;
      folder = await Directory.systemTemp.createTemp('radar');
      asked = [];
      pages = {
        '/r/latest/download/update.json': (r) => r.write(jsonEncode(info())),
        '/r/download/v0.3.0/DeadlineRadar.apk': (r) => r.add(app),
      };
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        asked.add(request);
        final page = pages[request.uri.path];
        if (page == null) {
          request.response.statusCode = 404;
        } else {
          page(request.response);
        }
        await request.response.close().catchError((_) {});
      });
    });
    tearDown(() async {
      await server.close(force: true);
      await folder.delete(recursive: true);
    });

    Releases releases() => Releases(
      home: Uri.parse('http://127.0.0.1:${server.port}/r/'),
      patience: const Duration(seconds: 2),
    );
    File file() => File('${folder.path}/update/DeadlineRadar.apk');

    test('found, loaded and whole', () async {
      final version = (await releases().latest())!;
      expect((version.code, version.name), (3, '0.3.0'));
      final parts = <double>[];
      await releases().load(version, file(), parts.add);
      expect(await file().readAsBytes(), app);
      expect(parts.last, 1);
      expect(await Releases.isWhole(version, file()), isTrue);
      expect(file().parent.listSync(), hasLength(1));
      // Nothing about the student or the phone goes along.
      for (final request in asked) {
        expect(request.uri.hasQuery, isFalse);
        expect(request.headers.value('cookie'), isNull);
        expect(request.headers.value('user-agent'), startsWith('Dart/'));
      }
    });

    Future<void> fails(Future<void> Function() work, String says) =>
        expectLater(
          work(),
          throwsA(
            isA<UpdateException>().having(
              (e) => e.message,
              'message',
              contains(says),
            ),
          ),
        );

    test('nothing released yet', () async {
      pages.clear();
      expect(await releases().latest(), isNull);
    });

    test('what is no version is refused', () async {
      for (final wrong in [
        'hello',
        '[]',
        jsonEncode({...info(), 'name': '../../evil'}),
        jsonEncode({...info(), 'sha256': 'x'}),
        jsonEncode({...info(), 'code': '3'}),
        jsonEncode({...info(), 'notes': 'x' * 70000}),
      ]) {
        pages['/r/latest/download/update.json'] = (r) => r.write(wrong);
        await fails(releases().latest, 'not a version');
      }
      pages['/r/latest/download/update.json'] = (r) => r.statusCode = 500;
      await fails(releases().latest, '500');
    });

    test('a changed, cut or longer file is not kept', () async {
      final version = NewVersion.fromJson(info());
      const apk = '/r/download/v0.3.0/DeadlineRadar.apk';
      for (final (bytes, says) in [
        ([...app]..[5] = 255, 'damaged'),
        (app.sublist(10), 'damaged'),
        ([...app, 1], 'not a version'),
      ]) {
        pages[apk] = (r) => r.add(bytes);
        await fails(() => releases().load(version, file(), (_) {}), says);
        expect(file().parent.listSync(), isEmpty);
      }
      pages.remove(apk);
      await fails(
        () => releases().load(version, file(), (_) {}),
        'no longer there',
      );
    });

    test('without a connection', () async {
      final home = releases();
      await server.close(force: true);
      await fails(home.latest, 'online');
    });

    test('looked for, loaded and installed; the file goes after it', () async {
      final store = await openStore();
      addTearDown(store.close);
      final phone = FakePhone()
        ..own = (code: 2, name: '0.2.0', folder: '${folder.path}/update');
      Updates open() =>
          Updates(store: store, phone: phone, releases: releases());
      var updates = open();
      await updates.open();
      expect(updates.found!.code, 3);
      expect(updates.isLoaded, isFalse);
      await updates.load();
      expect(updates.isLoaded, isTrue);
      expect(updates.part, isNull);

      // The app was closed in between: nothing is loaded twice.
      updates = open();
      await updates.open();
      expect(updates.isLoaded, isTrue);
      expect(asked, hasLength(2));
      expect(await updates.install(), InstallStep.asked);
      expect(phone.given.single, endsWith('DeadlineRadar.apk'));

      // Changed on the phone: not given to Android.
      await file().writeAsBytes([1, 2, 3]);
      expect(await updates.install(), InstallStep.refused);
      expect(phone.given, hasLength(1));

      phone.own = (code: 3, name: '0.3.0', folder: '${folder.path}/update');
      updates = open();
      await updates.open();
      expect(updates.found, isNull);
      expect(await file().exists(), isFalse);
    });
  });

  test(
    'asks every half hour, at each opening, and not when it is off',
    () async {
      final store = await openStore();
      addTearDown(store.close);
      final releases = _Fake()..trouble = 'No connection';
      var now = at(5, 10);
      Updates open() => Updates(
        store: store,
        phone: FakePhone(),
        releases: releases,
        clock: () => now,
      );
      // Without a connection it says nothing and tries again next time.
      await open().open();
      await open().open();
      expect(releases.asked, 2);
      releases.trouble = null;
      releases.newest = NewVersion.fromJson(info());
      await open().open();
      now = at(5, 10, 20);
      final later = open();
      await later.open();
      expect(releases.asked, 3);
      expect(later.found!.name, '0.3.0');
      now = at(5, 10, 30);
      await open().open();
      expect(releases.asked, 4);
      // Opening the app asks sooner, but not twice in a minute.
      now = at(5, 10, 32);
      await open().open(isOpened: true);
      await open().open(isOpened: true);
      expect(releases.asked, 5);
      await later.setOn(false);
      now = at(9, 10);
      await open().open(isOpened: true);
      expect(releases.asked, 5);
      // An older version than this one is none.
      releases.newest = NewVersion.fromJson(info(code: 2));
      await later.look();
      expect(later.found, isNull);
    },
  );

  test('a new version is announced once', () async {
    final store = await openStore();
    addTearDown(store.close);
    final phone = FakePhone();
    final alerts = FakeAlerts();
    final releases = _Fake();
    var now = at(5, 10);
    Future<void> inBackground() async {
      now = now.add(const Duration(hours: 2));
      final updates = Updates(
        store: store,
        phone: phone,
        releases: releases,
        clock: () => now,
      );
      await updates.open();
      await updates.tell(alerts);
    }

    await inBackground();
    expect(alerts.notices, isEmpty);
    releases.newest = NewVersion.fromJson(info());
    await inBackground();
    await inBackground();
    final notice = alerts.notices.single;
    expect(notice.title, contains('0.3.0'));
    expect(notice.body, 'Finds more dates.');

    // The next one is put off before it could be told.
    releases.newest = NewVersion.fromJson(info(code: 4, name: '0.4.0'));
    await pressButton(
      const Tapped(id: 1, action: laterAction, payload: {'update': 4}),
      store: store,
      alerts: alerts,
      now: now,
    );
    await inBackground();
    expect(alerts.notices, hasLength(1));
    releases.newest = NewVersion.fromJson(info(code: 5, name: '0.5.0'));
    await inBackground();
    expect(alerts.notices, hasLength(2));

    await store.setSetting('updates-off', true);
    releases.newest = NewVersion.fromJson(info(code: 6, name: '0.6.0'));
    await inBackground();
    expect(alerts.notices, hasLength(2));
  });

  test('in the background it holds up nothing and fails quietly', () async {
    final store = await openStore();
    addTearDown(store.close);
    final alerts = FakeAlerts();
    final releases = _Fake()..isStuck = true;
    final opened = Completer<void>();
    final work = Updates(
      store: store,
      phone: FakePhone(),
      releases: releases,
    ).lookAndTell(alerts, until: opened.future);
    opened.complete();
    await work.timeout(const Duration(seconds: 5));
    await Updates(
      store: store,
      phone: _NoVersion(),
      releases: _Fake(),
    ).lookAndTell(alerts);
    expect(alerts.notices, isEmpty);
  });

  testWidgets('told on the home screen, seen and put off', (tester) async {
    final phone = FakePhone();
    final releases = _Fake()..newest = NewVersion.fromJson(info());
    late Updates updates;
    final radar = await openApp(
      tester,
      [('DBMS quiz on 8 Jan', at(4, 9), 'Priya')],
      phone: phone,
      updates: (radar) => updates = Updates(
        store: radar.store,
        phone: phone,
        releases: releases,
      ),
    );
    // The updates come after what keeps the app from working.
    await radar.putOffSetup();
    await updates.look();
    await settle(tester);
    expect(find.text('Version 0.3.0 of the app is there'), findsOneWidget);
    await shoot(tester, 'update-1');
    await tapText(tester, 'See what is new');
    expect(find.textContaining('Finds more dates.'), findsOneWidget);
    expect(find.text('Download, 1 MB'), findsOneWidget);
    await shoot(tester, 'update-2');
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'Not now');
    expect(find.text('Version 0.3.0 of the app is there'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tapText(tester, 'Version 0.3.0 is there');
    expect(find.text('App version'), findsOneWidget);
  });
}
