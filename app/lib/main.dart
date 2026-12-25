import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'core/radar.dart';
import 'core/update_service.dart';
import 'data/chat_files.dart';
import 'data/radar_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await RadarStore.open(
    databaseFactory,
    join(await getDatabasesPath(), 'radar.db'),
  );
  final lexicon = await rootBundle.loadString(
    'packages/deadline_engine/lexicon.json',
  );
  runApp(
    RadarApp(
      radar: Radar(
        store: store,
        service: UpdateService(store: store, lexicon: lexicon),
      ),
      files: ChatFiles(),
    ),
  );
}
