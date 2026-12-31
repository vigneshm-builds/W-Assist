import 'package:material_ui/material_ui.dart';

import '../core/past.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../ui/bar_views.dart';
import '../ui/day_dots.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'apps_screen.dart';
import 'due_screen.dart';

/// Every notification of a day, to find what was missed.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> with WidgetsBindingObserver {
  late final Radar _radar = RadarScope.of(context);
  late final PastBook _book = _radar.past;
  var _isLoaded = false;
  var _isByApp = false;
  var _isMissedOnly = false;
  String? _app;
  int? _hour;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
      ..addObserver(this)
      ..addPostFrameCallback((_) async {
        await _book.show();
        if (!mounted) return;
        setState(() => _isLoaded = true);
        if (_book.isOn) await _radar.sawPast();
      });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _isToday =>
      _book.day == null || daysBetween(_book.day!, _radar.now) == 0;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isLoaded) _reload();
  }

  /// Whether it was today that was shown. By now it may be yesterday.
  var _isOnToday = true;

  Future<void> _reload() async {
    await _book.show(_isOnToday ? null : _book.day);
    if (_book.isOn && _isOnToday) await _radar.sawPast();
  }

  void _go(int days) {
    Touch.pick();
    final day = _book.day!;
    final to = DateTime(day.year, day.month, day.day + days);
    setState(() => _hour = null);
    _isOnToday = daysBetween(to, _radar.now) == 0;
    _book.show(to);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _book,
    builder: (context, _) => !_isLoaded
        ? const LinearProgressIndicator()
        : _book.isOn
        ? RefreshIndicator(onRefresh: _reload, child: _day(context))
        : HistoryOff(_book),
  );

  Widget _day(BuildContext context) {
    final all = _book.all;
    final missed = all.where((p) => p.isMissed).length;
    final day = _book.day ?? _radar.now;
    final first = _book.choice.first;
    final apps = appsOf(all);
    final app = apps.any((a) => a.app == _app) ? _app : null;
    final shown = linesOf([
      for (final p in all)
        if ((_hour == null || p.at.hour == _hour) &&
            (!_isMissedOnly || p.isMissed) &&
            (app == null || p.app == app))
          p,
    ]);
    final canRead = _radar.phoneState?.canRead ?? true;

    final top = [
      ColoredBox(
        color: Hues.pine,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${howLong(day, _radar.now)}, ${day.day} ${monthOf(day)}',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontSize: 19, color: Colors.white),
                        ),
                        Text.rich(
                          TextSpan(
                            text: '${all.length} came in',
                            children: [
                              if (missed > 0)
                                TextSpan(
                                  text: ', $missed you did not open',
                                  style: const TextStyle(
                                    color: Color(0xFFFFA48F),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          style: const TextStyle(color: Color(0xFFA9CFC2)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: first == null || daysBetween(first, day) <= 0
                        ? null
                        : () => _go(-1),
                    tooltip: 'The day before',
                    color: Colors.white,
                    disabledColor: Colors.white30,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    onPressed: _isToday ? null : () => _go(1),
                    tooltip: 'The day after',
                    color: Colors.white,
                    disabledColor: Colors.white30,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
              child: DayDots(
                all: all,
                now: _isToday ? _radar.now.hour : null,
                chosen: _hour,
                onChosen: (hour) {
                  Touch.pick();
                  setState(() {
                    _hour = _hour == hour ? null : hour;
                    _isByApp = false;
                  });
                },
              ),
            ),
            BarViews(
              names: const ['By time', 'By app'],
              chosen: _isByApp ? 1 : 0,
              isOnPine: true,
              onChosen: (i) => setState(() => _isByApp = i == 1),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      if (!canRead)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Panel(
            children: [
              ListTile(
                leading: const Sign(Icons.warning_amber, hue: Hues.coral),
                title: const Text('Let the app see notifications'),
                subtitle: const Text('Without that nothing can be kept'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _radar.phone?.open(PhonePage.access),
              ),
            ],
          ),
        ),
    ];

    if (_isByApp) {
      return ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ...top,
          const SizedBox(height: 8),
          for (final a in apps)
            _AppRow(
              name: a.name,
              app: a.app,
              all: a.all,
              onTap: () {
                Touch.pick();
                setState(() {
                  _app = a.app;
                  _isByApp = false;
                  _isMissedOnly = false;
                  _hour = null;
                });
              },
            ),
          if (apps.isEmpty) _nothing(all),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: top.length + 1 + (shown.isEmpty ? 1 : shown.length),
      itemBuilder: (context, i) {
        if (i < top.length) return top[i];
        if (i == top.length) return _filters(apps, app);
        if (shown.isEmpty) return _nothing(all);
        return PastRow(shown[i - top.length - 1]);
      },
    );
  }

  Widget _nothing(List<Past> all) => all.isEmpty
      ? Hint(
          icon: Icons.notifications_none,
          title: 'Nothing came in',
          text: _isToday
              ? 'New notifications show up here. Pull down to look again.'
              : 'No notification was kept on this day.',
        )
      : const PanelNote('Nothing here. Tap All, or the column again.');

  Widget _filters(
    List<({String app, String name, List<Past> all})> apps,
    String? app,
  ) {
    Widget chip(
      String name, {
      required bool isOn,
      required VoidCallback onTap,
    }) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(name),
        selected: isOn,
        showCheckmark: false,
        onSelected: (_) {
          Touch.pick();
          setState(onTap);
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
          child: Row(
            children: [
              chip(
                'All',
                isOn: !_isMissedOnly && app == null && _hour == null,
                onTap: () {
                  _isMissedOnly = false;
                  _app = _hour = null;
                },
              ),
              chip(
                'Not opened',
                isOn: _isMissedOnly,
                onTap: () => _isMissedOnly = !_isMissedOnly,
              ),
              for (final a in apps)
                chip(
                  a.name,
                  isOn: a.app == app,
                  onTap: () => _app = a.app == app ? null : a.app,
                ),
            ],
          ),
        ),
        PanelHeading(
          _hour != null
              ? '${timeInWords(_hour! * 60)} to ${timeInWords((_hour! + 1) % 24 * 60)}'
              : _isMissedOnly
              ? 'You may have missed these'
              : 'Newest first',
        ),
      ],
    );
  }
}

class _AppRow extends StatelessWidget {
  final String name;
  final String app;
  final List<Past> all;
  final VoidCallback onTap;

  const _AppRow({
    required this.name,
    required this.app,
    required this.all,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missed = all.where((p) => p.isMissed).length;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 20, 13),
        child: Row(
          children: [
            AppIcon(app, key: ValueKey(app)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  DayLine(all),
                  if (missed > 0)
                    Text(
                      '$missed not opened',
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Text(
              '${all.length}',
              style: theme.textTheme.headlineSmall,
              semanticsLabel: count(all.length, 'notification'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A notification in the list. It opens in full.
class PastRow extends StatelessWidget {
  final PastLine line;

  /// Whether the day has to be told too.
  final bool showsDay;

  const PastRow(this.line, {this.showsDay = false, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = line.last;
    final quiet = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final time = timeInWords(p.at.hour * 60 + p.at.minute);
    return InkWell(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => PastSheet(line),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 18, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(p.app, key: ValueKey(p.app)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          p.title,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(time, style: quiet.copyWith(fontSize: 13)),
                    ],
                  ),
                  if (p.words.isNotEmpty)
                    Text(
                      p.words,
                      style: quiet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 3),
                  _State(
                    p.state,
                    more: [
                      if (line.all.length > 1)
                        count(line.all.length, 'message'),
                      if (showsDay) '${p.at.day} ${monthOf(p.at)}',
                    ].join(', '),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _State extends StatelessWidget {
  final PastState state;
  final String more;

  const _State(this.state, {this.more = ''});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: state.hue, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          more.isEmpty ? state.label : '${state.label}, $more',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

/// One notification in full, and what to do with it.
class PastSheet extends StatelessWidget {
  final PastLine line;

  const PastSheet(this.line, {super.key});

  /// Without who said it, and not longer than a title.
  static String titleFrom(Past p) {
    final first = p.words.split('\n').first;
    final said = RegExp(r'^[^:]{1,40}: (.+)$').firstMatch(first)?.group(1);
    final text = (said ?? first).trim();
    if (text.isEmpty) return p.title;
    return text.length > 80 ? '${text.substring(0, 79).trimRight()}…' : text;
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final book = radar.past;
    final theme = Theme.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final p = line.last;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(p.app),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.title, style: theme.textTheme.titleLarge),
                    Text(
                      '${p.appName}, ${dayInWords(p.at, radar.now)}, '
                      '${timeInWords(p.at.hour * 60 + p.at.minute)}',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final one in line.all.reversed)
            if (one.words.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SelectableText(
                  one.words,
                  style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
                ),
              ),
          _State(p.state),
          const SizedBox(height: 18),
          if (!p.isCode) ...[
            FilledButton(
              onPressed: () {
                final title = titleFrom(p);
                navigator
                  ..pop()
                  ..push(
                    MaterialPageRoute<void>(
                      builder: (_) => DueScreen(title: title),
                    ),
                  );
              },
              child: const Text('Add as a deadline'),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    navigator.pop();
                    radar.phone?.openApp(p.app);
                  },
                  child: Text('Open ${p.appName}', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    navigator.pop();
                    await book.delete(line);
                    Touch.done();
                    showDone(messenger, 'Deleted from the history');
                  },
                  child: const Text('Delete'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () async {
              navigator.pop();
              final off = book.choice.off;
              await book.choose(off: {...off, p.app});
              showDone(
                messenger,
                'New ones from ${p.appName} are not kept',
                onUndo: () => book.choose(off: off),
              );
            },
            child: Text('Stop keeping ${p.appName}'),
          ),
        ],
      ),
    );
  }
}

/// What the history is, before the student turns it on.
class HistoryOff extends StatefulWidget {
  final PastBook book;

  const HistoryOff(this.book, {super.key});

  @override
  State<HistoryOff> createState() => _HistoryOffState();
}

class _HistoryOffState extends State<HistoryOff> {
  late var _days = widget.book.choice.days;
  var _isBusy = false;

  Future<void> _turnOn() async {
    final radar = RadarScope.of(context);
    setState(() => _isBusy = true);
    await widget.book.choose(isOn: true, days: _days);
    await radar.sawPast();
    Touch.done();
    if (radar.phoneState?.canRead == false) {
      await radar.phone?.open(PhonePage.access);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget fact(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const ColoredBox(
          color: Hues.pine,
          child: SizedBox(
            height: 190,
            child: CustomPaint(painter: _Tray(), size: Size.infinite),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Swept it away too fast? Find it here.',
                style: theme.textTheme.headlineSmall?.copyWith(height: 1.15),
              ),
              const SizedBox(height: 6),
              Text(
                'The notifications of all your apps, in order.',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              fact(
                Icons.lock_outline,
                'They stay on this phone and are in no backup',
              ),
              fact(
                Icons.password,
                'One-time codes the app recognises are not kept',
              ),
              fact(
                Icons.schedule,
                'It starts now. Android does not give older ones',
              ),
              const SizedBox(height: 10),
              DaysChoice(
                days: _days,
                onChanged: (days) => setState(() => _days = days),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _isBusy ? null : _turnOn,
                child: const Text('Turn on history'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PastApps()),
                ),
                child: const Text('Leave some apps out'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How long it is kept.
class DaysChoice extends StatelessWidget {
  final int days;
  final ValueChanged<int> onChanged;

  const DaysChoice({required this.days, required this.onChanged, super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text('Keep for', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(width: 14),
      Expanded(
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 7, label: Text('7 days')),
            ButtonSegment(value: 30, label: Text('30 days')),
          ],
          selected: {days},
          onSelectionChanged: (chosen) {
            Touch.pick();
            onChanged(chosen.single);
          },
        ),
      ),
    ],
  );
}

/// Notifications that fall into a tray instead of being gone.
class _Tray extends CustomPainter {
  const _Tray();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate((size.width - 346 * size.height / 218) / 2, 0)
      ..scale(size.height / 218);
    void card(Offset at, double turn, Color ground, Color app, Color ink) {
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(turn);
      RRect bar(double x, double y, double w, double h, double r) =>
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          );
      canvas
        ..drawRRect(bar(-75, -21, 150, 42, 13), Paint()..color = ground)
        ..drawCircle(const Offset(-53, 0), 11, Paint()..color = app)
        ..drawRRect(bar(-33, -9, 62, 7, 3.5), Paint()..color = ink)
        ..drawRRect(
          bar(-33, 4, 90, 5, 2.5),
          Paint()..color = ink.withValues(alpha: 0.45),
        )
        ..restore();
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(93, 0, 160, 9),
        const Radius.circular(4.5),
      ),
      Paint()..color = const Color(0xFF165A4E),
    );
    card(
      const Offset(120, 48),
      -0.16,
      Hues.mint,
      const Color(0xFF1FA855),
      Hues.ink,
    );
    card(
      const Offset(235, 86),
      0.14,
      Colors.white,
      const Color(0xFFD64B3C),
      Hues.ink,
    );
    card(
      const Offset(138, 126),
      -0.05,
      Hues.coral,
      const Color(0xFF2E5FA8),
      Hues.coralInk,
    );
    canvas.drawPath(
      Path()
        ..moveTo(48, 160)
        ..lineTo(112, 160)
        ..quadraticBezierTo(120, 160, 123, 168)
        ..quadraticBezierTo(127, 179, 139, 179)
        ..lineTo(207, 179)
        ..quadraticBezierTo(219, 179, 223, 168)
        ..quadraticBezierTo(226, 160, 234, 160)
        ..lineTo(298, 160)
        ..lineTo(284, 218)
        ..lineTo(62, 218)
        ..close(),
      Paint()..color = Hues.sun,
    );
  }

  @override
  bool shouldRepaint(_Tray old) => false;
}

/// Which apps the history leaves out.
class PastApps extends StatefulWidget {
  const PastApps({super.key});

  @override
  State<PastApps> createState() => _PastAppsState();
}

class _PastAppsState extends State<PastApps> {
  List<PhoneApp>? _apps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final radar = RadarScope.of(context);
      await radar.past.load();
      final apps = await radar.phone?.apps() ?? const [];
      if (mounted) setState(() => _apps = apps);
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = RadarScope.of(context).past;
    final apps = _apps;
    return Scaffold(
      appBar: AppBar(title: const Text('Apps in the history')),
      body: apps == null
          ? const LinearProgressIndicator()
          : ListenableBuilder(
              listenable: book,
              builder: (context, _) => ListView.builder(
                padding: EdgeInsets.only(
                  bottom: 32 + MediaQuery.paddingOf(context).bottom,
                ),
                itemCount: apps.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return const PanelNote(
                      'Turn off the apps whose notifications should not be '
                      'kept, such as your bank.',
                    );
                  }
                  final app = apps[i - 1];
                  final off = book.choice.off;
                  return SwitchRow(
                    key: ValueKey(app.id),
                    leading: AppIcon(app.id),
                    title: Text(app.name),
                    value: !off.contains(app.id),
                    onChanged: (on) => book.choose(
                      off: on ? ({...off}..remove(app.id)) : {...off, app.id},
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// Looks for words in all that is kept.
class PastSearch extends StatefulWidget {
  const PastSearch({super.key});

  @override
  State<PastSearch> createState() => _PastSearchState();
}

class _PastSearchState extends State<PastSearch> {
  List<Past>? _found;
  var _asked = 0;

  Future<void> _find(String words) async {
    final asked = ++_asked;
    final found = words.trim().isEmpty
        ? null
        : await RadarScope.of(context).past.find(words.trim());
    if (mounted && asked == _asked) setState(() => _found = found);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final lines = found == null ? const <PastLine>[] : linesOf(found);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          onChanged: _find,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search the history',
            border: InputBorder.none,
          ),
        ),
      ),
      body: found != null && lines.isEmpty
          ? const Hint(
              icon: Icons.search_off,
              title: 'Nothing found',
              text: 'Try another word, a name or the name of the app.',
            )
          : ListView.builder(
              padding: EdgeInsets.only(
                bottom: 32 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: lines.length,
              itemBuilder: (context, i) => PastRow(lines[i], showsDay: true),
            ),
    );
  }
}
