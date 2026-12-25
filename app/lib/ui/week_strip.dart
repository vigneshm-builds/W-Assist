import 'package:material_ui/material_ui.dart';

import '../core/wording.dart';
import 'theme.dart';

/// The days ahead, a week at a time, with a mark for each thing that is due.
/// A tap on a day shows only that day.
class WeekStrip extends StatelessWidget {
  final DateTime today;
  final DateTime? selected;

  /// How much is due on each day.
  final Map<DateTime, int> counts;
  final ValueChanged<DateTime?> onSelect;

  const WeekStrip({
    required this.today,
    required this.selected,
    required this.counts,
    required this.onSelect,
    super.key,
  });

  static const _weeks = 9;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 84,
    child: PageView.builder(
      itemCount: _weeks,
      itemBuilder: (context, week) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _day(
                  DateTime(today.year, today.month, today.day + week * 7 + i),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _day(DateTime day) => _Day(
    day: day,
    isToday: daysBetween(today, day) == 0,
    isSelected: day == selected,
    count: counts[day] ?? 0,
    onTap: () => onSelect(day == selected ? null : day),
  );
}

class _Day extends StatelessWidget {
  final DateTime day;
  final bool isToday;
  final bool isSelected;
  final int count;
  final VoidCallback onTap;

  const _Day({
    required this.day,
    required this.isToday,
    required this.isSelected,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = isSelected ? scheme.onPrimary : scheme.onSurface;
    final quiet = isSelected ? scheme.onPrimary : scheme.onSurfaceVariant;
    final mark = isSelected
        ? scheme.onPrimary
        : isToday
        ? scheme.error
        : scheme.primary;
    final shape = BorderRadius.circular(14);
    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${isToday ? 'Today, ' : ''}${weekdayOf(day)} ${day.day} '
          '${monthOf(day)}, ${count == 0 ? 'nothing' : count} due',
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: isSelected
                ? scheme.primary
                : isToday
                ? scheme.secondaryContainer
                : scheme.primary.withAlpha(0),
            borderRadius: shape,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: shape,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.15,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      day.day == 1 ? monthOf(day) : weekdayOf(day),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: quiet,
                      ),
                    ),
                    Text(
                      '${day.day}',
                      style: TextStyle(
                        fontFamily: numerals,
                        fontWeight: FontWeight.w700,
                        fontSize: 24,
                        height: 1.2,
                        color: count == 0 && !isToday ? quiet : ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < count.clamp(0, 3); i++)
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: mark,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
