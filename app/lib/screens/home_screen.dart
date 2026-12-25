import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/home_list.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/radar_store.dart';
import '../ui/scope.dart';
import 'deadline_row.dart';
import 'due_screen.dart';
import 'findings.dart';
import 'import_screen.dart';
import 'question_card.dart';
import 'settings_screen.dart';
import 'setup_screen.dart';
import 'subjects_screen.dart';

/// After how long a new export is suggested.
const _freshDays = 7;

/// After how long without a message the group may be muted.
const _silentDays = 3;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// "Today" may be another day by now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final isEmpty =
        radar.isReady &&
        radar.deadlines.isEmpty &&
        radar.important.isEmpty &&
        radar.unsure.isEmpty;
    final hasRoom =
        MediaQuery.textScalerOf(context).scale(1) <= 1.15 &&
        MediaQuery.sizeOf(context).width >= 400;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deadlines'),
        actions: [
          IconButton(
            onPressed: () => _open(const SubjectsScreen()),
            tooltip: 'Your subjects',
            icon: const Icon(Icons.menu_book_outlined),
          ),
          if (!isEmpty && !hasRoom)
            IconButton(
              onPressed: () => _open(const ImportScreen()),
              tooltip: 'Import chat',
              icon: const Icon(Icons.upload_file_outlined),
            )
          else if (!isEmpty)
            TextButton.icon(
              onPressed: () => _open(const ImportScreen()),
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('Import chat'),
            ),
          IconButton(
            onPressed: () => _open(const SettingsScreen()),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _open(const DueScreen()),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
      body: !radar.isReady
          ? const _Loading()
          : isEmpty && radar.questions.isEmpty
          ? _Empty(
              notes: _Notes(
                radar: radar,
                onSetup: () => _open(const SetupScreen()),
                onSettings: () => _open(const SettingsScreen()),
              ),
              chats: radar.chats,
              onImport: () => _open(const ImportScreen()),
              onAdd: () => _open(const DueScreen()),
              onSetup: radar.isReadingWanted
                  ? null
                  : () => _open(const SetupScreen()),
            )
          : _List(
              radar: radar,
              onUnsure: () => _open(const NotSureScreen()),
              onQuestions: () => _open(const QuestionsScreen()),
              onSetup: () => _open(const SetupScreen()),
              onSettings: () => _open(const SettingsScreen()),
            ),
    );
  }
}

class _List extends StatelessWidget {
  final Radar radar;
  final VoidCallback onQuestions;
  final VoidCallback onSetup;
  final VoidCallback onSettings;
  final VoidCallback onUnsure;

  const _List({
    required this.onUnsure,
    required this.radar,
    required this.onQuestions,
    required this.onSetup,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final now = radar.now;
    final questions = radar.questions;
    final sections = sectionsOf(radar.deadlines, now);
    final isClear =
        sections[Section.overdue]!.isEmpty &&
        sections[Section.nextDays]!.isEmpty;
    return ListView(
      padding: EdgeInsets.only(
        bottom: 96 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _Notes(radar: radar, onSetup: onSetup, onSettings: onSettings),
        if (questions.isNotEmpty) ...[
          _Heading('Needs your answer', count: questions.length),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: QuestionCard(
              key: ValueKey((
                questions.first.groupId,
                questions.first.question.id,
              )),
              asked: questions.first,
              onMore: onQuestions,
            ),
          ),
          if (questions.length > 1)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: onQuestions,
                  child: Text('See all ${questions.length} questions'),
                ),
              ),
            ),
        ],
        if (sections[Section.overdue]!.isNotEmpty) ...[
          _Heading('Overdue', count: sections[Section.overdue]!.length),
          for (final d in sections[Section.overdue]!)
            DeadlineRow(d, key: ValueKey(d.id)),
        ],
        const _Heading('Next 7 days'),
        if (sections[Section.nextDays]!.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              isClear ? 'Nothing due.' : 'Nothing else due.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        for (final d in sections[Section.nextDays]!)
          DeadlineRow(d, key: ValueKey(d.id)),
        if (sections[Section.later]!.isNotEmpty) ...[
          const _Heading('Later'),
          for (final d in sections[Section.later]!)
            DeadlineRow(d, key: ValueKey(d.id)),
        ],
        if (radar.important.isNotEmpty) ...[
          _Heading('Important', count: radar.important.length),
          for (final f in radar.important) FindingRow(f, key: ValueKey(f.id)),
        ],
        const SizedBox(height: 16),
        if (radar.unsure.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.mark_email_unread_outlined),
            title: Text('${count(radar.unsure.length, 'mail')} to check'),
            subtitle: const Text('The app is not sure whether they matter.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onUnsure,
          ),
        for (final (section, name) in const [
          (Section.done, 'Done'),
          (Section.cancelled, 'Cancelled'),
          (Section.earlier, 'More than a week ago'),
        ])
          if (sections[section]!.isNotEmpty)
            _Folded(name: name, deadlines: sections[section]!),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  final int? count;

  const _Heading(this.text, {this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
      child: Semantics(
        header: true,
        child: Text(
          count == null ? text : '$text ($count)',
          style: theme.textTheme.titleLarge,
        ),
      ),
    );
  }
}

class _Folded extends StatelessWidget {
  final String name;
  final List<Deadline> deadlines;

