import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/home_list.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/radar_store.dart';
import '../ui/scope.dart';
import 'deadline_row.dart';
import 'due_screen.dart';
import 'import_screen.dart';
import 'question_card.dart';
import 'subjects_screen.dart';

/// After how long a new export is suggested.
const _freshDays = 7;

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
    final isEmpty = radar.isReady && radar.deadlines.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deadlines'),
        actions: [
          IconButton(
            onPressed: () => _open(const SubjectsScreen()),
            tooltip: 'Your subjects',
            icon: const Icon(Icons.menu_book_outlined),
          ),
          if (!isEmpty && MediaQuery.textScalerOf(context).scale(1) > 1.3)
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
          const SizedBox(width: 8),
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
              chats: radar.chats,
              onImport: () => _open(const ImportScreen()),
              onAdd: () => _open(const DueScreen()),
            )
          : _List(
              radar: radar,
              onQuestions: () => _open(const QuestionsScreen()),
            ),
    );
  }
}

class _List extends StatelessWidget {
  final Radar radar;
  final VoidCallback onQuestions;

  const _List({required this.radar, required this.onQuestions});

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
        for (final group in radar.chats) _ChatStatus(group: group, now: now),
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
        const SizedBox(height: 16),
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

/// How much of a chat the app has seen.
class _ChatStatus extends StatelessWidget {
  final Group group;
  final DateTime now;

  const _ChatStatus({required this.group, required this.now});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seen = group.lastSeen;
    final checked = group.checkedTo;
    final isOld = checked == null || daysBetween(checked, now) > _freshDays;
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

  const _Empty({
    required this.chats,
    required this.onImport,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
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
        OutlinedButton(
          onPressed: onAdd,
          child: const Text('Add a deadline by hand'),
        ),
      ],
    );
  }
}
