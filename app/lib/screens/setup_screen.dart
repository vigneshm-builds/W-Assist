import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../data/phone.dart';
import '../ui/scope.dart';
import 'apps_screen.dart';
import 'groups_list.dart';
import 'subjects_screen.dart';

enum _Step { apps, reminders, access, groups, subjects, battery }

/// What the app needs to work by itself, one thing on each page.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  _Step _step = _Step.values.first;

  /// What is lit up on the first page. Nothing is read before "Next".
  Set<String>? _picked;
  final _names = <String, PhoneApp>{};

  /// Whether it is known which apps are there. Before that nothing is kept.
  bool _isListed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_picked != null) return;
    final radar = RadarScope.of(context);
    final isNew = radar.chats.isEmpty && radar.mailApps.isEmpty;
    _picked = isNew ? {...suggestedApps} : radar.readApps;
    _list();
  }

  Future<void> _list() async {
    final apps = await RadarScope.of(context).phone?.apps();
    if (!mounted) return;
    setState(() {
      _isListed = true;
      if (apps == null) return;
      _names.addAll({for (final a in apps) a.id: a});
      _picked!.removeWhere((id) => !_names.containsKey(id));
    });
  }

  void _pick(PhoneApp app, bool isOn) => setState(() {
    _names[app.id] = app;
    final all = isWhatsApp(app.id)
        ? whatsApps.where(_names.containsKey)
        : [app.id];
    isOn ? _picked!.addAll(all) : _picked!.removeAll(all.toList());
  });

  Future<void> _keepApps() async {
    final radar = RadarScope.of(context);
    final picked = {..._picked!};
    final before = radar.readApps;
    final hasWhatsApp = picked.any(isWhatsApp);
    // Without WhatsApp on the phone there was no card to turn it off with.
    if (_names.keys.any(isWhatsApp) && hasWhatsApp != before.any(isWhatsApp)) {
      await radar.setApp((id: whatsApp, name: 'WhatsApp'), hasWhatsApp);
    }
    for (final id in {...before, ...picked}) {
      final isOn = picked.contains(id);
      if (isWhatsApp(id) || isOn == before.contains(id)) continue;
      await radar.setApp(_names[id] ?? (id: id, name: id), isOn);
    }
  }

  void _go(int by) {
    if (_step == _Step.apps && by > 0) _keepApps();
    final next = _step.index + by;
    if (next < 0 || next == _Step.values.length) {
      Navigator.of(context).pop();
    } else {
      setState(() => _step = _Step.values[next]);
    }
  }

  Future<void> _allowReminders() async {
    final radar = RadarScope.of(context);
    final isAllowed = await radar.notices?.alerts.ask() ?? false;
    if (!isAllowed) await radar.phone?.open(PhonePage.notifications);
    await radar.check();
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final state = radar.phoneState;
    final canRead = state?.canRead ?? false;
    final isLast = _step == _Step.values.last;
    final isDone = switch (_step) {
      _Step.apps => _picked!.isNotEmpty,
      _Step.reminders => radar.canRemind,
      _Step.access => canRead,
      _Step.groups => radar.chats.any(radar.isRead),
      _Step.subjects => radar.subjects.isNotEmpty,
      _Step.battery => state?.isBatteryFree ?? false,
    };
    final next = isLast
        ? 'Finish'
        : isDone
        ? 'Next'
        : 'Skip for now';
    return PopScope(
      canPop: _step.index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(-1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Step ${_step.index + 1} of ${_Step.values.length}'),
        ),
        body: ListView(
          key: ValueKey(_step),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: switch (_step) {
            _Step.apps => [
              const _Title('What should it listen to?'),
              const _Text(
                'Only the apps you light up. All others are dropped unread. '
                'You can change this any time under Sources, and turn on '
                'History to keep the notifications of all apps for a week.',
              ),
              const SizedBox(height: 4),
              AppsGrid(chosen: _picked!, onChanged: _pick),
            ],
            _Step.reminders => [
              const _Title('Allow reminders'),
              const _Text(
                'You are reminded the evening before something is due, and '
                'again on the day. Android needs your permission for that.',
              ),
              if (isDone)
                const _Done('Reminders are allowed')
              else
                _Button('Allow reminders', _allowReminders),
              const _Text(
                'While Do Not Disturb is on, reminders make no sound.',
              ),
            ],
            _Step.access => [
              const _Title('Let the app read new messages'),
              const _Text(
                'Your apps show a notification for each message. With '
                'notification access the app sees a changed date at once, '
                'also when it is closed.',
              ),
              const _Text(
                'It keeps only what comes from the apps, groups and chats you '
                'choose, and that '
                'never leaves this phone. The internet is only used to look '
                'for a new version of the app.',
              ),
              if (isDone)
                const _Done('The app can read new messages')
              else ...[
                _Button(
                  'Open notification access',
                  () => radar.phone?.open(PhonePage.access),
                ),
                const _Text('Turn on Deadline Radar there, then come back.'),
                const SizedBox(height: 8),
                ExpansionTile(
                  title: const Text('It says “Restricted setting”'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 16),
                  shape: const Border(),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Text(
                      'Android does this for apps that are not from a store. '
                      'In the app info, tap the three dots at the top and then '
                      '“Allow restricted settings”. After that, turn on '
                      'notification access. The names differ a little between '
                      'phones.',
                    ),
                    _Button(
                      'Open app info',
                      () => radar.phone?.open(PhonePage.appInfo),
                      isMain: false,
                    ),
                  ],
                ),
              ],
            ],
            _Step.groups => [
              const _Title('Choose the groups to read'),
              const GroupsList(),
            ],
            _Step.subjects => [
              const _Title('Enter your subjects'),
              const _Text(
                'With your subjects and their short names, such as DS for '
                'Data Structures, the app can tell which one a message is '
                'about.',
              ),
              if (isDone) _Done(radar.subjects.map((s) => s.name).join(', ')),
              _Button(
                isDone ? 'Change my subjects' : 'Enter my subjects',
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SubjectsScreen(),
                  ),
                ),
                isMain: !isDone,
              ),
            ],
            _Step.battery => [
              const _Title('Keep it running'),
              const _Text(
                'To save battery, Android can stop apps that you have not '
                'opened for a while. Then changed dates and reminders come '
                'late or not at all.',
              ),
              if (isDone)
                const _Done('Android lets the app run')
              else ...[
                _Button(
                  'Open battery settings',
                  () => radar.phone?.open(PhonePage.battery),
                ),
                const _Text(
                  'Find Deadline Radar in the list of all apps and choose '
                  '“Don’t optimise” or “Unrestricted”.',
                ),
              ],
              if (batteryHint(state?.brand ?? '') case final hint?) ...[
                _Text(hint),
                _Button(
                  'Open app info',
                  () => radar.phone?.open(PhonePage.appInfo),
                  isMain: false,
                ),
              ],
            ],
          },
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: isDone || isLast
                ? FilledButton(
                    onPressed: _step == _Step.apps && !_isListed
                        ? null
                        : () => _go(1),
                    child: Text(next),
                  )
                : OutlinedButton(onPressed: () => _go(1), child: Text(next)),
          ),
        ),
      ),
    );
  }
}

