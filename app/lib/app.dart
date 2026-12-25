import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/radar.dart';
import 'data/chat_files.dart';
import 'screens/home_screen.dart';
import 'screens/import_screen.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';

class RadarApp extends StatefulWidget {
  final Radar radar;
  final ChatFiles files;

  const RadarApp({required this.radar, required this.files, super.key});

  @override
  State<RadarApp> createState() => _RadarAppState();
}

class _RadarAppState extends State<RadarApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    widget.files.onShared(_openShared);
    widget.radar.load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _openShared());
  }

  Future<void> _openShared() async {
    try {
      final file = await widget.files.shared();
      if (file == null) return;
      await _navigator.currentState?.push(
        MaterialPageRoute<void>(builder: (_) => ImportScreen(file: file)),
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
    child: MaterialApp(
      title: 'Deadline Radar',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      theme: radarTheme(Brightness.light),
      darkTheme: radarTheme(Brightness.dark),
      home: const HomeScreen(),
    ),
  );
}
