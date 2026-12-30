import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../core/wake.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'alarm_tile.dart';
import 'apps_screen.dart';

/// Who and what may wake the student.
class WakeScreen extends StatelessWidget {
  const WakeScreen({super.key});

  void _edit(BuildContext context, [Wake? wake]) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => WakeSheet(wake),
  );

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final state = radar.phoneState;
    return Scaffold(
      appBar: AppBar(title: const Text('Wake me for')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add),
        label: const Text('Add someone'),
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 104 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const PanelNote(
            'A message or mail from them rings or vibrates like an alarm, also '
            'when the phone is silent and you are asleep.',
          ),
          if (state != null && !state.canRead)
            Panel(
              children: [
                ListTile(
                  leading: const Sign(Icons.warning_amber, hue: Hues.coral),
                  title: const Text('Let the app see notifications'),
                  subtitle: const Text('Without that nothing can wake you'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => radar.phone?.open(PhonePage.access),
                ),
              ],
            ),
          if (radar.wakes.isNotEmpty)
            Panel(
              indent: 74,
              children: [
                for (final w in radar.wakes)
                  ListTile(
                    key: ValueKey(w.id),
                    leading: AppIcon(w.app),
                    title: Text(w.title),
                    subtitle: Text(w.says),
                    trailing: Semantics(
                      label: 'Wake me for ${w.title}',
                      child: Switch(
                        value: w.isOn,
                        onChanged: (on) {
                          Touch.pick();
                          radar.setWake(w.turned(on: on, now: radar.now));
                        },
                      ),
                    ),
                    onTap: () => _edit(context, w),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          const PanelNote(
            'It stops by itself after a minute and tries once more five minutes '
            'later. After it called, more messages from the same person stay '
            'quiet for five minutes.',
          ),
          const PanelNote(
            'The message itself is not kept, and not shown on the lock screen. '
            'A muted chat gives no notification, so it cannot wake you.',
          ),
        ],
      ),
    );
  }
}

class WakeSheet extends StatefulWidget {
  final Wake? wake;

  const WakeSheet(this.wake, {super.key});

  @override
  State<WakeSheet> createState() => _WakeSheetState();
}

class _WakeSheetState extends State<WakeSheet> {
  late final _from = TextEditingController(text: widget.wake?.from);
  late final _word = TextEditingController(text: widget.wake?.word);
  late var _app = widget.wake?.app ?? whatsApp;
  late var _how = widget.wake?.how ?? WakeHow.both;
  late List<PhoneApp> _apps = [
    (id: _app, name: widget.wake?.appName ?? 'WhatsApp'),
  ];
  var _isAsked = false;
  var _isEmpty = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isAsked) return;
    _isAsked = true;
    _load();
  }

  /// The usual ones and those the student reads anyway.
  Future<void> _load() async {
    final radar = RadarScope.of(context);
    final all = await radar.phone?.apps() ?? const <PhoneApp>[];
    if (!mounted) return;
    bool isOffered(String id) =>
        suggestedApps.contains(id) ||
        chatApps.contains(id) ||
        radar.readApps.contains(id);
    setState(() {
      _apps = [
        ..._apps,
        for (final a in all)
          if (isOffered(a.id) && a.id != _apps.first.id) a,
      ];
    });
  }

  @override
  void dispose() {
    _from.dispose();
    _word.dispose();
    super.dispose();
  }

  Wake _wake(DateTime now) => Wake(
    id: widget.wake?.id ?? '${now.microsecondsSinceEpoch}',
    app: _app,
    appName: _apps.firstWhere((a) => a.id == _app).name,
    from: _from.text.trim(),
    word: _word.text.trim(),
    how: _how,
    isOn: widget.wake?.isOn ?? true,
    since: now,
  );

  bool _isFilled() {
    final isFilled =
        _from.text.trim().isNotEmpty || _word.text.trim().isNotEmpty;
    if (!isFilled) Touch.refuse();
    setState(() => _isEmpty = !isFilled);
    return isFilled;
  }

  Future<void> _save() async {
    final radar = RadarScope.of(context);
    if (!_isFilled()) return;
    if (!radar.canRemind && !await radar.allowReminders()) return;
    await radar.setWake(_wake(radar.now));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final isMail = mailAppIds.contains(_app);
    final state = radar.phoneState;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 +
            MediaQuery.paddingOf(context).bottom +
            MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Who or what may wake you?', style: text.headlineSmall),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in _apps)
                ChoiceChip(
                  key: ValueKey(a.id),
                  label: Text(a.name),
                  selected: a.id == _app,
                  onSelected: (_) {
                    Touch.pick();
                    setState(() => _app = a.id);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _from,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: isMail ? 'Mail from' : 'Name of the person or group',
              helperMaxLines: 3,
              helperText: isMail
                  ? 'A name in the sender, such as Placement'
                  : 'As in ${_apps.firstWhere((a) => a.id == _app).name}. What a person '
                        'writes in a group does not count.',
              errorText: _isEmpty ? 'Fill in a name or a word' : null,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _word,
            decoration: const InputDecoration(
              labelText: 'Only with this word (if you like)',
              helperText: 'Such as interview or urgent',
            ),
          ),
          const SizedBox(height: 16),
          for (final (how, icon, title, says) in const [
            (
              WakeHow.vibrate,
              Icons.vibration,
              'Vibrate until I stop it',
              'No sound',
            ),
            (
              WakeHow.ring,
              Icons.notifications_active_outlined,
              'Ring',
              'Also when the phone is silent',
            ),
            (
              WakeHow.both,
              Icons.alarm,
              'Ring and vibrate',
              'The surest way to wake up',
            ),
          ])
            AlarmWay(
              icon: icon,
              title: title,
              says: says,
              isOn: _how == how,
              onTap: () {
                Touch.pick();
                setState(() => _how = how);
              },
            ),
          AlarmHints(rings: _how != WakeHow.vibrate, state: state),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              if (_isFilled()) radar.tryWake(_wake(radar.now));
            },
            icon: const Icon(Icons.play_arrow),
            label: const Text('Try it now'),
          ),
          const SizedBox(height: 10),
          FilledButton(onPressed: _save, child: const Text('Save')),
          if (widget.wake case final wake?)
            TextButton(
              onPressed: () {
                radar.removeWake(wake.id);
                Navigator.of(context).pop();
              },
              child: const Text('Remove'),
            ),
        ],
      ),
    );
  }
}
