import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/reminders.dart';
import '../core/wording.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';

/// When the student is reminded of [deadline], and a way to change it.
class RemindersTile extends StatelessWidget {
  final Deadline deadline;

  const RemindersTile(this.deadline, {super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final ahead = {for (final r in radar.remindersAhead(deadline)) r.at};
    final kinds = radar.times.kindsFor(deadline, deadline.due);
    return ListTile(
      leading: Icon(
        ahead.isEmpty || !radar.canRemind
            ? Icons.notifications_off_outlined
            : Icons.notifications_outlined,
      ),
      title: const Text('Reminders'),
      subtitle: Text(
        !radar.canRemind
            ? 'Off for the whole app. Allow them in the settings.'
            : ahead.isEmpty
            ? 'No more to come'
            : [
                for (final at in ahead)
                  '${dayInWords(at, now)}, '
                      '${timeInWords(at.hour * 60 + at.minute)}',
              ].join('\n'),
      ),
      trailing: kinds.isEmpty ? null : const Icon(Icons.chevron_right),
      onTap: kinds.isEmpty
          ? null
          : () => showModalBottomSheet<void>(
              context: context,
              useSafeArea: true,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => _Sheet(deadline),
            ),
    );
  }
}

class _Sheet extends StatelessWidget {
  final Deadline deadline;

  const _Sheet(this.deadline);

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final times = radar.times;
    final off = radar.offForThis(deadline);
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Remind me of ${titleInWords(deadline.title)}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final kind in times.kindsFor(deadline, deadline.due))
            SwitchRow(
              title: Text(switch (kind) {
                ReminderKind.week =>
                  'A week before, ${timeInWords(times.early)}',
                ReminderKind.days =>
                  '3 days before, ${timeInWords(times.early)}',
                ReminderKind.evening =>
                  'The evening before, ${timeInWords(times.evening!)}',
                ReminderKind.hours =>
                  '${count(times.hoursBefore!, 'hour')} before',
                _ => 'On the day, ${timeInWords(times.morning!)}',
              }),
              value: !off.contains(kind),
              onChanged: (on) => radar.setOff(
                deadline,
                on ? off.difference({kind}) : {...off, kind},
              ),
            ),
        ],
      ),
    );
  }
}
