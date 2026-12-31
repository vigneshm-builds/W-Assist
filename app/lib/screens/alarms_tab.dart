import 'dart:math';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/reminders.dart';
import '../core/wake.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'alarm_tile.dart';
import 'detail_screen.dart';
import 'reminder_times.dart';
import 'wake_screen.dart';

const _hues = [Hues.sun, Hues.mint, Color(0xFFC9B8F0), Color(0xFFFF9FBC)];

/// Who can wake the student, which deadlines ring, and when it only reminds.
class AlarmsTab extends StatelessWidget {
  const AlarmsTab({super.key});

  void _edit(BuildContext context, [Wake? wake]) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => WakeSheet(wake),
  );

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final state = radar.phoneState;
    final wakes = radar.wakes;
    final on = wakes.where((w) => w.isOn).length;
    final now = radar.now;
    final alarms = [
      for (final d in radar.deadlines)
        if (!d.ticked && !d.flags.contains(DeadlineFlag.postponedNoDate))
          if (radar.alarmFor(d)?.at(d.due) case final at? when at.isAfter(now))
            (deadline: d, at: at),
    ]..sort((a, b) => a.at.compareTo(b.at));
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _Night(wakes: wakes, onOpen: (w) => _edit(context, w)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Text(
            on == 0
                ? 'Nobody can wake you yet'
                : '$on can wake you, even when the phone is silent',
            style: text.headlineSmall?.copyWith(fontSize: 22, height: 1.2),
          ),
        ),
        if (state != null && !state.canRead)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              children: [
                ListTile(
                  leading: const Sign(Icons.warning_amber, hue: Hues.coral),
                  title: const Text('Let the app see notifications'),
                  subtitle: const Text('Without that nothing can wake you'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => radar.phone?.open(PhonePage.access),
                ),
              ],
            ),
          ),
        if (on + alarms.length > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: AlarmHints(
              rings: wakes.any((w) => w.isOn && w.rings),
              state: state,
            ),
          ),
        Panel(
          indent: 74,
          children: [
            for (final (i, w) in wakes.indexed)
              ListTile(
                key: ValueKey(w.id),
                leading: _Face(w, hue: _hues[i % _hues.length], size: 42),
                title: Text(w.title),
                subtitle: Text(w.says),
                trailing: Semantics(
                  label: 'Wake me for ${w.title}',
                  child: Switch(
                    value: w.isOn,
                    onChanged: (on) {
                      Touch.pick();
                      radar.setWake(w.turned(on: on, now: radar.now));
                    },
                  ),
                ),
                onTap: () => _edit(context, w),
              ),
            ListTile(
              leading: const Sign(Icons.add, hue: Hues.sun),
              title: const Text('Add someone'),
              subtitle: wakes.isEmpty
                  ? const Text('A person, a group or a mail that rings')
                  : null,
              onTap: () => _edit(context),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PanelNote(
          'It stops by itself after a minute and tries once more five minutes '
          'later. Then the same person stays quiet for five minutes. A muted '
          'chat gives no notification, so it cannot wake you. What was said is '
          'not shown on the lock screen.',
        ),
        const PanelHeading('Alarms for deadlines'),
        if (alarms.isEmpty)
          const PanelNote(
            'None set. Open a deadline and tap Alarm to have it ring.',
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final (i, a) in alarms.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: _Ticket(
                      title: titleInWords(a.deadline.title),
                      at: a.at,
                      now: now,
                      isFirst: i == 0,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DetailScreen(a.deadline.id),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const PanelHeading('Quiet reminders'),
        _Times(radar.times),
      ],
    );
  }
}

/// The sleeping student, and who gets through to them.
class _Night extends StatelessWidget {
  final List<Wake> wakes;
  final ValueChanged<Wake> onOpen;

  const _Night({required this.wakes, required this.onOpen});

  static const _height = 210.0;

  /// From the middle of the lower edge: the angle and the ring.
  static const _places = [(148.0, 1), (92.0, 2), (38.0, 1), (118.0, 3)];

  @override
  Widget build(BuildContext context) {
    // Whoever is on comes first.
    final shown = [
      ...wakes.where((w) => w.isOn),
      ...wakes.where((w) => !w.isOn),
    ].take(_places.length).toList();
    return ColoredBox(
      color: Hues.night,
      child: SizedBox(
        height: _height,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              const Positioned.fill(child: CustomPaint(painter: _Sky())),
              for (final (i, w) in shown.indexed)
                () {
                  final (angle, ring) = _places[i];
                  final way = Offset.fromDirection(
                    -angle * pi / 180,
                    _Sky.rings[ring],
                  );
                  const size = 50.0;
                  return Positioned(
                    left: box.maxWidth / 2 + way.dx - size / 2,
                    top: max(4, _height + way.dy - size / 2),
                    child: Semantics(
                      button: true,
                      label: 'Change ${w.title}',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () => onOpen(w),
                        child: Opacity(
                          opacity: w.isOn ? 1 : 0.45,
                          child: _Face(
                            w,
                            hue: _hues[wakes.indexOf(w) % _hues.length],
                            size: size,
                            showsHow: true,
                          ),
                        ),
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sky extends CustomPainter {
  const _Sky();

  static const rings = [74.0, 118.0, 162.0, 184.0];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final middle = Offset(size.width / 2, size.height);
    for (final (i, r) in rings.take(3).indexed) {
      canvas.drawCircle(
        middle,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Hues.mint.withValues(alpha: 0.5 - i * 0.15),
      );
    }
    const stars = [
      (0.07, 0.2), (0.19, 0.4), (0.92, 0.32), (0.05, 0.7), (0.87, 0.1), //
      (0.95, 0.74), (0.33, 0.1), (0.7, 0.16),
    ];
    for (final (x, y) in stars) {
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        1.8,
        Paint()..color = const Color(0xFF5C7F74),
      );
    }
    final moon = middle.translate(0, -36);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: moon, radius: 28)),
        Path()..addOval(
          Rect.fromCircle(center: moon.translate(13, -9), radius: 24),
        ),
      ),
      Paint()..color = Hues.sun,
    );
  }

  @override
  bool shouldRepaint(_Sky old) => false;
}

extension on WakeHow {
  IconData get icon => switch (this) {
    WakeHow.vibrate => Icons.vibration,
    WakeHow.ring => Icons.volume_up_outlined,
    WakeHow.both => Icons.notifications_active_outlined,
  };
}

/// The first letter of who it is.
class _Face extends StatelessWidget {
  final Wake wake;
  final Color hue;
  final double size;
  final bool showsHow;

  const _Face(
    this.wake, {
    required this.hue,
    required this.size,
    this.showsHow = false,
  });

  @override
  Widget build(BuildContext context) {
    final name = wake.from.isEmpty ? wake.word : wake.from;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: size / 2,
              backgroundColor: hue,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  name.characters.firstOrNull?.toUpperCase() ?? '',
                  style: TextStyle(
                    color: Hues.ink,
                    fontSize: size * 0.42,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (showsHow)
              Positioned(
                right: -8,
                bottom: -5,
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: Hues.coral,
                  child: Icon(wake.how.icon, size: 16, color: Hues.coralInk),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// An alarm that is set, with its time large.
class _Ticket extends StatelessWidget {
  final String title;
  final DateTime at;
  final DateTime now;
  final bool isFirst;
  final VoidCallback onTap;

  const _Ticket({
    required this.title,
    required this.at,
    required this.now,
    required this.isFirst,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = isFirst ? Hues.coralInk : Hues.ink;
    return Material(
      color: isFirst ? Hues.coral : Hues.sun,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 164, maxWidth: 230),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                timeInWords(at.hour * 60 + at.minute),
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(color: ink),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(dayInWords(at, now), style: TextStyle(color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The way to a deadline, with a stop for each reminder.
class _Times extends StatelessWidget {
  final ReminderTimes times;

  const _Times(this.times);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget stop(IconData icon, String name, String when, Color hue) => Expanded(
      child: Column(
        children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: hue,
            child: Icon(icon, color: Hues.ink),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          Text(
            when,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
    Color of(Object? time) =>
        time == null ? scheme.surfaceContainerHighest : Hues.mint;
    String name(int? time, String Function(int) words) =>
        time == null ? 'Off' : words(time);
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ReminderTimesScreen()),
    );
    return Panel(
      children: [
        InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
            child: Stack(
              children: [
                Positioned(
                  left: 60,
                  right: 60,
                  top: 21,
                  child: Container(
                    height: 4,
                    color: scheme.surfaceContainerHighest,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    stop(
                      Icons.nightlight_outlined,
                      name(times.evening, timeInWords),
                      'the evening before',
                      of(times.evening),
                    ),
                    stop(
                      Icons.schedule,
                      name(times.hoursBefore, (h) => count(h, 'hour')),
                      'before it is due',
                      of(times.hoursBefore),
                    ),
                    stop(Icons.radar, 'Due', 'on your radar', Hues.coral),
                  ],
                ),
              ],
            ),
          ),
        ),
        ListTile(
          title: const Text('Change when to remind'),
          trailing: const Icon(Icons.chevron_right),
          onTap: open,
        ),
      ],
    );
  }
}
