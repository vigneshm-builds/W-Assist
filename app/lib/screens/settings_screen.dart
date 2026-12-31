import 'package:material_ui/material_ui.dart';

import '../core/radar.dart';
import '../core/style.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'backup.dart';
import 'calendar_screen.dart';
import 'history_tab.dart';
import 'setup_screen.dart';
import 'update_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _deleteAll(BuildContext context) async {
    final radar = RadarScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final isSure = await confirm(
      context,
      title: 'Delete all data?',
      text:
          'Every message, mail, deadline, group, subject and setting in this app is '
          'deleted, with the reminders and the notification history. This cannot be undone. Your '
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
          const PanelHeading('Notification history'),
          const _History(),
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

/// Whether the notifications of all apps are kept, how long and of which.
class _History extends StatefulWidget {
  const _History();

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) RadarScope.of(context).past.load();
    });
  }

  Future<void> _set(bool isOn) async {
    final book = RadarScope.of(context).past;
    if (!isOn) {
      final isSure = await confirm(
        context,
        title: 'Turn the history off?',
        text: 'All notifications that were kept are deleted from this app.',
        action: 'Turn off',
      );
      if (!isSure) return;
    }
    await book.choose(isOn: isOn);
  }

  @override
  Widget build(BuildContext context) {
    final book = RadarScope.of(context).past;
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) => Panel(
        children: [
          SwitchRow(
            title: const Text('Keep all notifications'),
            subtitle: Text(
              book.isOn
                  ? 'Deleted by themselves after ${book.choice.days} days'
                  : 'Off. Only what you chose is read',
            ),
            value: book.isOn,
            onChanged: _set,
          ),
          if (book.isOn) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: DaysChoice(
                days: book.choice.days,
                onChanged: (days) => book.choose(days: days),
              ),
            ),
            ListTile(
              title: const Text('Leave some apps out'),
              subtitle: Text(
                book.choice.off.isEmpty
                    ? 'None left out'
                    : '${count(book.choice.off.length, 'app')} left out',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => const PastApps())),
            ),
          ],
        ],
      ),
    );
  }
}
