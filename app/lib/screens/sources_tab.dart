import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../core/mail.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/radar_store.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'apps_screen.dart';
import 'learned_screen.dart';
import 'mail_screen.dart';
import 'subjects_screen.dart';

/// Where the deadlines come from, and what the app does with it.
class SourcesTab extends StatelessWidget {
  /// How many are on the radar.
  final int listed;

  const SourcesTab({required this.listed, super.key});

  Future<void> _remove(BuildContext context, Group group) async {
    final radar = RadarScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final isSure = await confirm(
      context,
      title: 'Remove ${group.name}?',
      text:
          'Its messages and deadlines are deleted from this app. The chat in '
          'WhatsApp stays as it is.',
      action: 'Remove',
    );
    if (!isSure) return;
    await radar.removeGroup(group);
    showDone(messenger, '${group.name} was removed');
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _Flow(
          apps: radar.readApps,
          listed: listed,
          leftOut: radar.leftOut.length,
          onApps: () => open(const AppsScreen()),
          onLeftOut: () => open(const LeftOutScreen()),
        ),
        const PanelHeading('Groups it reads'),
        Panel(
          indent: 74,
          children: [
            for (final group in radar.chats)
              ListTile(
                key: ValueKey(group.id),
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                leading: Sign(
                  Icons.chat_outlined,
                  hue: radar.isRead(group) && radar.isAppRead(group)
                      ? Hues.mint
                      : const Color(0xFFCBDAD3),
                ),
                title: Text(group.name),
                subtitle: Text(
                  !radar.isAppRead(group)
                      ? 'Its app is turned off'
                      : !radar.isRead(group)
                      ? 'New messages are not kept'
                      : group.lastSeen == null
                      ? 'New messages are kept'
                      : 'Last message ${momentInWords(group.lastSeen!, radar.now)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      label: 'Read ${group.name}',
                      child: Switch(
                        value: radar.isRead(group),
                        onChanged: (on) {
                          Touch.pick();
                          radar.setRead(group, on);
                        },
                      ),
                    ),
                    PopupMenuButton<void>(
                      tooltip: 'More for ${group.name}',
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          onTap: () => _remove(context, group),
                          child: const Text('Remove this group'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ListTile(
              leading: const Sign(Icons.playlist_add_check, hue: Hues.sun),
              title: const Text('Choose the groups to read'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(const GroupsScreen()),
            ),
            if (radar.mailApps.isNotEmpty)
              ListTile(
                leading: const Sign(Icons.mail_outline, hue: Hues.coral),
                title: const Text('Mails and other apps'),
                subtitle: Text(radar.mailApps.map(mailAppName).join(', ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const MailScreen()),
              ),
          ],
        ),
        const PanelHeading('Your subjects'),
        _Shelf(radar.subjects, onOpen: () => open(const SubjectsScreen())),
        const PanelHeading('What it learned from you'),
        _Learned(onAll: () => open(const LearnedScreen())),
      ],
    );
  }
}

/// The apps lead to the radar, and from there on the list or out.
class _Flow extends StatelessWidget {
  final Set<String> apps;
  final int listed;
  final int leftOut;
  final VoidCallback onApps;
  final VoidCallback onLeftOut;

  const _Flow({
    required this.apps,
    required this.listed,
    required this.leftOut,
    required this.onApps,
    required this.onLeftOut,
  });

  static const _height = 204.0;

  @override
  Widget build(BuildContext context) {
    // The two kinds of WhatsApp count as one.
    final shown = [
      if (apps.any(isWhatsApp)) whatsApp,
      ...apps.where((a) => !isWhatsApp(a)),
    ];
    final few = shown.take(shown.length > 3 ? 2 : 3).toList();
    final more = shown.length - few.length;
    final rows = few.length + (more > 0 ? 1 : 0);
    final gap = _height / (rows + 1);
    Widget number(int n, String words, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$n',
          style: TextStyle(
            fontSize: 34,
            height: 1,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(words, style: const TextStyle(color: Colors.white, height: 1.15)),
      ],
    );
    return ColoredBox(
      color: Hues.pine,
      child: Column(
        children: [
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: SizedBox(
              height: _height,
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _Ways(rows))),
                  for (final (i, app) in few.indexed)
                    Positioned(
                      left: 20,
                      top: gap * (i + 1) - 21,
                      child: AppIcon(app, key: ValueKey(app)),
                    ),
                  if (more > 0)
                    Positioned(
                      left: 20,
                      top: gap * rows - 21,
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF24705F),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '+$more',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  const Center(child: Icon(Icons.radar, color: Hues.pine)),
                  Align(
                    alignment: const Alignment(1, -0.6),
                    child: SizedBox(
                      width: 104,
                      child: number(listed, 'on your radar', Hues.sun),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(1, 0.62),
                    child: SizedBox(
                      width: 104,
                      child: number(leftOut, 'left out', Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: onApps,
                    style: FilledButton.styleFrom(
                      backgroundColor: Hues.mint,
                      foregroundColor: Hues.ink,
                    ),
                    child: const Text(
                      'Choose the apps',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: onLeftOut,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF24705F),
                      foregroundColor: Colors.white,
                    ),
                    child: const Text(
                      'See what it left out',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Ways extends CustomPainter {
  final int rows;

  const _Ways(this.rows);

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    void way(Offset from, Offset to, Color color, double width) {
      final bend = (from.dx + to.dx) / 2;
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..cubicTo(bend, from.dy, bend, to.dy, to.dx, to.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..color = color,
      );
    }

    for (var i = 1; i <= rows; i++) {
      way(
        Offset(64, size.height / (rows + 1) * i),
        middle,
        const Color(0xFF3FA58B),
        3,
      );
    }
    final end = size.width - 118;
    way(middle, Offset(end, size.height * 0.24), Hues.sun, 9);
    way(middle, Offset(end, size.height * 0.76), const Color(0xFF2A7363), 17);
    for (final (r, color) in const [
      (43.0, Color(0xFF165A4E)),
      (31.0, Color(0xFF24705F)),
      (20.0, Colors.white),
    ]) {
      canvas.drawCircle(middle, r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Ways old) => old.rows != rows;
}

/// The subjects as the backs of books.
class _Shelf extends StatelessWidget {
  final List<Subject> subjects;
  final VoidCallback onOpen;

  const _Shelf(this.subjects, {required this.onOpen});

  static const _hues = [
    Hues.coral,
    Hues.sun,
    Hues.mint,
    Color(0xFF7FCDB0),
    Color(0xFFC9B8F0),
    Color(0xFFFFFFFF),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: subjects.isEmpty
          ? 'Add your subjects'
          : 'Change your subjects: ${subjects.map((s) => s.name).join(', ')}',
      excludeSemantics: true,
      onTap: onOpen,
      child: GestureDetector(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 156,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (i, s) in subjects.indexed)
                          _Book(
                            s.name,
                            hue: _hues[i % _hues.length],
                            height: 118.0 + (i * 17) % 38,
                          ),
                        Container(
                          width: 48,
                          height: 100,
                          margin: const EdgeInsets.only(left: 4),
                          decoration: BoxDecoration(
                            border: Border.all(color: scheme.outline, width: 2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(Icons.add, color: scheme.outline),
                        ),
                        if (subjects.isEmpty)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 0, 0, 34),
                            child: Text('Add your subjects'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                height: 9,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Book extends StatelessWidget {
  final String name;
  final Color hue;
  final double height;

  const _Book(this.name, {required this.hue, required this.height});

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: height,
    margin: const EdgeInsets.only(right: 5),
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: hue,
      border: hue.computeLuminance() > 0.95
          ? Border.all(color: const Color(0xFFCFDFD7))
          : null,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(5),
        bottom: Radius.circular(2),
      ),
    ),
    child: RotatedBox(
      quarterTurns: 1,
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Hues.ink,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// The newest rules, each with a way to forget it.
class _Learned extends StatefulWidget {
  final VoidCallback onAll;

  const _Learned({required this.onAll});

  @override
  State<_Learned> createState() => _LearnedState();
}

class _LearnedState extends State<_Learned> {
  static const _few = 3;
  List<LearnedRule>? _rules;
  Radar? _radar;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Again whenever the list changed.
    _radar = RadarScope.of(context);
    _load();
  }

  Future<void> _load() async {
    final rules = await _radar!.learnedRules();
    if (mounted) setState(() => _rules = rules);
  }

  Future<void> _forget(LearnedRule rule) async {
    final messenger = ScaffoldMessenger.of(context);
    await _radar!.forget(rule);
    await _load();
    showDone(messenger, 'Forgotten');
  }

  @override
  Widget build(BuildContext context) {
    final rules = _rules ?? const [];
    final words = _radar!.words.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_rules != null && rules.isEmpty && words == 0)
          const PanelNote(
            'Nothing yet. Tell it what matters and what does not, and after a '
            'few times it does the same.',
          ),
        Panel(
          children: [
            for (final rule in rules.take(_few))
              ListTile(
                contentPadding: const EdgeInsets.only(left: 18, right: 4),
                title: Text(ruleInWords(_radar!, rule)),
                subtitle: Text(effectInWords(rule)),
                trailing: IconButton(
                  onPressed: () => _forget(rule),
                  tooltip: 'Forget: ${ruleInWords(_radar!, rule)}',
                  icon: const Icon(Icons.close),
                ),
              ),
            ListTile(
              leading: const Sign(Icons.school_outlined),
              title: const Text('What the app learned'),
              subtitle: rules.length + words == 0
                  ? null
                  : Text(
                      [
                        if (rules.isNotEmpty) count(rules.length, 'rule'),
                        if (words > 0) count(words, 'word'),
                      ].join(' and '),
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.onAll,
            ),
          ],
        ),
      ],
    );
  }
}
