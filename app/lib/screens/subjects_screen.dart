import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/scope.dart';
import '../ui/touch.dart';

/// The student's subjects and the short names the group uses for them.
class SubjectsScreen extends StatefulWidget {
  const SubjectsScreen({super.key});

  @override
  State<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends State<SubjectsScreen> {
  final _name = TextEditingController();
  final _short = TextEditingController();
  final _nameFocus = FocusNode();
  String? _problem;
  bool _isBusy = false;

  @override
  void dispose() {
    _name.dispose();
    _short.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _save(List<Subject> subjects) async {
    final radar = RadarScope.of(context);
    setState(() => _isBusy = true);
    await radar.setSubjects(subjects);
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _add() async {
    final subjects = RadarScope.of(context).subjects;
    final name = _name.text.trim();
    final short = [
      for (final part in _short.text.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final taken = {
      for (final s in subjects)
        for (final n in [s.name, ...s.aliases]) n.toLowerCase(): s.name,
    };
    final clash = [
      name,
      ...short,
    ].where((n) => taken.containsKey(n.toLowerCase())).firstOrNull;
    if (name.isEmpty || clash != null) {
      Touch.refuse();
      setState(
        () => _problem = clash == null
            ? 'Write the name of the subject'
            : '$clash is already used for ${taken[clash.toLowerCase()]}',
      );
      return;
    }
    setState(() => _problem = null);
    _name.clear();
    _short.clear();
    await _save([...subjects, Subject(name: name, aliases: short)]);
    if (mounted) _nameFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final subjects = radar.subjects;
    final found = radar.foundSubjects;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Your subjects')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            'With these the app can tell which subject a message is about, '
            'also when the group uses a short name.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            focusNode: _nameFocus,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Subject',
              hintText: 'Data Structures',
              errorText: _problem,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _short,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            decoration: const InputDecoration(
              labelText: 'Short names (optional)',
              hintText: 'DS, DSA',
              helperText: 'Put a comma between them',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _isBusy ? null : _add,
            child: const Text('Add subject'),
          ),
          if (found.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text('Found in your chats', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Tap the ones that are subjects.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final name in found)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: Text(name),
                    onPressed: _isBusy
                        ? null
                        : () => _save([
                            ...subjects,
                            Subject(name: name, aliases: const []),
                          ]),
                  ),
              ],
            ),
          ],
          if (subjects.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text('Subjects', style: theme.textTheme.titleLarge),
            for (final subject in subjects)
              ListTile(
                key: ValueKey(subject.name),
                contentPadding: EdgeInsets.zero,
                title: Text(subject.name),
                subtitle: subject.aliases.isEmpty
                    ? null
                    : Text(subject.aliases.join(', ')),
                trailing: IconButton(
                  onPressed: _isBusy
                      ? null
                      : () => _save([
                          for (final s in subjects)
                            if (s != subject) s,
                        ]),
                  tooltip: 'Remove ${subject.name}',
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
