import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/home_list.dart';
import '../core/wording.dart';
import '../ui/date_leaf.dart';
import '../ui/scope.dart';
import 'detail_screen.dart';

bool isUrgent(Deadline d, DateTime now) =>
    sectionOf(d, now) == Section.overdue ||
    sectionOf(d, now) == Section.nextDays && daysBetween(now, d.due.day) == 0;

bool isOver(Deadline d, DateTime now) =>
    (sectionOf(d, now) ?? Section.done).index >= Section.earlier.index;

/// "Fri 8 Jan, 5 pm", then the date it had before, struck through.
class DueLine extends StatelessWidget {
  final Deadline deadline;
  final TextStyle? style;

  const DueLine(this.deadline, {this.style, super.key});

  @override
  Widget build(BuildContext context) {
    final now = RadarScope.of(context).now;
    final colors = Theme.of(context).colorScheme;
    final before = movedFrom(deadline);
    final section = sectionOf(deadline, now);
    final due = dueInWords(deadline.due, now);
    final isOpen = !isOver(deadline, now);
    final near = daysBetween(now, deadline.due.day);
    return Text.rich(
      TextSpan(
        children: [
          if (deadline.flags.contains(DeadlineFlag.postponedNoDate))
            TextSpan(text: 'Postponed, no new date yet. It was $due')
          else ...[
            if (isOpen && near.abs() <= 1 || section == Section.overdue)
              TextSpan(
                text: '${howLong(deadline.due.day, now)}: ',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: isUrgent(deadline, now) ? colors.error : null,
                ),
              ),
            TextSpan(text: due),
            if (before != null) ...[
              const TextSpan(text: '  '),
              TextSpan(
                text: dueInWords(before, now),
                semanticsLabel: ', moved from ${dueInWords(before, now)}',
                style: const TextStyle(decoration: TextDecoration.lineThrough),
              ),
            ],
          ],
        ],
      ),
      style: style,
    );
  }
}

/// What the student should know besides the date, or null.
String? warningFor(Deadline d, DateTime now) {
  final earlier = maybeEarlier(d);
  if (earlier != null && !d.ticked && d.status == DeadlineStatus.open) {
    return 'Could be ${dueInWords(earlier, now)}';
  }
  if (d.flags.contains(DeadlineFlag.checkDate)) return 'Check the date';
  if (d.flags.contains(DeadlineFlag.sourceDeleted)) {
    return 'The message was deleted';
  }
  return null;
}

class WarningLine extends StatelessWidget {
  final String text;

  const WarningLine(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2, right: 6),
          child: Icon(
            Icons.error_outline,
            size: 16,
            color: theme.colorScheme.error,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      ],
    );
  }
}

class DeadlineRow extends StatelessWidget {
  final Deadline deadline;

  const DeadlineRow(this.deadline, {super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final theme = Theme.of(context);
    final d = deadline;
    final over = isOver(d, now);
    final warning = warningFor(d, now);
    return InkWell(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => DetailScreen(d.id))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            DateLeaf(day: d.due.day, isUrgent: isUrgent(d, now), isOver: over),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titleInWords(d.title),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: over ? theme.colorScheme.onSurfaceVariant : null,
                      decoration: d.ticked ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  DueLine(
                    d,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (radar.hasSources)
                    Text(
                      radar.sourceName(d.groupId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (warning != null) ...[
                    const SizedBox(height: 2),
                    WarningLine(warning),
                  ],
                ],
              ),
            ),
            if (d.status == DeadlineStatus.open)
              Checkbox(
                value: d.ticked,
                semanticLabel: 'Done: ${d.title}',
                onChanged: (value) {
                  final messenger = ScaffoldMessenger.of(context);
                  radar.tick(d, value ?? false);
                  showDone(
                    messenger,
                    value ?? false ? 'Marked as done' : 'Back on your list',
                    onUndo: () => radar.takeBack(d.groupId),
                  );
                },
              )
            else
              const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}
