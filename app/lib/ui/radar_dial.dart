import 'dart:math';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/category.dart';
import '../core/wording.dart';
import 'category_look.dart';
import 'theme.dart';
import 'touch.dart';

/// What one place on the radar shows.
typedef Blip = ({Deadline deadline, Category category, bool isUrgent});

/// How many fit without lying on each other.
const mostBlips = 5;

/// The student in the middle and the next deadlines around: the sooner, the
/// closer. The beam goes round for as long as the radar is on the screen;
/// under another page Flutter halts it.
class RadarDial extends StatefulWidget {
  /// The next first.
  final List<Blip> blips;
  final DateTime now;
  final ValueChanged<Deadline> onOpen;

  const RadarDial({
    required this.blips,
    required this.now,
    required this.onOpen,
    super.key,
  });

  static const height = 392.0;

  /// Off in most tests, which wait until nothing moves any more.
  @visibleForTesting
  static bool isTurning = true;

  @override
  State<RadarDial> createState() => _RadarDialState();
}

class _RadarDialState extends State<RadarDial> with TickerProviderStateMixin {
  /// One round of the beam.
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4000),
  );

  /// The deadlines come up one after the other, once.
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  static const _seen = 'radar-seen';

  /// From the middle, each a little further out than the one before.
  static const _places = [
    Offset(98, -44),
    Offset(-122, -58),
    Offset(-104, 92),
    Offset(112, 98),
    Offset(0, -158),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.value = 0;
      _entry.value = 1;
      return;
    }
    if (_entry.value == 0) {
      // Only once: not again after scrolling or a visit to another tab.
      final kept = PageStorage.maybeOf(context);
      kept?.readState(context, identifier: _seen) == true
          ? _entry.value = 1
          : _entry.forward();
      kept?.writeState(context, true, identifier: _seen);
    }
    if (RadarDial.isTurning && !_sweep.isAnimating) _sweep.repeat();
  }

  @override
  void dispose() {
    _sweep.dispose();
    _entry.dispose();
    super.dispose();
  }

  void _again() {
    Touch.pick();
    if (!MediaQuery.disableAnimationsOf(context)) _entry.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final middle = Offset(box.maxWidth / 2, RadarDial.height / 2 + 8);
      final narrow = min(1.0, box.maxWidth / 380);
      return SizedBox(
        height: RadarDial.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: ClipRect(child: CustomPaint(painter: Rings(_sweep))),
              ),
            ),
            for (final (i, blip) in widget.blips.take(mostBlips).indexed)
              _placed(
                middle + _places[i].scale(narrow, 1),
                narrow,
                _Blip(
                  blip,
                  order: i,
                  now: widget.now,
                  sweep: _sweep,
                  entry: _entry,
                  onTap: () => widget.onOpen(blip.deadline),
                ),
              ),
            Positioned(
              left: middle.dx - 28,
              top: middle.dy - 28,
              child: Semantics(
                button: true,
                label: 'You. Show the deadlines again',
                excludeSemantics: true,
                onTap: _again,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _again,
                    child: const SizedBox.square(
                      dimension: 56,
                      child: Center(
                        child: Text(
                          'You',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Hues.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _placed(Offset at, double narrow, Widget child) => Positioned(
    left: at.dx - _Blip.width * narrow / 2,
    top: at.dy - 26,
    width: _Blip.width * narrow,
    child: child,
  );
}

class _Blip extends StatelessWidget {
  static const width = 128.0;

  final Blip blip;
  final int order;
  final DateTime now;
  final Animation<double> sweep;
  final Animation<double> entry;
  final VoidCallback onTap;

  const _Blip(
    this.blip, {
    required this.order,
    required this.now,
    required this.sweep,
    required this.entry,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final d = blip.deadline;
    final isFirst = order == 0;
    final start = 0.1 + order * 0.15;
    final shown = CurvedAnimation(
      parent: entry,
      curve: Interval(start, start + 0.25, curve: Curves.easeOutBack),
    );
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedBuilder(
          animation: entry,
          builder: (context, child) => Opacity(
            opacity: shown.value.clamp(0, 1),
            child: Transform.scale(
              scale: 0.6 + 0.4 * shown.value,
              child: child,
            ),
          ),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  if (isFirst) Positioned.fill(child: _Pulse(sweep)),
                  Hero(
                    tag: 'sign-${d.id}',
                    child: CategoryIcon(
                      blip.category,
                      size: 52,
                      hue: isFirst || blip.isUrgent ? Hues.coral : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.15,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleInWords(d.title),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: Hues.ink,
                        ),
                      ),
                      Text(
                        howLong(d.due.day, now),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.2,
                          color: Color(0xFF4B635C),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rings that leave the closest deadline while the beam goes round.
class _Pulse extends StatelessWidget {
  final Animation<double> sweep;

  const _Pulse(this.sweep);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sweep,
    builder: (context, _) {
      final beat = sweep.value * 2 % 1;
      final isOn = sweep.isAnimating;
      return Transform.scale(
        scale: isOn ? 1 + 0.7 * beat : 1,
        child: Opacity(
          opacity: isOn ? 1 - beat : 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: Hues.coral, width: 3),
            ),
          ),
        ),
      );
    },
  );
}

/// The rings and the beam.
class Rings extends CustomPainter {
  final Animation<double>? sweep;

  Rings([this.sweep]) : super(repaint: sweep);

  @override
  void paint(Canvas canvas, Size size) {
    final middle = Offset(size.width / 2, size.height / 2 + 8);
    final radius = max(size.width * 0.72, size.height * 0.62);
    for (final (i, color) in Hues.rings.reversed.indexed) {
      final part = const [1.0, 0.8, 0.58, 0.36, 0.17][i];
      canvas.drawCircle(middle, radius * part, Paint()..color = color);
    }
    final turned = sweep?.value ?? 0;
    final circle = Rect.fromCircle(center: middle, radius: radius);
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..rotate(turned * 2 * pi + 0.35)
      ..translate(-middle.dx, -middle.dy)
      ..drawCircle(
        middle,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [Color(0x00C9FFE8), Color(0x00C9FFE8), Color(0x66C9FFE8)],
            stops: [0, 0.8, 1],
          ).createShader(circle),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(Rings old) => old.sweep != sweep;
}
