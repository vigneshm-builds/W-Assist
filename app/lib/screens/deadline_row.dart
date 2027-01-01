import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/category.dart';
import '../core/home_list.dart';
import '../core/wording.dart';
import '../ui/category_look.dart';
import '../ui/closing_row.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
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

/// Whether [d] is still ahead and only guessed to be nothing for the student.
bool isUnlikely(Deadline d, DateTime now) =>
    d.flags.contains(DeadlineFlag.unlikely) &&
    d.status == DeadlineStatus.open &&
    !d.ticked &&
    !isOver(d, now);

const unlikelyText = 'Probably not for you';

/// Says so quietly, for it is a guess and no warning.
class UnlikelyLine extends StatelessWidget {
  const UnlikelyLine({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2, right: 6),
          child: Icon(Icons.filter_list, size: 16, color: color),
        ),
        Expanded(
          child: Text(
            unlikelyText,
            style: theme.textTheme.bodyMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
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

/// "In 2 days, 5 pm" beside a leaf that shows the date. A screen reader, which
/// skips the leaf, says the date too.
class _NearLine extends StatelessWidget {
  final Deadline deadline;
  final TextStyle? style;

  const _NearLine(this.deadline, {this.style});

  @override
  Widget build(BuildContext context) {
    final now = RadarScope.of(context).now;
    final d = deadline;
    final before = movedFrom(d);
    final minute = d.due.minuteOfDay;
    final near = howLong(d.due.day, now);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$near${minute == null ? '' : ', ${timeInWords(minute)}'}',
            semanticsLabel: '$near: ${dueInWords(d.due, now)}',
            style: isUrgent(d, now)
                ? TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.error,
                  )
                : null,
          ),
          if (before != null) ...[
            const TextSpan(text: '  '),
            TextSpan(
              text: dueInWords(before, now),
              semanticsLabel: ', moved from ${dueInWords(before, now)}',
              style: const TextStyle(decoration: TextDecoration.lineThrough),
            ),
          ],
        ],
      ),
      style: style,
    );
  }
}

/// What is due on one day, on the line that runs through the days.
class DayCard extends StatelessWidget {
  final List<Deadline> deadlines;

  /// Whether there are others to tell it from.
  final bool showsCategory;

  /// Whether to name the day above.
  final bool showsDay;

  const DayCard(
    this.deadlines, {
    this.showsCategory = true,
    this.showsDay = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final theme = Theme.of(context);
    final first = deadlines.first;
    final rows = Panel(
      margin: EdgeInsets.only(left: showsDay ? 0 : 16, right: 16),
      indent: 68,
      children: [
        for (final d in deadlines)
          DeadlineRow(
            d,
            hasSign: true,
            showsCategory: showsCategory,
            key: ValueKey(d.id),
          ),
      ],
    );
    if (!showsDay) return rows;
    return Stack(
      children: [
        Positioned(
          left: 25,
          top: 14,
          bottom: 0,
          width: 4,
          child: ColoredBox(color: theme.colorScheme.outlineVariant),
        ),
        Positioned(
          left: 18,
          top: 4,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: deadlines.any((d) => isUrgent(d, now))
                  ? Hues.coral
                  : radar.categoryOfDeadline(first).hue,
              border: Border.all(color: theme.colorScheme.surface, width: 3),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 46, bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 16),
                child: Text(
                  dayInWords(first.due.day, now),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              rows,
            ],
          ),
        ),
      ],
    );
  }
}

class DeadlineRow extends StatelessWidget {
  final Deadline deadline;

  /// Whether the row stands by itself, not below the name of its day.
  final bool isAlone;

  /// Whether the sign of its category is in front.
  final bool hasSign;

  final bool showsCategory;

  const DeadlineRow(
    this.deadline, {
    this.isAlone = false,
    this.hasSign = false,
    this.showsCategory = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final theme = Theme.of(context);
    final d = deadline;
    final over = isOver(d, now);
    final warning = warningFor(d, now);
    final category = radar.categoryOfDeadline(d);
    final messenger = ScaffoldMessenger.of(context);
    final isOpen = d.status == DeadlineStatus.open;
    void takeBack() => radar.takeBack(d.groupId);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ClosingRow(
      id: d.id,
      doneLabel: !isOpen
          ? null
          : d.ticked
          ? 'Not done yet'
          : 'Done',
      doneIcon: d.ticked ? Icons.undo : Icons.check,
      onDone: () async {
        await radar.tick(d, !d.ticked);
        showDone(
          messenger,
          d.ticked ? 'Back on your list' : 'Marked as done',
          onUndo: takeBack,
        );
      },
      onRemove: !isOpen || d.ticked
          ? null
          : () async {
              await radar.dismiss(d);
              showDone(messenger, 'Removed from your list', onUndo: takeBack);
            },
      builder: (context, close, {required isClosing}) {
        final isDone = d.ticked != isClosing;
        return Material(
          color: theme.colorScheme.surfaceContainerLowest,
          child: InkWell(
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => DetailScreen(d.id))),
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 4, 12),
              child: Row(
                children: [
                  if (isAlone || hasSign) ...[
                    CategoryIcon(
                      category,
                      hue: isUrgent(d, now) ? Hues.coral : null,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleInWords(d.title),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: over || isDone
                                ? theme.colorScheme.onSurfaceVariant
                                : null,
                            decoration: isDone
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        const SizedBox(height: 3),
                        if (isAlone ||
                            d.flags.contains(DeadlineFlag.postponedNoDate))
                          DueLine(d, style: quiet)
                        else
                          _NearLine(d, style: quiet),
                        if (warning != null) ...[
                          const SizedBox(height: 3),
                          WarningLine(warning),
                        ],
                        if (isUnlikely(d, now)) ...[
                          const SizedBox(height: 3),
                          const UnlikelyLine(),
                        ],
                        _Source(
                          d,
                          category,
                          showsCategory: showsCategory && !isAlone,
                        ),
                      ],
                    ),
                  ),
                  if (isOpen)
                    Checkbox(
                      value: isDone,
                      semanticLabel: 'Done: ${d.title}',
                      onChanged: (_) => close(),
                    )
                  else
                    const SizedBox(width: 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// What it is about, and where it comes from when there are more places.
class _Source extends StatelessWidget {
  final Deadline deadline;
  final Category category;
  final bool showsCategory;

  const _Source(this.deadline, this.category, {required this.showsCategory});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final source = radar.hasSources ? radar.sourceName(deadline.groupId) : '';
    if (!showsCategory && source.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (showsCategory)
                    TextSpan(
                      text: category.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  if (showsCategory && source.isNotEmpty)
                    const TextSpan(text: ' in '),
                  TextSpan(text: source),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
