import 'package:material_ui/material_ui.dart';

import '../core/wording.dart';
import '../data/radar_store.dart';
import '../ui/scope.dart';

/// What was read in a photo of a notice, to correct and to add.
class PhotoScreen extends StatefulWidget {
  final String text;

  const PhotoScreen(this.text, {super.key});

  @override
  State<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends State<PhotoScreen> {
  late final _text = TextEditingController(text: widget.text);
  String? _groupId;
  bool _isBusy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add(String groupId) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _isBusy = true);
    final found = await RadarScope.of(context).addPhoto(groupId, _text.text);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (found == 0) {
      showDone(messenger, 'Nothing new was found in this text.');
      return;
    }
    navigator.pop();
    showDone(messenger, '${count(found, 'thing')} found in the photo');
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final groups = [...radar.chats, ownGroup];
    final groupId = _groupId ?? groups.first.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Photo of a notice')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            'This is what the app read. Correct a wrong date here. "Tomorrow" '
            'counts from today.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            minLines: 5,
            maxLines: 14,
            decoration: const InputDecoration(
              labelText: 'Text in the photo',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: groupId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Belongs to',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final Group g in groups)
                DropdownMenuItem(
                  value: g.id,
                  child: Text(
                    g.id == ownGroup.id ? 'No group' : g.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() => _groupId = id),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isBusy ? null : () => _add(groupId),
            child: const Text('Look for dates'),
          ),
        ],
      ),
    );
  }
}