  const _Folded({required this.name, required this.deadlines});

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey(name),
    shape: const Border(),
    title: Text('$name (${deadlines.length})'),
    children: [for (final d in deadlines) DeadlineRow(d, key: ValueKey(d.id))],
  );
}

/// What is wrong, if anything, and how much of each chat the app has seen.
class _Notes extends StatelessWidget {
  final Radar radar;
  final VoidCallback onSetup;
  final VoidCallback onSettings;

  const _Notes({
    required this.radar,
    required this.onSetup,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final now = radar.now;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (radar.failed.isNotEmpty)
          _Banner(
            title:
                'Something went wrong with '
                '${radar.failed.map((g) => g.name).join(', ')}',
            text: 'Its deadlines may be missing or out of date.',
            action: 'Try again',
            onAction: radar.load,
            isBad: true,
          ),
        if (radar.hasStopped)
          _Banner(
            title: 'New messages are not being read',
            text: 'Changed deadlines can be missed until this is fixed.',
            action: 'Fix this',
            onAction: onSettings,
            isBad: true,
          )
        else if (!radar.canRemind && radar.deadlines.isNotEmpty)
          _Banner(
            title: 'Reminders are off',
            text: 'Allow notifications to be reminded of your deadlines.',
            action: 'Fix this',
            onAction: onSettings,
            isBad: true,
          )
        else if (radar.phoneState != null &&
            !radar.isReadingWanted &&
            !radar.isSetupPutOff &&
            radar.chats.isNotEmpty)
          _Banner(
            title: 'Let the app read new messages',
            text: 'Then you hear of a changed date without importing again.',
            action: 'Set it up',
            onAction: onSetup,
            onLater: radar.putOffSetup,
          ),
        for (final group in radar.chats)
          _ChatStatus(
            group: group,
            now: now,
            isRead: radar.isReading && radar.isRead(group),
          ),
      ],
    );
  }
}

/// How much of a chat the app has seen.
class _ChatStatus extends StatelessWidget {
  final Group group;
  final DateTime now;

  /// Whether its new messages come in by themselves.
  final bool isRead;

  const _ChatStatus({
    required this.group,
    required this.now,
    required this.isRead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seen = group.lastSeen;
    final checked = group.checkedTo;
    final isOld = checked == null || daysBetween(checked, now) > _freshDays;
    final silent = seen == null ? 0 : daysBetween(seen, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(group.name, style: theme.textTheme.titleSmall),
          Text(
            [
              if (seen != null) 'Last message ${momentInWords(seen, now)}.',
              if (checked != null)
                'Fully checked up to ${momentInWords(checked, now)}.',
              if (isRead && seen == null)
                'No message seen yet. If that lasts, check the name in the '
                    'settings, and that the group is not muted.',
              if (isRead && silent >= _silentDays)
                'Nothing new for $silent days: is the group muted?',
              if (isOld) 'Import the chat again to be sure nothing is missing.',
            ].join(' '),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Something the student should set right, above the list.
class _Banner extends StatelessWidget {
  final String title;
  final String text;
  final String action;
  final VoidCallback onAction;
  final VoidCallback? onLater;
  final bool isBad;

  const _Banner({
    required this.title,
    required this.text,
    required this.action,
    required this.onAction,
    this.onLater,
    this.isBad = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      decoration: BoxDecoration(
        border: Border.all(
          color: isBad ? scheme.error : scheme.outlineVariant,
          width: isBad ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(text, style: theme.textTheme.bodyMedium),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              children: [
                if (onLater != null)
                  TextButton(onPressed: onLater, child: const Text('Not now')),
                TextButton(
                  onPressed: onAction,
                  style: isBad
                      ? TextButton.styleFrom(foregroundColor: scheme.error)
                      : null,
                  child: Text(action),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      LinearProgressIndicator(),
      Padding(
        padding: EdgeInsets.all(24),
        child: Text('Reading your messages'),
      ),
    ],
  );
}

class _Empty extends StatelessWidget {
  final List<Group> chats;
  final VoidCallback onImport;
  final VoidCallback onAdd;

  /// Null when new messages are read already.
  final VoidCallback? onSetup;

  final Widget notes;

  const _Empty({
    required this.notes,
    required this.chats,
    required this.onImport,
    required this.onAdd,
    required this.onSetup,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
      children: [
        notes,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                chats.isEmpty
                    ? 'Find the deadlines in your class group'
                    : 'No deadlines in ${chats.map((c) => c.name).join(', ')} yet',
                style: text.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(
                'Import the WhatsApp chat and every deadline in it is listed here, '
                'with the latest date for each. Your chat stays on this phone.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Import chat'),
              ),
              const SizedBox(height: 8),
              if (onSetup != null) ...[
                OutlinedButton(
                  onPressed: onSetup,
                  child: const Text('Start with new messages only'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                onPressed: onAdd,
                child: const Text('Add a deadline by hand'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
