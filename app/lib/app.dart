import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/radar.dart';
import 'core/style.dart';
import 'core/updates.dart';
import 'core/home_list.dart';
import 'core/wording.dart';
import 'data/alerts.dart';
import 'data/chat_files.dart';
import 'screens/detail_screen.dart';
import 'screens/findings.dart';
import 'screens/home_screen.dart';
import 'screens/import_screen.dart';
import 'screens/question_card.dart';
import 'screens/photo_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/update_screen.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';
import 'ui/touch.dart';

/// Shown while an update without a screen ends.
class Starting extends StatelessWidget {
  final bool hasFailed;

  const Starting({this.hasFailed = false, super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: radarTheme(Brightness.light),
    darkTheme: radarTheme(Brightness.dark),
    home: Scaffold(
      appBar: AppBar(title: const Text('Deadline Radar')),
      body: hasFailed
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'The app could not start. Close it and open it again. Your '
                'data is still there.',
              ),
            )
          : const LinearProgressIndicator(),
    ),
  );
}

class RadarApp extends StatefulWidget {
  final Radar radar;
  final ChatFiles files;
  final Taps taps;
  final Updates? updates;

  const RadarApp({
    required this.radar,
    required this.files,
    required this.taps,
    this.updates,
    super.key,
  });

  @override
  State<RadarApp> createState() => _RadarAppState();
}

class _RadarAppState extends State<RadarApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    widget.files.onShared(_openShared);
    widget.radar.phone?.onChanged(_onChanged);
    widget.radar
      ..load()
      ..check();
    widget.updates?.open();
    WidgetsBinding.instance
      ..addObserver(this)
      ..addPostFrameCallback((_) {
        _openShared();
        widget.taps.listen(_openTapped);
        _openTapped();
        _openWanted();
      });
  }

  Future<void> _onChanged() async {
    final radar = widget.radar;
    await radar.refresh();
    if (radar.isVisible()) return;
    await radar.warnIfStopped();
    await widget.updates?.open();
    if (radar.notices case final notices? when !radar.isVisible()) {
      await widget.updates?.tell(notices.alerts);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) widget.radar.leave();
    if (state != AppLifecycleState.resumed) return;
    widget.radar
      ..refresh()
      ..check();
    widget.updates?.open();
    _openWanted();
  }

  /// Goes to the deadline that was tapped in the widget.
  Future<void> _openWanted() async {
    final id = await widget.radar.phone?.wanted();
    if (id == null) return;
    await widget.radar.refresh();
    _navigator.currentState
      ?..popUntil((route) => route.isFirst)
      ..push(MaterialPageRoute<void>(builder: (_) => DetailScreen(id)));
  }

  /// Goes where a notification leads.
  Future<void> _openTapped() async {
    final tapped = widget.taps.take();
    if (tapped == null) return;
    final radar = widget.radar;
    // Waits for the list, with what the notification is about.
    await radar.refresh();
    final navigator = _navigator.currentState;
    if (navigator == null) return;
    void open(Widget screen) => navigator
      ..popUntil((route) => route.isFirst)
      ..push(MaterialPageRoute<void>(builder: (_) => screen));
    final id = tapped.payload['deadline'] as String?;
    if (tapped.payload['finding'] case final String found) {
      open(FindingScreen(found));
    } else if (tapped.payload['open'] == 'questions') {
      open(const QuestionsScreen());
    } else if (tapped.payload['open'] == 'home') {
      navigator.popUntil((route) => route.isFirst);
    } else if (tapped.payload['open'] == 'settings') {
      open(const SettingsScreen());
    } else if (tapped.payload['open'] == 'update') {
      if (widget.updates != null) open(const UpdateScreen());
    } else if (id != null) {
      final d = radar.deadline(id);
      open(DetailScreen(d?.id ?? id));
      if (d == null || tapped.action != undoAction) return;
      final change = undoable(d);
      final messenger = _messenger.currentState!;
      // Another message can have changed it since.
      if (change == null || change.messageId != tapped.payload['undo']) {
        showDone(messenger, 'This changed again. Check the date here.');
        return;
      }
      await radar.undo(d, change);
      showDone(
        messenger,
        'Back to ${dueInWords(change.from!, radar.now)}',
        onUndo: () => radar.takeBack(d.groupId),
      );
    }
  }

  Future<void> _openShared() async {
    try {
      final file = await widget.files.shared();
      if (file == null) return;
      await _navigator.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => file.isPhoto
              ? PhotoScreen(utf8.decode(file.bytes))
              : ImportScreen(file: file),
        ),
      );
    } on PlatformException catch (e) {
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(e.message ?? 'The file could not be opened.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => RadarScope(
    radar: widget.radar,
    files: widget.files,
    updates: widget.updates,
    child: ValueListenableBuilder(
      valueListenable: widget.radar.style,
      builder: (context, style, _) {
        Touch.isOn = style.hasTouch;
        return MaterialApp(
          title: 'Deadline Radar',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          scaffoldMessengerKey: _messenger,
          theme: radarTheme(Brightness.light),
          darkTheme: radarTheme(Brightness.dark),
          themeMode: switch (style.shade) {
            Shade.phone => ThemeMode.system,
            Shade.light => ThemeMode.light,
            Shade.dark => ThemeMode.dark,
          },
          home: const HomeScreen(),
        );
      },
    ),
  );
}