/// Where some makers stop apps with settings of their own.
String? batteryHint(String brand) => switch (brand.toLowerCase()) {
  'samsung' =>
    'On Samsung phones, also add it under Battery > Background usage limits > '
        'Never sleeping apps.',
  'xiaomi' || 'redmi' || 'poco' =>
    'On Xiaomi, Redmi and Poco phones, also turn on Autostart in the app '
        'info, and set its battery saver to “No restrictions”.',
  'oppo' || 'realme' || 'oneplus' =>
    'On Oppo, Realme and OnePlus phones, also allow auto launch and background '
        'activity under Battery usage in the app info.',
  'vivo' || 'iqoo' =>
    'On Vivo and iQOO phones, also allow Autostart and high background power '
        'use for it.',
  'huawei' || 'honor' =>
    'On Huawei and Honor phones, also set App launch for it to “Manage '
        'manually” and allow all three.',
  _ => null,
};

class _Title extends StatelessWidget {
  final String text;

  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
    ),
  );
}

class _Text extends StatelessWidget {
  final String text;

  const _Text(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
  );
}

class _Done extends StatelessWidget {
  final String text;

  const _Done(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.titleMedium)),
        ],
      ),
    );
  }
}

class _Button extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final bool isMain;

  const _Button(this.text, this.onPressed, {this.isMain = true});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: SizedBox(
      width: double.infinity,
      child: isMain
          ? FilledButton(onPressed: onPressed, child: Text(text))
          : OutlinedButton(onPressed: onPressed, child: Text(text)),
    ),
  );
}
