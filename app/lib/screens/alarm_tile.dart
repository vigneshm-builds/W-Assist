import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/alarms.dart';
import '../core/reminders.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';

/// "Rings today, 7 am", or null without an alarm that is still to come.
String? alarmInWords(BuildContext context, Deadline d) {
  final radar = RadarScope.of(context);
  final choice = radar.alarmFor(d);
  if (choice == null || d.ticked) return null;
  final at = choice.at(d.due);
  if (!at.isAfter(radar.now)) return null;
  return '${choice.how == AlarmHow.ring ? 'Rings' : 'Vibrates'} '
      '${dayInWords(at, radar.now)}, ${timeInWords(at.hour * 60 + at.minute)}';
}

/// How [deadline] calls the student, and a way to change it.
class AlarmTile extends StatelessWidget {
  final Deadline deadline;

  const AlarmTile(this.deadline, {super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final choice = radar.alarmFor(deadline);
    final words = alarmInWords(context, deadline);
    return ListTile(
      leading: Icon(
        choice == null
            ? Icons.alarm
            : choice.how == AlarmHow.ring
            ? Icons.alarm_on
            : Icons.vibration,
      ),
      title: const Text('Alarm'),
      subtitle: Text(
        words ??
            (choice == null
                ? 'Off. Turn it on when you must not miss this.'
                : 'The time you chose is over'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        // The volume can have changed since the app was opened.
        radar.check();
        showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => AlarmSheet(deadline.id),
        );
      },
    );
  }
}

class AlarmSheet extends StatelessWidget {
  final String id;

  const AlarmSheet(this.id, {super.key});

  static const _morning = (days: 0, minute: 7 * 60);
  static const _evening = (days: 1, minute: 19 * 60);

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final d = radar.deadlines.where((d) => d.id == id).firstOrNull;
    if (d == null) return const SizedBox.shrink();
    final now = radar.now;
    final choice = radar.alarmFor(d);
    AlarmChoice option(({int days, int minute}) t) => AlarmChoice(
      how: choice?.how ?? AlarmHow.ring,
      daysBefore: t.days,
      minute: t.minute,
    );
    bool isAhead(AlarmChoice c) => c.at(d.due).isAfter(now);
    bool isAsSaid(AlarmChoice c) {
      final at = c.at(d.due);
      return at.hour * 60 + at.minute == c.minute;
    }

    final usual = [
      for (final t in const [_morning, _evening])
        if (option(t) case final c when isAhead(c) && isAsSaid(c)) c,
    ];

