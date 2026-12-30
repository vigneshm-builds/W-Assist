import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/home_list.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../ui/scope.dart';

/// The open deadlines as a file for a calendar app.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key});

  static List<Deadline> _toSend(Radar radar) => [
    for (final d in radar.deadlines)
      if (d.status == DeadlineStatus.open &&
          !d.ticked &&
          !isPast(d.due, radar.now))
        d.copyWith(title: titleInWords(d.title)),
  ];

  Future<void> _send(
    BuildContext context, {
    required bool toCalendarApp,
  }) async {
    final radar = RadarScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ics = writeIcs(_toSend(radar), generatedAt: radar.now);
    final isSent =
        await radar.phone?.sendCalendar(ics, toCalendarApp: toCalendarApp) ??
        false;
    if (!isSent) {
      showDone(
        messenger,
        'No calendar app on this phone opens the file. Share it instead, for '
        'example to your own mail.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final n = _toSend(radar).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            n == 0
                ? 'There is nothing to send: no open deadlines ahead.'
                : '${count(n, 'open deadline')}, with title and date only. No '
                      'messages or names are in the file.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 16),
          Text(
            'The file is a copy of the list as it is now. When a date changes '
            'here, your calendar does not follow. Send the file again then: '
            'most calendars move the event they already have. What was '
            'cancelled you delete there yourself.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: n == 0
                ? null
                : () => _send(context, toCalendarApp: true),
            icon: const Icon(Icons.event_available_outlined),
            label: const Text('Open in a calendar app'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: n == 0
                ? null
                : () => _send(context, toCalendarApp: false),
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share the file'),
          ),
        ],
      ),
    );
  }
}
