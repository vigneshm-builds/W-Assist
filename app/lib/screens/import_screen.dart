import 'package:deadline_engine/deadline_engine.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/changes.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/chat_files.dart';
import '../ui/date_leaf.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import 'subjects_screen.dart';

/// Pick an export, say which group it is, then see what it changed.
class ImportScreen extends StatefulWidget {
  /// A file shared from WhatsApp, or null to let the student pick one.
  final RawFile? file;

  const ImportScreen({this.file, super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _name = TextEditingController();
  ChatFile? _file;

  /// Null for a group that is not in the app yet.
  String? _groupId;
  bool? _dayFirst;
  String? _problem;
  String? _busy;
  Imported? _result;

  @override
  void initState() {
    super.initState();
    if (widget.file case final file?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _read(file));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = RadarScope.filesOf(context);
    try {
      final file = await files.pick();
      if (file != null && mounted) await _read(file);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _problem = e.message ?? 'The file could not be opened.');
      }
    }
  }

  Future<void> _read(RawFile raw) async {
    final radar = RadarScope.of(context);
    setState(() {
      _busy = 'Reading the chat';
      _problem = null;
    });
    try {
      final file = await radar.read(raw.name, raw.bytes);
      if (!mounted) return;
      final name = file.groupName;
      setState(() {
        _file = file;
        _dayFirst = null;
        _groupId =
            (radar.chats.where((g) => g.name == name).firstOrNull ??
                    radar.chats
                        .where((g) => isSameGroup(name, g.name))
                        .firstOrNull)
                ?.id;
        _name.text = name ?? '';
      });
    } on ExportFormatException catch (e) {
      if (mounted) {
        setState(
          () => _problem =
              '${e.message} Export the chat from WhatsApp and pick that file. '
              'Nothing was changed.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _import(ChatFile file) async {
    final radar = RadarScope.of(context);
    setState(() => _busy = 'Looking for deadlines');
    try {
      final id = _groupId ?? await radar.chooseGroup(_name.text.trim());
      final result = await radar.import(file, id, dayFirst: _dayFirst);
      if (mounted) setState(() => _result = result);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy;
    final result = _result;
    final file = _file;
    return PopScope(
      canPop: busy == null,
      child: Scaffold(
        appBar: AppBar(
          title: Text(result == null ? 'Import chat' : 'Chat imported'),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: busy != null
              ? [
                  const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(busy),
                ]
              : result != null
              ? _summary(result)
              : file != null
              ? _confirm(file)
              : _howTo(),
        ),
      ),
    );
  }

  List<Widget> _howTo() {
    final theme = Theme.of(context);
    return [
      if (_problem case final problem?) ...[
        _Problem(problem),
        const SizedBox(height: 24),
      ],
      Text('In WhatsApp', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      for (final (i, step) in const [
        'Open the class group.',
        'Tap the three dots, More, then Export chat.',
        'Choose Without media.',
        'Pick Deadline Radar. If it is not there, save the file and choose it '
            'below.',
      ].indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const [Hues.mint, Hues.sun, Hues.mint, Hues.coral][i],
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${i + 1}',
                  textScaler: TextScaler.noScaling,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Hues.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(step, style: theme.textTheme.bodyLarge)),
            ],
          ),
        ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: _pick,
        icon: const Icon(Icons.folder_open_outlined),
        label: const Text('Choose the file'),
      ),
      const SizedBox(height: 12),
      Text(
        'The chat stays on this phone. The app sends it nowhere.',
        style: theme.textTheme.bodyMedium,
      ),
    ];
  }

  List<Widget> _confirm(ChatFile file) {
    final radar = RadarScope.of(context);
    final theme = Theme.of(context);
    final now = radar.now;
    final chats = radar.chats;
    final chosen = chats.where((g) => g.id == _groupId).firstOrNull;
    final name = file.groupName;
    final isOther = chosen != null && name != null && chosen.name != name;
    final canImport =
        (chosen != null || _name.text.trim().isNotEmpty) &&
        (!file.dayOrderUnclear || _dayFirst != null);
    return [
      Text(
        '${count(file.messages, 'message')} from '
        '${dayInWords(file.first, now)} to ${dayInWords(file.last, now)}',
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 24),
      Text('Which group is this?', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      if (chats.isNotEmpty)
        RadioGroup<String?>(
          groupValue: _groupId,
          onChanged: (id) => setState(() => _groupId = id),
          child: Column(
            children: [
              for (final group in chats)
                RadioListTile<String?>(
                  value: group.id,
                  contentPadding: EdgeInsets.zero,
                  title: Text(group.name),
                ),
              const RadioListTile<String?>(
                value: null,
                contentPadding: EdgeInsets.zero,
                title: Text('Another group'),
              ),
            ],
          ),
        ),
      if (chosen == null) ...[
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Group name',
            helperText: 'As it is written in WhatsApp',
          ),
        ),
      ],
      if (isOther) ...[
        const SizedBox(height: 8),
        _Problem(
          'This file is from $name, not ${chosen.name}. Its deadlines would '
          'be mixed.',
        ),
      ],
      if (file.dayOrderUnclear) ...[
        const SizedBox(height: 24),
        Text(
          'Which day did this chat start?',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        const Text('The file writes dates in a way that can mean two days.'),
        RadioGroup<bool>(
          groupValue: _dayFirst,
          onChanged: (value) => setState(() => _dayFirst = value),
          child: Column(
            children: [
              for (final isDayFirst in const [true, false])
                RadioListTile<bool>(
                  value: isDayFirst,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_firstDay(file, isDayFirst, now)),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 24),
      Text('Your subjects', style: theme.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(
        radar.subjects.isEmpty
            ? 'Enter them first, so that the deadlines of two subjects are not '
                  'mixed up.'
            : radar.subjects.map((s) => s.name).join(', '),
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const SubjectsScreen())),
        icon: const Icon(Icons.menu_book_outlined),
        label: Text(
          radar.subjects.isEmpty ? 'Enter my subjects' : 'Change my subjects',
        ),
      ),
      const SizedBox(height: 32),
      FilledButton(
        onPressed: canImport ? () => _import(file) : null,
        child: Text(
          isOther ? 'Import into ${chosen.name} anyway' : 'Import chat',
        ),
      ),
    ];
  }

  static String _firstDay(ChatFile file, bool isDayFirst, DateTime now) =>
      dayInWords(isDayFirst ? file.firstDayFirst : file.firstMonthFirst, now);

  List<Widget> _summary(Imported result) {
    final now = RadarScope.of(context).now;
    final theme = Theme.of(context);
    final questions = RadarScope.of(context).questions.length;
    final isSame = result.changes.isEmpty && result.missed.isEmpty;
    return [
      Text(
        isSame
            ? 'Your deadlines are already up to date.'
            : count(
                result.changes.length + result.missed.length,
                'change to your deadlines',
                'changes to your deadlines',
              ),
        style: theme.textTheme.headlineSmall,
      ),
      const SizedBox(height: 4),
      Text('${count(result.added, 'new message')} read.'),
      const SizedBox(height: 16),
      for (final m in result.missed)
        _ChangeRow(
          title: titleInWords(m.deadline.title),
          day: m.said.day,
          isUrgent: true,
          text:
              '${m.sender} said ${dueInWords(m.said, now)}. You set '
              '${dueInWords(m.deadline.due, now)}: check which is right',
        ),
      for (final c in result.changes)
        _ChangeRow(
          title: titleInWords(c.title),
          day: (c.after ?? c.before!).day,
          isUrgent: c.kind == ChangeKind.earlier,
          isOver:
              c.kind == ChangeKind.cancelled || c.kind == ChangeKind.removed,
          text: changeInWords(c, now),
        ),
      if (questions > 0) ...[
        const SizedBox(height: 16),
        Text(
          '${count(questions, 'question')} for you on the deadlines screen.',
          style: theme.textTheme.bodyLarge,
        ),
      ],
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('See my deadlines'),
      ),
    ];
  }
}

String changeInWords(Change c, DateTime now) {
  String day(DueDate? due) => dueInWords(due!, now);
  return switch (c.kind) {
    ChangeKind.earlier =>
      'Earlier than before: ${day(c.after)}, was ${day(c.before)}',
    ChangeKind.later => 'Moved to ${day(c.after)}, was ${day(c.before)}',
    ChangeKind.added => 'New, due ${day(c.after)}',
    ChangeKind.restored => 'On again, due ${day(c.after)}',
    ChangeKind.cancelled => 'Cancelled, was due ${day(c.before)}',
    ChangeKind.removed => 'No longer a deadline, was due ${day(c.before)}',
  };
}

class _ChangeRow extends StatelessWidget {
  final String title;
  final String text;
  final DateTime day;
  final bool isUrgent;
  final bool isOver;

  const _ChangeRow({
    required this.title,
    required this.text,
    required this.day,
    this.isUrgent = false,
    this.isOver = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          DateLeaf(day: day, isUrgent: isUrgent, isOver: isOver),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                Text(text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  final String text;

  const _Problem(this.text);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(text, style: TextStyle(color: colors.onErrorContainer)),
        ),
      ),
    );
  }
}
