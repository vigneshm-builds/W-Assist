import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/category.dart';
import '../core/home_list.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../ui/category_look.dart';
import '../ui/mail_text.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'deadline_row.dart';
import 'due_screen.dart';
import 'findings.dart';
import 'question_card.dart';
import 'alarm_tile.dart';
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
    final over = isOver(d, now);
    final hue = over
        ? theme.colorScheme.secondaryContainer
        : isUrgent(d, now)
        ? Hues.coral
        : category.hue;
    final ink = over ? theme.colorScheme.onSecondaryContainer : Hues.ink;
    final page = EdgeInsets.fromLTRB(
      16,
      20,
      16,
      32 + MediaQuery.paddingOf(context).bottom,
    );
    return Scaffold(
      appBar: AppBar(backgroundColor: hue, foregroundColor: ink),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Top(d, category: category, hue: hue, ink: ink, warning: warning),
          Padding(
            padding: page,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isOpen && !d.ticked)
                  Panel(
                    margin: EdgeInsets.zero,
                    indent: 56,
                    children: [RemindersTile(d), AlarmTile(d)],
                  ),
                const SizedBox(height: 16),
                for (final asked in questions) ...[
                  QuestionCard(key: ValueKey(asked.question.id), asked: asked),
                  const SizedBox(height: 16),
                ],
                if (isOpen) ...[
                  FilledButton.icon(
                    onPressed: () {
                      Touch.done();
                      _do(
                        context,
                        radar,
                        d,
                        d.ticked ? 'Back on your list' : 'Marked as done',
                        () => radar.tick(d, !d.ticked),
                      );
                    },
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
                      if (isUnlikely(d, now))
                        ListTile(
                          leading: const Icon(Icons.star_outline),
                          title: const Text('This matters to me'),
                          subtitle: const Text(
                            'Marked from what you removed before. Your answer '
                            'teaches the app.',
                          ),
                          onTap: () => _do(
                            context,
                            radar,
                            d,
                            'Noted, it matters to you',
                            () => radar.keep(d),
                          ),
                        ),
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
                        NeverTile(
                          sender,
                          onDone: () => Navigator.of(context).pop(),
                        ),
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
          ),
        ],
      ),
    );
  }
}

/// What it is and when, on the colour of its category or in coral when it is
/// close.
class _Top extends StatelessWidget {
  final Deadline deadline;
  final Category category;
  final Color hue;
  final Color ink;
  final String? warning;

  const _Top(
    this.deadline, {
    required this.category,
    required this.hue,
    required this.ink,
    required this.warning,
  });

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final d = deadline;
    final theme = Theme.of(context);
    final source = radar.sourceName(d.groupId);
    final isComing =
        !isOver(d, now) && !d.flags.contains(DeadlineFlag.postponedNoDate);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          error: ink,
          onSurface: ink,
          onSurfaceVariant: ink,
        ),
        textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
      ),
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(32),
            ),
            child: ColoredBox(
              color: hue,
              child: Stack(
                children: [
                  Positioned(
                    right: -34,
                    top: -18,
                    child: Icon(
                      category.icon,
                      size: 210,
                      color: Colors.white.withAlpha(60),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Hero(
                            tag: 'sign-${d.id}',
                            child: CategoryIcon(category, hue: Colors.white),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Semantics(
                          header: true,
                          child: Text(
                            titleInWords(d.title),
                            style: text.displaySmall?.copyWith(height: 1.08),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (d.status != DeadlineStatus.open)
                          Text('Cancelled', style: text.titleMedium),
                        DueLine(d, style: text.titleMedium),
                        if (isComing && daysBetween(now, d.due.day) > 1) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${daysBetween(now, d.due.day)} days left',
                            style: text.titleLarge,
                          ),
                        ],
                        if (warning case final warning?) ...[
                          const SizedBox(height: 6),
                          WarningLine(warning),
                        ],
                        if (isUnlikely(d, now)) ...[
                          const SizedBox(height: 6),
                          const UnlikelyLine(),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          source.isEmpty
                              ? category.label
                              : '${category.label} in $source',
                          style: text.bodyLarge,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
