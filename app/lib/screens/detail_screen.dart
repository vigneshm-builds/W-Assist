import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/home_list.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../ui/category_look.dart';
import '../ui/date_leaf.dart';
import '../ui/mail_text.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import 'deadline_row.dart';
import 'due_screen.dart';
import 'findings.dart';
import 'question_card.dart';
import 'reminders_tile.dart';
import 'wrong_screens.dart';

class DetailScreen extends StatelessWidget {
  final String id;

  const DetailScreen(this.id, {super.key});

  Future<void> _do(
    BuildContext context,
    Radar radar,
    Deadline d,
    String done,
    Future<void> Function() edit, {
    bool closes = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (closes) Navigator.of(context).pop();
    await edit();
    showDone(messenger, done, onUndo: () => radar.takeBack(d.groupId));
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final d = radar.deadline(id);
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This is no longer in your list.')),
      );
    }
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final isOpen = d.status == DeadlineStatus.open;
    final isMail = isMailGroup(d.groupId);
    final sender = d.history.firstOrNull?.sender ?? '';
    final change = undoable(d);
    final category = radar.categoryOfDeadline(d);
    final warning = warningFor(d, now);
    final questions = [
      for (final asked in radar.questions)
        // Not those that only might be about it.
        if (asked.about.length == 1 && asked.about.single.id == d.id) asked,
    ];
    void remove() => _do(
      context,
      radar,
      d,
      'Removed from your list',
      () => radar.dismiss(d),
      closes: true,
    );
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Panel(
            margin: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateLeaf(
                      day: d.due.day,
                      isUrgent: isUrgent(d, now),
                      isOver: isOver(d, now),
                      size: 84,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              titleInWords(d.title),
                              style: text.headlineSmall,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (!isOpen)
                            Text('Cancelled', style: text.titleMedium),
                          DueLine(d, style: text.bodyLarge),
                          if (warning != null) ...[
                            const SizedBox(height: 4),
                            WarningLine(warning),
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              CategoryIcon(category, size: 28),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  radar.sourceName(d.groupId).isEmpty
                                      ? category.label
                                      : '${category.label} in '
                                            '${radar.sourceName(d.groupId)}',
                                  style: text.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (isOpen && !d.ticked) RemindersTile(d),
            ],
          ),
          const SizedBox(height: 16),
          for (final asked in questions) ...[
            QuestionCard(key: ValueKey(asked.question.id), asked: asked),
            const SizedBox(height: 16),
          ],
          if (isOpen) ...[
            FilledButton.icon(
              onPressed: () => _do(
                context,
                radar,
                d,
                d.ticked ? 'Back on your list' : 'Marked as done',
                () => radar.tick(d, !d.ticked),
              ),
              icon: Icon(d.ticked ? Icons.undo : Icons.check),
              label: Text(d.ticked ? 'Not done yet' : 'Mark as done'),
            ),
            const SizedBox(height: 12),
          ],
          if (isOpen || change != null || isMail)
            Panel(
              margin: EdgeInsets.zero,
              indent: 56,
              children: [
                if (isOpen)
                  ListTile(
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('Change the date'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DueScreen(deadline: d),
                      ),
                    ),
                  ),
                if (change != null)
                  ListTile(
                    leading: const Icon(Icons.undo),
                    title: Text(
                      change.to == null
                          ? 'Undo: it is not cancelled'
                          : 'Undo: back to ${dueInWords(change.from!, now)}',
                    ),
                    onTap: () => _do(
                      context,
                      radar,
                      d,
                      'Back to ${dueInWords(change.from!, now)}',
                      () => radar.undo(d, change),
                    ),
                  ),
                if (isMail) OpenMail(d.groupId),
                if (isMail)
                  NeverTile(sender, onDone: () => Navigator.of(context).pop()),
                if (isOpen)
                  WrongTile(
                    deadline: d,
                    mail: isMail
                        ? d.messageIds
                              .map((m) => radar.message(d.groupId, m))
                              .nonNulls
                              .firstOrNull
                        : null,
                    onNone: isMail ? null : remove,
                  ),
                if (isOpen && isMail)
                  ListTile(
                    leading: const Icon(Icons.close),
                    iconColor: theme.colorScheme.error,
                    textColor: theme.colorScheme.error,
                    title: const Text('Not important'),
                    onTap: remove,
                  ),
              ],
            ),
          PanelHeading(
            isMail ? 'What the mail said' : 'What the group said',
            inset: 16,
          ),
          Panel(
            margin: EdgeInsets.zero,
            children: [
              for (final entry in d.history.reversed)
                _Said(
                  entry: entry,
                  message: radar.message(d.groupId, entry.messageId),
                  now: now,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One message, or one edit of the student, and what it did.
class _Said extends StatelessWidget {
  final HistoryEntry entry;
  final ChatMessage? message;
  final DateTime now;

  const _Said({required this.entry, required this.message, required this.now});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final quiet = text.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final isOwn = entry.messageId.isEmpty;
    final from = entry.from;
    final to = entry.to;
    final effect = switch ((from, to)) {
      (_, null) => 'Cancelled',
      (null, final due?) => 'Due ${dueInWords(due, now)}',
      (final a?, final b?) when a == b => 'Still ${dueInWords(b, now)}',
      (final a?, final b?) =>
        'Moved from ${dueInWords(a, now)} to ${dueInWords(b, now)}',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(effect, style: text.titleSmall),
          if (message case final said? when !isOwn) ...[
            const SizedBox(height: 2),
            if (isMailGroup(said.groupId))
              MailText(said)
            else
              Text(
                said.deleted ? 'Deleted in WhatsApp' : '“${said.text.trim()}”',
                style: text.bodyLarge,
              ),
          ],
          const SizedBox(height: 2),
          Text(
            '${isOwn ? 'You' : entry.sender}, ${momentInWords(entry.at, now)}',
            style: quiet,
          ),
        ],
      ),
    );
  }
}
