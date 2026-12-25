import 'package:material_ui/material_ui.dart';

import '../core/wording.dart';
import 'theme.dart';

/// One leaf of a daily calendar. The words beside it say the same, so a screen
/// reader skips it.
class DateLeaf extends StatelessWidget {
  final DateTime day;

  /// Printed in red: due today or late.
  final bool isUrgent;

  /// Grey: done, cancelled or long over.
  final bool isOver;
  final double size;

  const DateLeaf({
    required this.day,
    this.isUrgent = false,
    this.isOver = false,
    this.size = 52,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (ink, onInk) = isOver
        ? (colors.onSurfaceVariant, colors.surface)
        : isUrgent
        ? (colors.error, colors.onError)
        : (colors.primary, colors.onPrimary);
    Text print(String text, double fontSize, Color color, FontWeight weight) =>
        Text(
          text,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: fontSize,
            height: 1.15,
            fontWeight: weight,
            color: color,
          ),
        );
    return ExcludeSemantics(
      child: Container(
        width: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ink, width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              alignment: Alignment.center,
              color: ink,
              padding: EdgeInsets.symmetric(vertical: size * 0.035),
              child: print(monthOf(day), size * 0.23, onInk, FontWeight.w500),
            ),
            Text(
              '${day.day}',
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: numerals,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.58,
                height: 1.1,
                color: ink,
              ),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: size * 0.07),
              child: print(weekdayOf(day), size * 0.23, ink, FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}
