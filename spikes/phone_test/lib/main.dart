import 'dart:async';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

const channel = MethodChannel('radar');
final notifications = FlutterLocalNotificationsPlugin();

/// How long after an update the test reminder comes.
const wait = Duration(minutes: 3);

Future<void> openNotifications() => notifications.initialize(
  settings: const InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  ),
);

String two(int n) => n.toString().padLeft(2, '0');
String clock(DateTime t) => '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
String dayOf(DueDate d) => '${d.day.day}/${d.day.month}';

/// The deadlines in all that was read so far.
Future<ReplayResult> readDeadlines() async {
  final rows = await channel.invokeListMethod<Map<Object?, Object?>>(
    'messages',
  );
  final lexicon = Lexicon.fromJson(
    await rootBundle.loadString('packages/deadline_engine/lexicon.json'),
  );
  return replay(
    messages: [
      for (final row in rows!)
        ChatMessage(
          id: '${row['id']}',
          groupId: 'test',
          sender: row['sender']! as String,
          text: row['text']! as String,
          sentAt: DateTime.fromMillisecondsSinceEpoch(row['sent']! as int),
          source: MessageSource.notification,
          edited: false,
          deleted: false,
        ),
    ],
    edits: const [],
    subjects: const [
      Subject(name: 'DBMS', aliases: []),
      Subject(name: 'OS', aliases: []),
      Subject(name: 'Maths', aliases: []),
    ],
    lexicon: lexicon,
  );
}

/// Sets one reminder for each deadline, in place of all that were set before.
Future<String> update() async {
  await openNotifications();
  final result = await readDeadlines();
  await notifications.cancelAllPendingNotifications();
  final at = DateTime.now().add(wait);
  for (final (i, d) in result.deadlines.indexed) {
    await notifications.zonedSchedule(
      id: i,
      title: 'TEST: ${d.title}',
      body: 'Due ${dayOf(d.due)}. Planned for ${clock(at)}',
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'test',
          'Test reminders',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }
  final pending = await notifications.pendingNotificationRequests();
  return '${result.deadlines.length} deadlines, ${result.questions.length} '
      'questions, ${pending.length} reminders set for ${clock(at)}';
}

/// Started by the listener, with no screen.
@pragma('vm:entry-point')
Future<void> updateInBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  String outcome;
  try {
    outcome = await update();
  } catch (e) {
    outcome = 'FAILED ${e.runtimeType}: $e';
  }
  await channel.invokeMethod<void>('finished', outcome);
}

void main() => runApp(
  MaterialApp(
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    home: const TestPage(),
  ),
);

class TestPage extends StatefulWidget {
  const TestPage({super.key});

  @override
  State<TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<TestPage> with WidgetsBindingObserver {
  final _group = TextEditingController();
  Map<String, Object?> _state = const {};
  List<String> _deadlines = const [], _logs = const [];
  int _messages = 0;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    _group.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _start() async {
    _group.text = await channel.invokeMethod<String>('group') ?? '';
    await _refresh();
    await openNotifications();
    await notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  Future<void> _refresh() async {
    final state = await channel.invokeMapMethod<String, Object?>('state');
    final logs = await channel.invokeListMethod<Map<Object?, Object?>>('logs');
    final rows = await channel.invokeListMethod<Object?>('messages');
    final result = await readDeadlines();
    if (!mounted) return;
    setState(() {
      _state = state!;
      _messages = rows!.length;
      _deadlines = [
        for (final d in result.deadlines)
          '${d.title}: ${dayOf(d.due)} (${d.status.name})',
      ];
      _logs = [
        for (final row in logs!)
          () {
            final at = DateTime.fromMillisecondsSinceEpoch(row['at']! as int);
            return '${at.day}/${at.month} ${clock(at)}  ${row['what']}';
          }(),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final canRead = _state['canRead'] == true;
    final batteryFree = _state['batteryFree'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Radar phone test')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${_state['phone'] ?? ''}'),
          const SizedBox(height: 12),
          TextField(
            controller: _group,
            decoration: const InputDecoration(
              labelText: 'Name of the test group',
              border: OutlineInputBorder(),
            ),
            onChanged: (text) => channel.invokeMethod<void>('setGroup', text),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Read notifications: ${canRead ? 'ON' : 'OFF'}'),
            trailing: FilledButton(
              onPressed: () => channel.invokeMethod<void>('openAccess'),
              child: const Text('Open'),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Battery: ${batteryFree ? 'unrestricted' : 'limited'}'),
            trailing: OutlinedButton(
              onPressed: () => channel.invokeMethod<void>('openApp'),
              child: const Text('App settings'),
            ),
          ),
          const Divider(),
          Text('$_messages messages read'),
          for (final line in _deadlines)
            Text(line, style: Theme.of(context).textTheme.titleMedium),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('What happened'),
              TextButton(
                onPressed: () async {
                  await channel.invokeMethod<void>('clear');
                  await notifications.cancelAll();
                  await _refresh();
                },
                child: const Text('Clear all'),
              ),
            ],
          ),
          for (final line in _logs)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(line, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}
