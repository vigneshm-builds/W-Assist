import 'dart:io';
import 'dart:ui' as ui;

import 'package:deadline_radar/app.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:deadline_radar/core/updates.dart';
import 'package:deadline_radar/data/alerts.dart';
import 'package:deadline_radar/data/chat_files.dart';
import 'package:deadline_radar/data/phone.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:deadline_radar/ui/bar_views.dart';
import 'package:deadline_radar/ui/radar_dial.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

class FakeFiles extends ChatFiles {
  /// What the student picks next.
  RawFile? next;

  /// What was shared from WhatsApp.
  RawFile? sent;
  void Function()? share;

  /// The last file that was saved, which is also the one that is opened.
  Uint8List? saved;

  @override
  Future<bool> save(String name, Uint8List bytes) async {
    saved = bytes;
    return true;
  }

  @override
  Future<Uint8List?> open() async => saved;

  @override
  void onShared(void Function() listener) => share = listener;

  @override
  Future<RawFile?> pick() async => next;

  @override
  Future<RawFile?> shared() async {
    final file = sent;
    sent = null;
    return file;
  }
}

RawFile chatFile(String text, {String name = 'WhatsApp Chat with CSE-B.txt'}) =>
    (name: name, bytes: Uint8List.fromList(text.codeUnits), isPhoto: false);

RawFile photo(String text) =>
    (name: 'a.jpg', bytes: Uint8List.fromList(text.codeUnits), isPhoto: true);

/// Lets the database, which works in real time, finish.
Future<void> settle(WidgetTester tester) async {
  final busy = find.byType(LinearProgressIndicator);
  for (var i = 0; i < 4 || busy.evaluate().isNotEmpty; i++) {
    if (i == 200) fail('The app is still busy.');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// Opens the import from the bar, or from the empty list.
Future<void> openImport(WidgetTester tester) async {
  final button = find.byTooltip('Import chat');
  await tester.tap(
    button.evaluate().isEmpty ? find.text('Import chat') : button,
  );
  await settle(tester);
}

/// What scrolls up and down, not the filters or the week.
final page = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

/// Opens a part of the home screen. The week and what is done are in the first.
Future<void> openTab(WidgetTester tester, String name) async {
  if (name == 'Week' || name == 'Done') {
    await openTab(tester, 'Radar');
    await tester.tap(
      find.descendant(of: find.byType(BarViews), matching: find.text(name)),
    );
    return settle(tester);
  }
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(name)),
  );
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text).hitTestable();
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(text),
      200,
      scrollable: page.first,
    );
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(text).hitTestable().first);
  await settle(tester);
}

/// The app on a phone of [size], with [texts] in the class group, or with no
/// group at all when [texts] is null.
Future<Radar> openApp(
  WidgetTester tester,
  List<(String, DateTime, String)>? texts, {
  FakeFiles? files,
  Taps? taps,
  Updates Function(Radar)? updates,
  Phone? phone,
  Alerts? alerts,
  DateTime? now,
  Size size = const Size(411, 891),
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  RadarDial.isTurning = false;
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  tester.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final time = now ?? at(5, 10);
  final radar = (await tester.runAsync(
    () => openRadar(() => time, phone: phone, alerts: alerts),
  ))!;
  addTearDown(() => tester.runAsync(radar.store.close));
  await tester.runAsync(
    () => texts == null
        ? radar.store.deleteAll()
        : radar.service.update(
            classGroup.id,
            imported: [
              for (final (text, sent, by) in texts) say(text, sent, by: by),
            ],
          ),
  );
  await tester.pumpWidget(
    RadarApp(
      radar: radar,
      files: files ?? FakeFiles(),
      taps: taps ?? Taps(),
      updates: updates?.call(radar),
    ),
  );
  await settle(tester);
  return radar;
}

Future<void> loadFonts() async {
  const cache = 'D:/dev/flutter/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final weight in ['regular', 'medium', 'bold']) {
    roboto.addFont(read('$cache/roboto-$weight.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('$cache/materialicons-regular.otf'))).load();
  await (FontLoader(
    'CalendarNumerals',
  )..addFont(read('fonts/RobotoCondensed-Bold.ttf'))).load();
}

/// Saves a picture of the screen into the folder RADAR_SHOTS, for a look.
Future<void> shoot(WidgetTester tester, String name) async {
  final folder = Platform.environment['RADAR_SHOTS'];
  if (folder == null) return;
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$folder/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
}
