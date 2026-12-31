import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/past.dart';
import '../core/wording.dart';
import 'theme.dart';

extension PastLook on PastState {
  Color get hue => switch (this) {
    PastState.waiting => Hues.sun,
    PastState.opened => const Color(0xFF7FCDB0),
    PastState.swept => Hues.coral,
    PastState.takenBack || PastState.unknown => const Color(0xFF7F9D92),
  };
}

/// A day of notifications: a dot for each, over the hour it came in.
class DayDots extends StatelessWidget {
  final List<Past> all;

  /// The hour it is, or null on another day.
  final int? now;
  final int? chosen;
  final ValueChanged<int> onChosen;

  const DayDots({
    required this.all,
    required this.now,
    required this.chosen,
    required this.onChosen,
    super.key,
  });

  static const _rows = 8;
  static const _height = 116.0;

  @override
  Widget build(BuildContext context) {
    final hours = List.generate(24, (_) => <Past>[]);
    for (final p in all) {
      hours[p.at.hour].add(p);
    }
    final most = hours.map((h) => h.length).fold(0, max);
    // On a busy day a dot stands for more than one.
    final each = max(1, (most / _rows).ceil());
    const small = TextStyle(fontSize: 12, color: Color(0xFFA9CFC2));
    return Column(
      children: [
        SizedBox(
          height: _height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (hour, inHour) in hours.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: hour == chosen,
                    label:
                        '${timeInWords(hour * 60)}, '
                        '${count(inHour.length, 'notification')}',
                    excludeSemantics: true,
                    onTap: () => onChosen(hour),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChosen(hour),
                      child: CustomPaint(
                        painter: _Column(
                          dots: _dots(inHour, each),
                          isChosen: hour == chosen,
                          isAhead: now != null && hour > now!,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Row(
              children: [
                for (final hour in const [0, 6, 12, 18])
                  Expanded(
                    child: Text(
                      hour == 0 ? 'Midnight' : timeInWords(hour * 60),
                      style: small,
                      maxLines: 1,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (each > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Each dot is up to $each notifications', style: small),
          ),
      ],
    );
  }

  /// From the bottom up, those that were missed first.
  static List<Color> _dots(List<Past> all, int each) {
    const order = [
      PastState.swept,
      PastState.waiting,
      PastState.opened,
      PastState.takenBack,
      PastState.unknown,
    ];
    final sorted = [for (final s in order) ...all.where((p) => p.state == s)];
    return [for (var i = 0; i < sorted.length; i += each) sorted[i].state.hue];
  }
}

class _Column extends CustomPainter {
  final List<Color> dots;
  final bool isChosen;
  final bool isAhead;

  const _Column({
    required this.dots,
    required this.isChosen,
    required this.isAhead,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (isChosen) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(size.width / 2),
        ),
        Paint()..color = const Color(0xFF24705F),
      );
    }
    final step = size.height / DayDots._rows;
    final radius = min(size.width, step) * 0.38;
    final x = size.width / 2;
    if (dots.isEmpty) {
      canvas.drawCircle(
        Offset(x, size.height - step / 2),
        1.8,
        Paint()
          ..color = isAhead ? const Color(0xFF1F6052) : const Color(0xFF3FA58B),
      );
    }
    for (final (i, hue) in dots.indexed) {
      canvas.drawCircle(
        Offset(x, size.height - step * (i + 0.5)),
        radius,
        Paint()..color = hue,
      );
    }
  }

  @override
  bool shouldRepaint(_Column old) =>
      old.isChosen != isChosen ||
      old.isAhead != isAhead ||
      !identical(old.dots, dots);
}

/// The same day in one line, for one app.
class DayLine extends StatelessWidget {
  final List<Past> all;

  const DayLine(this.all, {super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, 16),
    painter: _Line(all, Theme.of(context).colorScheme.outlineVariant),
  );
}

class _Line extends CustomPainter {
  final List<Past> all;
  final Color ground;

  const _Line(this.all, this.ground);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(4, y),
      Offset(size.width - 4, y),
      Paint()
        ..color = ground
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    // The missed ones last, so that no other hides them.
    for (final p in [
      ...all.where((p) => !p.isMissed),
      ...all.where((p) => p.isMissed),
    ]) {
      final part = (p.at.hour * 60 + p.at.minute) / (24 * 60);
      canvas.drawCircle(
        Offset(4 + part * (size.width - 8), y),
        4.5,
        Paint()..color = p.state.hue,
      );
    }
  }

  @override
  bool shouldRepaint(_Line old) => !identical(old.all, all);
}