    Future<void> pick() async {
      final chosen = await _askTime(context, d, now, choice);
      if (chosen == null || !context.mounted) return;
      final next = option(chosen);
      final at = DateTime(
        d.due.day.year,
        d.due.day.month,
        d.due.day.day - chosen.days,
        0,
        chosen.minute,
      );
      if (!at.isAfter(now) || !at.isBefore(endOf(d.due))) {
        Touch.refuse();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              at.isAfter(now)
                  ? 'It is due before that. Choose an earlier time.'
                  : 'That time is over. Choose a later one.',
            ),
          ),
        );
        return;
      }
      await radar.setAlarm(d, next);
    }

    Future<void> choose(AlarmHow? how) async {
      Touch.pick();
      if (how == null) return radar.setAlarm(d, null);
      if (!radar.canRemind && !await radar.allowReminders()) return;
      if (choice != null && isAhead(choice)) {
        return radar.setAlarm(d, choice.copyWith(how: how));
      }
      if (usual.isNotEmpty) {
        return radar.setAlarm(d, usual.first.copyWith(how: how));
      }
      // Both usual times are over: an hour before it is due, or in between.
      final end = endOf(d.due);
      final hour = end.subtract(const Duration(hours: 1));
      final at = hour.isAfter(now)
          ? hour
          : now.add(Duration(minutes: end.difference(now).inMinutes ~/ 2 + 1));
      await radar.setAlarm(
        d,
        AlarmChoice(
          how: how,
          daysBefore: daysBetween(at, d.due.day),
          minute: at.hour * 60 + at.minute,
        ),
      );
    }

    final state = radar.phoneState;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How should ${titleInWords(d.title)} call you?',
            style: text.headlineSmall,
          ),
          const SizedBox(height: 16),
          AlarmWay(
            icon: Icons.notifications_outlined,
            title: 'Notification',
            says: 'Only the usual reminders',
            isOn: choice == null,
            onTap: () => choose(null),
          ),
          AlarmWay(
            icon: Icons.vibration,
            title: 'Vibrate until I stop it',
            says: 'No sound',
            isOn: choice?.how == AlarmHow.vibrate,
            onTap: () => choose(AlarmHow.vibrate),
          ),
          AlarmWay(
            icon: Icons.alarm,
            title: 'Ring and vibrate',
            says: 'Like an alarm clock, also when the phone is silent',
            isOn: choice?.how == AlarmHow.ring,
            onTap: () => choose(AlarmHow.ring),
          ),
          if (choice != null) ...[
            const SizedBox(height: 12),
            Text('When', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in usual)
                  ChoiceChip(
                    label: Text(
                      '${timeInWords(c.minute)} '
                      '${c.daysBefore == 0 ? 'on the day' : 'the day before'}',
                    ),
                    selected: c.isSameTime(choice),
                    onSelected: (_) {
                      Touch.pick();
                      radar.setAlarm(d, c);
                    },
                  ),
                ChoiceChip(
                  label: Text(
                    usual.any((c) => c.isSameTime(choice))
                        ? 'Another time'
                        : '${dayInWords(choice.at(d.due), now)}, '
                              '${timeInWords(_minuteOf(choice.at(d.due)))}',
                  ),
                  selected: !usual.any((c) => c.isSameTime(choice)),
                  onSelected: (_) => pick(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'It stops by itself after one minute and tries once more five '
              'minutes later. If the date moves, the alarm moves with it.',
              style: text.bodyMedium,
            ),
            AlarmHints(rings: choice.how == AlarmHow.ring, state: state),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => radar.tryAlarm(d, choice),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Try it now'),
            ),
          ],
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  static int _minuteOf(DateTime at) => at.hour * 60 + at.minute;

  static Future<({int days, int minute})?> _askTime(
    BuildContext context,
    Deadline d,
    DateTime now,
    AlarmChoice? choice,
  ) async {
    final at = choice?.at(d.due) ?? d.due.day;
    final today = DateTime(now.year, now.month, now.day);
    final first = at.isBefore(today) ? today : at;
    final day = await showDatePicker(
      context: context,
      helpText: 'The day of the alarm',
      initialDate: first.isAfter(d.due.day) ? d.due.day : first,
      firstDate: today,
      lastDate: d.due.day,
    );
    if (day == null || !context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      helpText: 'The time of the alarm',
      initialTime: TimeOfDay(hour: at.hour, minute: at.minute),
    );
    if (time == null) return null;
    return (
      days: daysBetween(day, d.due.day),
      minute: time.hour * 60 + time.minute,
    );
  }
}

/// One way to be called, to choose from.
class AlarmWay extends StatelessWidget {
  final IconData icon;
  final String title;
  final String says;
  final bool isOn;
  final VoidCallback onTap;

  const AlarmWay({
    super.key,
    required this.icon,
    required this.title,
    required this.says,
    required this.isOn,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final paper = isOn
        ? (theme.brightness == Brightness.dark
              ? const Color(0xFF1F7264)
              : Hues.pine)
        : scheme.surfaceContainerHighest;
    final ink = isOn ? Colors.white : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: isOn,
        child: Material(
          color: paper,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Sign(icon, hue: isOn ? Hues.sun : Hues.mint),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                        Text(
                          says,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isOn
                                ? const Color(0xFFC4E2D8)
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isOn) const Icon(Icons.check_circle, color: Hues.mint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  final String text;

  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

/// What keeps this phone from calling the student well, and where to change it.
class AlarmHints extends StatelessWidget {
  final bool rings;
  final PhoneState? state;

  const AlarmHints({required this.rings, required this.state, super.key});

  @override
  Widget build(BuildContext context) {
    final phone = RadarScope.of(context).phone;
    Widget link(String text, PhonePage page) =>
        TextButton(onPressed: () => phone?.open(page), child: Text(text));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rings && state?.isAlarmLoud == false) ...[
          const _Hint(
            'The alarm volume of this phone is at zero, so you would hear '
            'nothing. Turn it up in the sound settings.',
          ),
          link('Open sound settings', PhonePage.sound),
        ],
        if (state?.canFillScreen == false) ...[
          const _Hint(
            'Android does not let this app show the alarm over the lock '
            'screen. It still rings, and you stop it in the notification.',
          ),
          link('Allow it', PhonePage.fullScreen),
        ],
      ],
    );
  }
}
