import 'package:material_ui/material_ui.dart';

import '../core/radar.dart';
import '../core/share.dart';
import '../data/radar_store.dart';
import '../ui/scope.dart';

/// The deadlines of a group as a message, which the student checks and sends.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key});

  /// The groups that have something to share.
  static List<Group> groupsOf(Radar radar) => [
    for (final g in radar.chats)
      if (toShare(radar.deadlines, g.id, radar.now).isNotEmpty) g,
  ];

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _text = TextEditingController();
  String? _groupId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The text stays as the student has it, whatever the list does meanwhile.
    if (_groupId != null) return;
    final radar = RadarScope.of(context);
    final first = ShareScreen.groupsOf(radar).firstOrNull;
    if (first != null) _write(radar, first.id);
  }

  void _write(Radar radar, String groupId) {
    _groupId = groupId;
    _text.text = shareText(
      toShare(radar.deadlines, groupId, radar.now),
      radar.now,
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    final isOpen =
        await RadarScope.of(context).phone?.shareText(_text.text.trim()) ??
        false;
    if (!isOpen) showDone(messenger, 'No app on this phone can send it.');
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final groups = ShareScreen.groupsOf(radar);
    return Scaffold(
      appBar: AppBar(title: const Text('Share with class')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            'Check it and change what you like. Then choose WhatsApp and the '
            'group: nothing is sent before you do.',
            style: text.bodyLarge,
          ),
          if (groups.length > 1) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final g in groups)
                  ChoiceChip(
                    label: Text(g.name),
                    selected: g.id == _groupId,
                    onSelected: (_) => setState(() => _write(radar, g.id)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            minLines: 6,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Message',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => FilledButton.icon(
              onPressed: _text.text.trim().isEmpty ? null : _send,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Choose where to send it'),
            ),
          ),
        ],
      ),
    );
  }
}
