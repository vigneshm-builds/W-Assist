import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../core/mail.dart';
import '../core/radar.dart';
import '../core/reminders.dart';
import '../core/style.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../data/radar_store.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'apps_screen.dart';
import 'backup.dart';
import 'calendar_screen.dart';
import 'learned_screen.dart';
import 'mail_screen.dart';
import 'setup_screen.dart';
import 'subjects_screen.dart';
import 'update_screen.dart';
import 'wake_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String text,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(text)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(BuildContext context, Group group) async {
    final radar = RadarScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final isSure = await _confirm(
      context,
      title: 'Remove ${group.name}?',
      text:
          'Its messages and deadlines are deleted from this app. The chat in '
          'WhatsApp stays as it is.',
      action: 'Remove',
    );
    if (!isSure) return;
    await radar.removeGroup(group);
    showDone(messenger, '${group.name} was removed');
  }

  Future<void> _deleteAll(BuildContext context) async {
    final radar = RadarScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final isSure = await _confirm(
      context,
      title: 'Delete all data?',
      text:
          'Every message, mail, deadline, group, subject and setting in this app is '
          'deleted, and all reminders with them. This cannot be undone. Your '
          'chats in WhatsApp and the mails in your mail app stay as they are.',
      action: 'Delete all',
    );
    if (!isSure) return;
    await radar.deleteAll();
    navigator.popUntil((route) => route.isFirst);
    showDone(messenger, 'All data was deleted');
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final state = radar.phoneState;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _Health(radar),
          const PanelHeading('Look and feel'),
          const _Feel(),
          const PanelHeading('Is everything working?'),
          Panel(
            indent: 74,
            children: [
              _Check(
                title: 'Reading new messages',
                isGood: radar.isReading,
                good: 'Works',
                bad: !(state?.canRead ?? false)
                    ? 'Off. Tap to turn on notification access.'
                    : 'Stopped. Tap, then turn Deadline Radar off and on again.',
                onFix: () => radar.phone?.open(PhonePage.access),
              ),
              _Check(
                title: 'Reminders',
                isGood: radar.canRemind,
                good: 'Allowed',
                bad: 'Off. Tap to allow notifications.',
                onFix: () => radar.phone?.open(PhonePage.notifications),
              ),
              _Check(
                title: 'Battery',
                isGood: state?.isBatteryFree ?? false,
                good: 'Android lets the app run',
                bad: 'Android may stop the app. Tap to change that.',
                onFix: () => radar.phone?.open(PhonePage.battery),
              ),
              ListTile(
                leading: const Sign(Icons.checklist),
                title: const Text('Go through the setup'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const SetupScreen()),
              ),
            ],
          ),
          const PanelHeading('Apps to read'),
          Panel(
            children: [
              ListTile(
                leading: const Sign(Icons.apps),
                title: const Text('Choose the apps'),
                subtitle: Text(
                  radar.readApps.isEmpty
                      ? 'None'
                      : {
                          for (final a in radar.readApps)
                            isWhatsApp(a) ? 'WhatsApp' : mailAppName(a),
                        }.join(', '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const AppsScreen()),
              ),
            ],
          ),
          const PanelHeading('Important people'),
          Panel(
            children: [
              ListTile(
                leading: const Sign(Icons.alarm, hue: Hues.coral),
                title: const Text('Wake me for'),
                subtitle: Text(
                  radar.wakes.isEmpty
                      ? 'Ring or vibrate when they write'
                      : radar.wakes.map((w) => w.title).join(', '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const WakeScreen()),
              ),
            ],
          ),
          const PanelHeading('Groups'),
          Panel(
            indent: 74,
            children: [
              for (final group in radar.chats)
                ListTile(
                  leading: const Sign(Icons.chat_outlined),
                  title: Text(group.name),
                  subtitle: Text(
                    !radar.isAppRead(group)
                        ? 'Its app is turned off'
                        : radar.isRead(group)
                        ? 'New messages are kept'
                        : 'New messages are not kept',
                  ),
                  trailing: IconButton(
                    onPressed: () => _remove(context, group),
                    tooltip: 'Remove ${group.name}',
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ListTile(
                leading: const Sign(Icons.playlist_add_check, hue: Hues.sun),
                title: const Text('Choose the groups to read'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const GroupsScreen()),
              ),
              ListTile(
                leading: const Sign(Icons.menu_book_outlined, hue: Hues.sun),
                title: const Text('Your subjects'),
                subtitle: radar.subjects.isEmpty
                    ? const Text('None yet')
                    : Text(radar.subjects.map((s) => s.name).join(', ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const SubjectsScreen()),
              ),
            ],
          ),
          const PanelHeading('Mails and other apps'),
          Panel(
            indent: 74,
            children: [
              ListTile(
                leading: const Sign(Icons.mail_outline, hue: Hues.coral),
                title: const Text('What was listed and left out'),
                subtitle: Text(
                  radar.mailApps.isEmpty
                      ? 'Off'
                      : radar.mailApps.map(mailAppName).join(', '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const MailScreen()),
              ),
              ListTile(
                leading: const Sign(Icons.school_outlined),
                title: const Text('What the app learned'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const LearnedScreen()),
              ),
            ],
          ),
          const PanelHeading('When to remind'),
          const Panel(children: [_Times()]),
          const PanelHeading('Calendar'),
          Panel(
            indent: 74,
            children: [
              ListTile(
                leading: const Sign(
                  Icons.calendar_month_outlined,
                  hue: Hues.sun,
                ),
                title: const Text('Send the deadlines to a calendar'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const CalendarScreen()),
              ),
            ],
          ),
          if (RadarScope.updatesOf(context) case final updates?) ...[
            const PanelHeading('This app'),
            Panel(
              children: [
                ListenableBuilder(
                  listenable: updates,
                  builder: (context, _) => ListTile(
                    leading: const Sign(Icons.system_update_outlined),
                    title: Text('Version ${updates.name}'),
                    subtitle: Text(
                      updates.found == null
                          ? 'Look for a new version'
                          : 'Version ${updates.found!.name} is there',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(context, const UpdateScreen()),
                  ),
                ),
              ],
            ),
          ],
          const PanelHeading('Your data'),
          const PanelNote(
            'All of it is on this phone only. The app uses the internet for one '
            'thing: to look for a new version of itself on GitHub and to '
            'download it. It sends none of your chats, mails or deadlines.',
          ),
          Panel(
            indent: 74,
            children: [
              ListTile(
                leading: const Sign(Icons.save_alt),
                title: const Text('Save a backup'),
                subtitle: const Text('For a new phone, or to be safe'),
                onTap: () => saveBackup(context),
              ),
              ListTile(
                leading: const Sign(
                  Icons.settings_backup_restore,
                  hue: Hues.sun,
                ),
                title: const Text('Restore a backup'),
                onTap: () => restoreBackup(context),
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: scheme.error,
                ),
                title: Text(
                  'Delete all data',
                  style: TextStyle(color: scheme.error),
                ),
                onTap: () => _deleteAll(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// In one glance whether the student can rely on the app.
class _Health extends StatelessWidget {
  final Radar radar;

  const _Health(this.radar);

  @override
  Widget build(BuildContext context) {
    final isGood =
        radar.isReading &&
        radar.canRemind &&
        (radar.phoneState?.isBatteryFree ?? false);
    final ink = isGood ? Colors.white : Hues.coralInk;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isGood ? Hues.pine : Hues.coral,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          Icon(
            isGood ? Icons.verified_user_outlined : Icons.error_outline,
            size: 40,
            color: isGood ? Hues.mint : ink,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isGood ? 'Everything is working' : 'Something needs you',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontSize: 19, color: ink),
                ),
                const SizedBox(height: 2),
                Text(
                  isGood
                      ? 'Your messages stay on this phone'
                      : 'See what is marked below',
                  style: TextStyle(color: ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Light or dark, and whether a touch is felt.
class _Feel extends StatelessWidget {
  const _Feel();

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    return ValueListenableBuilder(
      valueListenable: radar.style,
      builder: (context, style, _) => Panel(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Light or dark',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 10),
                SegmentedButton<Shade>(
                  showSelectedIcon: false,
                  segments: [
                    for (final s in Shade.values)
                      ButtonSegment(
                        value: s,
                        label: Text(s.label, textAlign: TextAlign.center),
                      ),
                  ],
                  selected: {style.shade},
                  onSelectionChanged: (chosen) {
                    Touch.pick();
                    radar.setStyle(style.copyWith(shade: chosen.single));
                  },
                ),
              ],
            ),
          ),
          SwitchRow(
            title: const Text('Touch feedback'),
            subtitle: const Text('A short tick when you mark, swipe or choose'),
            value: style.hasTouch,
            onChanged: (on) {
              radar.setStyle(style.copyWith(hasTouch: on));
              if (!on) return;
              Touch.isOn = true;
              Touch.pick();
            },
          ),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  final String title;
  final bool isGood;
  final String good;
  final String bad;
  final VoidCallback onFix;

  const _Check({
    required this.title,
    required this.isGood,
    required this.good,
    required this.bad,
    required this.onFix,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(
        isGood ? Icons.check_circle : Icons.error,
        color: isGood ? scheme.primary : scheme.error,
      ),
      title: Text(title),
      subtitle: Text(isGood ? good : bad),
      onTap: isGood ? null : onFix,
    );
  }
}

/// The three reminder times, each of which can be turned off.
class _Times extends StatelessWidget {
  const _Times();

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
