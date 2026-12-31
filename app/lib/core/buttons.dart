/// The buttons of a reminder, which work without opening the app.
library;

import 'package:deadline_engine/deadline_engine.dart';

import '../data/alerts.dart';
import '../data/radar_store.dart';
import 'reminders.dart';

/// Carries out "Done", "Remind me in 1 hour" or "Later" for a new version.
Future<void> pressButton(
  Tapped tapped, {
  required RadarStore store,
  required Alerts alerts,
  required DateTime now,
}) async {
  if (tapped.payload['update'] case final int version) {
    if (tapped.action == laterAction) {
      await store.setSetting('update-later', version);
    }
    return;
  }
  final deadline = tapped.payload['deadline'] as String?;
  final group = tapped.payload['group'] as String?;
  if (deadline == null || group == null) return;
  switch (tapped.action) {
    case doneAction:
      final tick = Tick(madeAt: now, deadlineId: deadline, ticked: true);
      for (var left = 20; ; left--) {
        try {
          await store.addEdit(group, tick);
          break;
        } catch (_) {
          // The app may be writing just now.
          if (left == 0) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
      await alerts.dropAlarm(deadline);
      for (final p in await alerts.pending()) {
        if (p.deadlineId == deadline) await alerts.cancel(p.id);
      }
    case laterAction:
      final from = tapped.reminder;
      if (from == null) return;
      await alerts.schedule(
        from.toReminder(
          kind: ReminderKind.snooze,
          at: now.add(const Duration(hours: 1)),
        ),
      );
  }
}
