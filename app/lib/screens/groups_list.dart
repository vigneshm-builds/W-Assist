import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../core/mail.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';

/// The groups that can be read, each with a switch.
class GroupsList extends StatefulWidget {
  const GroupsList({super.key});

  @override
  State<GroupsList> createState() => _GroupsListState();
}

class _GroupsListState extends State<GroupsList> with WidgetsBindingObserver {
  final _name = TextEditingController();
  List<String> _seen = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
      ..addObserver(this)
      ..addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _name.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _look();
  }

  Future<void> _look() async {
    final names = await RadarScope.of(context).phone?.groupNames();
    if (mounted && names != null) setState(() => _seen = names);
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    _name.clear();
    await RadarScope.of(context).addGroup(name);
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final shown = [
      for (final group in radar.chats)
        if (radar.isAppRead(group)) group,
    ];
    final known = {
      for (final group in radar.chats)
        isAppChat(group.id) ? group.id : group.name,
    };
    final others = [
      for (final name in _seen)
        if (!known.contains(name) &&
            (isAppChat(name)
                ? radar.readApps.contains(appChat(name).app)
                : radar.readApps.contains(whatsApp)))
          name,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in shown)
          SwitchRow(
            contentPadding: EdgeInsets.zero,
            title: Text(group.name),
            subtitle: isAppChat(group.id)
                ? Text(mailAppName(appOf(group)))
                : null,
            value: radar.isRead(group),
            onChanged: (on) => radar.setRead(group, on),
          ),
        for (final name in others)
          SwitchRow(
            contentPadding: EdgeInsets.zero,
            title: Text(isAppChat(name) ? appChat(name).name : name),
            subtitle: isAppChat(name)
                ? Text(mailAppName(appChat(name).app))
                : null,
            value: false,
            onChanged: (_) =>
                isAppChat(name) ? radar.addAppChat(name) : radar.addGroup(name),
          ),
        const SizedBox(height: 8),
        Text(
          others.isEmpty && known.isEmpty
              ? 'A group or chat shows up here when its next message comes in. '
                    'Or enter the name of a group exactly as in WhatsApp.'
              : 'Not in the list? Enter its name exactly as in WhatsApp.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            labelText: 'Name of the group',
            suffixIcon: IconButton(
              onPressed: _add,
              tooltip: 'Add this group',
              icon: const Icon(Icons.add),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Do not mute these groups', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          'WhatsApp shows no notification for a muted group, so the app cannot '
          'see its messages. The same goes for messages that come in while you '
          'have the chat open. Import the chat now and then to be sure that '
          'nothing is missing.',
          style: text.bodyLarge,
        ),
      ],
    );
  }
}
