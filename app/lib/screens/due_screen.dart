import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/wording.dart';
import '../data/radar_store.dart';
import '../ui/scope.dart';
import '../ui/touch.dart';
import 'wrong_screens.dart';

/// Adds a deadline, or gives [deadline] another date.
class DueScreen extends StatefulWidget {
  final Deadline? deadline;

  /// What a new one is called at first.
  final String? title;

  const DueScreen({this.deadline, this.title, super.key});

  @override
  State<DueScreen> createState() => _DueScreenState();
}

class _DueScreenState extends State<DueScreen> {
  late final _title = TextEditingController(
    text: widget.deadline?.title ?? widget.title,
  );
  late DateTime? _day = widget.deadline?.due.day;
  late int? _minute = widget.deadline?.due.minuteOfDay;
  String? _groupId;
  bool _isTried = false;
  bool _isSaving = false;

  bool get _isNew => widget.deadline == null;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = RadarScope.of(context).now;
    final today = DateTime(now.year, now.month, now.day);
    final initial = _day ?? today;
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(today) ? initial : today,
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (day != null && mounted) setState(() => _day = day);
  }

  Future<void> _pickTime() async {
    final minute = _minute ?? 17 * 60;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (time != null && mounted) {
      setState(() => _minute = time.hour * 60 + time.minute);
    }
  }

  Future<void> _save() async {
    setState(() => _isTried = true);
    final title = _title.text.trim();
    final day = _day;
    if (_isSaving) return;
    if (title.isEmpty || day == null) {
      Touch.refuse();
      return;
    }
    Touch.done();
    setState(() => _isSaving = true);
    final radar = RadarScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final due = DueDate(day: day, minuteOfDay: _minute);
    final deadline = widget.deadline;
    final groupId =
        deadline?.groupId ??
        _groupId ??
        radar.chats.firstOrNull?.id ??
        ownGroup.id;
    if (deadline == null) {
      await radar.add(groupId, title, due);
    } else if (due != deadline.due) {
      final (:words, :meanings) = due.day == deadline.due.day
          ? (words: const <String>[], meanings: const <String>[])
          : radar.wordsFor(deadline, due.day);
      await radar.setDate(deadline, due);
      if (words.isNotEmpty && mounted) {
        final told = await askForWord(
          context,
          words: words,
          meanings: meanings,
        );
        if (told != null) await radar.teachWord(told.word, told.meaning);
      }
    } else {
      navigator.pop();
      return;
    }
    navigator.pop();
    showDone(
      messenger,
      _isNew ? 'Deadline added' : 'Date changed',
      onUndo: () => radar.takeBack(groupId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final theme = Theme.of(context);
    final day = _day;
    final minute = _minute;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add a deadline' : 'Change the date'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (_isNew)
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'What is due?',
                hintText: 'DBMS assignment 2',
                errorText: _isTried && _title.text.trim().isEmpty
                    ? 'Write what is due'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            )
          else
            Text(_title.text, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _pickDay,
            icon: const Icon(Icons.event_outlined),
            label: Text(day == null ? 'Choose the day' : dayInWords(day, now)),
          ),
          if (_isTried && day == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                'Choose the day it is due',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule),
                  label: Text(
                    minute == null
                        ? 'Add a time (optional)'
                        : timeInWords(minute),
                  ),
                ),
              ),
              if (minute != null)
                IconButton(
                  onPressed: () => setState(() => _minute = null),
                  tooltip: 'Remove the time',
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          if (_isNew && radar.chats.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Which group is it from?', style: theme.textTheme.titleSmall),
            Text(
              'A message there can then move the date.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (id, name) in [
                  for (final g in radar.chats) (g.id, g.name),
                  (ownGroup.id, 'None'),
                ])
                  ChoiceChip(
                    label: Text(name),
                    selected: (_groupId ?? radar.chats.first.id) == id,
                    onSelected: (_) => setState(() => _groupId = id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 32),
          FilledButton(
            onPressed: _isSaving ? null : _save,
            child: Text(_isNew ? 'Add deadline' : 'Save date'),
          ),
        ],
      ),
    );
  }
}
