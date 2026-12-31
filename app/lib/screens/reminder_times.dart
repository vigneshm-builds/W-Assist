import 'package:material_ui/material_ui.dart';

import '../core/reminders.dart';
import '../core/wording.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/touch.dart';

/// When to remind, with every choice.
class ReminderTimesScreen extends StatelessWidget {
  const ReminderTimesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('When to remind')),
    body: ListView(
      padding: EdgeInsets.only(
        bottom: 32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: const [
        Panel(children: [ReminderTimesPanel()]),
      ],
    ),
  );
}

/// The three reminder times, each of which can be turned off.
class ReminderTimesPanel extends StatelessWidget {
  const ReminderTimesPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final times = radar.times;

    Future<void> pick(int minute, ReminderTimes Function(int) set) async {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      );
      if (time != null) {
        await radar.setTimes(set(time.hour * 60 + time.minute));
      }
    }

    ReminderTimes change({
      int? Function()? evening,
      int? Function()? hours,
      int? Function()? morning,
      bool? isOneSummary,
      bool? isEarly,
    }) => ReminderTimes(
      evening: evening == null ? times.evening : evening(),
      hoursBefore: hours == null ? times.hoursBefore : hours(),
      morning: morning == null ? times.morning : morning(),
      isOneSummary: isOneSummary ?? times.isOneSummary,
      isEarly: isEarly ?? times.isEarly,
    );

    const usual = ReminderTimes();
    return Column(
      children: [
        SwitchRow(
          title: const Text('Earlier for exams and projects'),
          subtitle: Text(
            'Also a week and 3 days before, ${timeInWords(times.early)}. '
            'Vivas, practicals, seminars and presentations too.',
          ),
          value: times.isEarly,
          onChanged: (on) => radar.setTimes(change(isEarly: on)),
        ),
        _Time(
          title: 'The evening before',
          value: times.evening == null ? 'Off' : timeInWords(times.evening!),
          isOn: times.evening != null,
          onSwitch: (on) =>
              radar.setTimes(change(evening: () => on ? usual.evening : null)),
          onTap: () =>
              pick(times.evening!, (minute) => change(evening: () => minute)),
        ),
        if (times.evening != null)
          SwitchRow(
            title: const Text('All of an evening in one'),
            subtitle: const Text(
              'What is due tomorrow and the mails to check, in one '
              'notification.',
            ),
            value: times.isOneSummary,
            onChanged: (on) => radar.setTimes(change(isOneSummary: on)),
          ),
        _Time(
          title: 'Before it is due, when there is a time',
          value: times.hoursBefore == null
              ? 'Off'
              : '${count(times.hoursBefore!, 'hour')} before',
          isOn: times.hoursBefore != null,
          onSwitch: (on) => radar.setTimes(
            change(hours: () => on ? usual.hoursBefore : null),
          ),
          onTap: () async {
            final hours = await showDialog<int>(
              context: context,
              builder: (context) => SimpleDialog(
                title: const Text('How long before?'),
                children: [
                  for (final hours in const [1, 2, 3, 4, 6, 12])
                    SimpleDialogOption(
                      onPressed: () => Navigator.of(context).pop(hours),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      child: Text(count(hours, 'hour')),
                    ),
                ],
              ),
            );
            if (hours != null) await radar.setTimes(change(hours: () => hours));
          },
        ),
        _Time(
          title: 'On the day, when there is no time',
          value: times.morning == null ? 'Off' : timeInWords(times.morning!),
          isOn: times.morning != null,
          onSwitch: (on) =>
              radar.setTimes(change(morning: () => on ? usual.morning : null)),
          onTap: () =>
              pick(times.morning!, (minute) => change(morning: () => minute)),
        ),
      ],
    );
  }
}

class _Time extends StatelessWidget {
  final String title;
  final String value;
  final bool isOn;
  final ValueChanged<bool> onSwitch;
  final VoidCallback onTap;

  const _Time({
    required this.title,
    required this.value,
    required this.isOn,
    required this.onSwitch,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: Text(value),
    onTap: isOn ? onTap : null,
    trailing: Semantics(
      label: title,
      child: Switch(
        value: isOn,
        onChanged: (on) {
          Touch.pick();
          onSwitch(on);
        },
      ),
    ),
  );
}
