import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../core/category.dart';
import '../core/changes.dart';
import '../core/home_list.dart';
import '../core/past.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/radar_store.dart';
import '../ui/bar_views.dart';
import '../ui/category_look.dart';
import '../ui/panel.dart';
import '../ui/radar_dial.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import '../ui/week_strip.dart';
import 'alarm_tile.dart';
import 'alarms_tab.dart';
import 'backup.dart';
import 'deadline_row.dart';
import 'detail_screen.dart';
import 'due_screen.dart';
import 'findings.dart';
import 'import_screen.dart';
import 'history_tab.dart';
import 'learned_screen.dart';
import 'mail_screen.dart';
import 'question_card.dart';
import 'settings_screen.dart';
import 'share_screen.dart';
import 'setup_screen.dart';
import 'sources_tab.dart';
import 'update_screen.dart';

/// After how long a new export is suggested.
const _freshDays = 7;

/// After how long without a message the group may be muted.
const _silentDays = 3;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// "Today" may be another day by now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  var _tab = 0;

  /// Of the first tab: the radar, the week or what is done.
  var _view = 0;

  void _go(int tab) {
    if (tab != _tab) Touch.pick();
    setState(() {
      // A tap on the tab one is in leads back to its start.
      if (tab == 0 && _tab == 0) _view = 0;
      _tab = tab;
    });
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final isEmpty =
        radar.isReady &&
        radar.deadlines.isEmpty &&
        radar.important.isEmpty &&
        radar.unsure.isEmpty;
    final isFirst = isEmpty && radar.questions.isEmpty;
    final tab = radar.isReady ? _tab : 0;
    final view = tab == 0 && radar.isReady && !isFirst ? _view : 0;
    final news = radar.important.length + radar.unsure.length;
    final isRadar = tab == 0 && view == 0 && radar.isReady;
    final ground = isRadar || tab == 2 || tab == 4
        ? Hues.pine
        : tab == 3
        ? Hues.night
        : null;
    final coming = radar.isReady ? comingUp(radar) : const <Deadline>[];
    return PopScope(
      canPop: tab == 0 && view == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = _view = 0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              isRadar && coming.isNotEmpty
                  ? '${coming.length} on your radar'
                  : tab == 0
                  ? const ['Your radar', 'Your week', 'Done'][view]
                  : const ['Notices', 'History', 'Alarms', 'Sources'][tab - 1],
            ),
          ),
          backgroundColor: ground,
          foregroundColor: ground == null ? null : Colors.white,
          titleTextStyle: ground != null
              ? Theme.of(context).appBarTheme.titleTextStyle
                    ?.copyWith(color: Colors.white)
              : null,
          actions: [
            if (view == 1 && ShareScreen.groupsOf(radar).isNotEmpty)
              IconButton(
                onPressed: () => _open(const ShareScreen()),
                tooltip: 'Share with class',
                icon: const Icon(Icons.share_outlined),
              ),
            if (tab == 2)
              IconButton(
                onPressed: () => _open(const PastSearch()),
                tooltip: 'Search the history',
                icon: const Icon(Icons.search),
              ),
            if (!isEmpty && (tab == 0 || tab == 4))
              IconButton(
                onPressed: () => _open(const ImportScreen()),
                tooltip: 'Import chat',
                icon: const Icon(Icons.upload_file_outlined),
              ),
            IconButton(
              onPressed: () => _open(const SettingsScreen()),
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 4),
          ],
          bottom: tab > 0 || isFirst || !radar.isReady
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(62),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: BarViews(
                      names: const ['Radar', 'Week', 'Done'],
                      chosen: view,
                      isOnPine: isRadar,
                      onChosen: (i) => setState(() => _view = i),
                    ),
                  ),
                ),
        ),
        floatingActionButton: isEmpty || tab > 0 || view > 1
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _open(const DueScreen()),
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
        bottomNavigationBar: !radar.isReady
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: _go,
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.radar),
                    label: 'Radar',
                  ),
                  NavigationDestination(
                    icon: Badge.count(
                      count: news,
                      isLabelVisible: news > 0,
                      child: const Icon(Icons.campaign_outlined),
                    ),
                    selectedIcon: Badge.count(
                      count: news,
                      isLabelVisible: news > 0,
                      child: const Icon(Icons.campaign),
                    ),
                    label: 'Notices',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.history),
                    label: 'History',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.alarm),
                    label: 'Alarms',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.hub_outlined),
                    selectedIcon: Icon(Icons.hub),
                    label: 'Sources',
                  ),
                ],
              ),
        body: !radar.isReady
            ? const _Loading()
            : isFirst && tab == 0
            ? _Empty(
                notes: _notes(radar),
                chats: radar.chats,
                onImport: () => _open(const ImportScreen()),
                onAdd: () => _open(const DueScreen()),
                onSetup: radar.isReadingWanted
                    ? null
                    : () => _open(const SetupScreen()),
              )
            : switch ((tab, view)) {
                (0, 0) => _Home(
                  key: const PageStorageKey('radar'),
                  coming: coming,
                  notes: _notes(radar),
                  onQuestions: () => _open(const QuestionsScreen()),
                  onWeek: () => setState(() => _view = 1),
                  onHistory: () => _go(2),
                ),
                (0, 1) => const _Due(key: PageStorageKey('due')),
                (0, _) => const _Past(key: PageStorageKey('past')),
                (1, _) => NewsList(
                  key: const PageStorageKey('news'),
                  onUnsure: () => _open(const NotSureScreen()),
                  onMail: () => _open(const MailScreen()),
                  onLeftOut: () => _open(const LeftOutScreen()),
                ),
                (2, _) => const HistoryTab(),
                (3, _) => const AlarmsTab(key: PageStorageKey('alarms')),
                _ => SourcesTab(
                  key: const PageStorageKey('sources'),
                  listed: coming.length,
                ),
              },
      ),
    );
  }

  Widget _notes(Radar radar) => _Notes(
    radar: radar,
    onSetup: () => _open(const SetupScreen()),
    onSettings: () => _open(const SettingsScreen()),
  );
}

/// What is still to come, the next first.
List<Deadline> comingUp(Radar radar) {
  final sections = sectionsOf(radar.deadlines, radar.now);
  return [
    for (final d in [
      ...sections[Section.nextDays]!,
      ...sections[Section.later]!,
    ])
      if (!d.flags.contains(DeadlineFlag.postponedNoDate)) d,
  ];
}

/// The radar, and below it what is closest and what needs the student.
class _Home extends StatelessWidget {
  final List<Deadline> coming;
  final Widget notes;
  final VoidCallback onQuestions;
  final VoidCallback onWeek;
  final VoidCallback onHistory;

  const _Home({
    required this.coming,
    required this.notes,
    required this.onQuestions,
    required this.onWeek,
    required this.onHistory,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final questions = radar.questions;
    final missed = radar.missed;
    final overdue = sectionsOf(radar.deadlines, now)[Section.overdue]!;
    void open(Deadline d) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => DetailScreen(d.id)));
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ColoredBox(
          color: Hues.pine,
          child: Column(
            children: [
              RadarDial(
                now: now,
                blips: [
                  for (final d in coming.take(mostBlips))
                    (
                      deadline: d,
                      category: radar.categoryOfDeadline(d),
                      isUrgent: isUrgent(d, now),
                    ),
                ],
                onOpen: open,
              ),
              Container(
                height: 28,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
              ),
            ],
          ),
        ),
        notes,
        if (coming.isEmpty)
          const PanelNote('Nothing is coming up. New deadlines appear here.')
        else
          _Closest(coming.first, onTap: () => open(coming.first)),
        if (coming.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () {
                  Touch.pick();
                  onWeek();
                },
                child: Text('See all ${coming.length} by day'),
              ),
            ),
          ),
        if (overdue.isNotEmpty) ...[
          PanelHeading(
            'Overdue',
            count: overdue.length,
            color: Theme.of(context).colorScheme.error,
          ),
          Panel(
            indent: 68,
            children: [
              for (final d in overdue)
                DeadlineRow(d, isAlone: true, key: ValueKey(d.id)),
            ],
          ),
        ],
        if (questions.isNotEmpty) ...[
          PanelHeading('Needs your answer', count: questions.length),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: QuestionCard(
              key: ValueKey((
                questions.first.groupId,
                questions.first.question.id,
              )),
              asked: questions.first,
              onMore: onQuestions,
            ),
          ),
          if (questions.length > 1)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: onQuestions,
                  child: Text('See all ${questions.length} questions'),
                ),
              ),
            ),
        ],
        _Unopened(onHistory),
        if (missed.isNotEmpty) _Missed(missed),
        const SizedBox(height: 96),
      ],
    );
  }
}

/// The deadline that comes first, large.
class _Closest extends StatelessWidget {
  final Deadline deadline;
  final VoidCallback onTap;

  const _Closest(this.deadline, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final now = RadarScope.of(context).now;
    final text = Theme.of(context).textTheme;
    final days = daysBetween(now, deadline.due.day);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Hues.coral,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Hues.coralInk),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Closest to you',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          titleInWords(deadline.title),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: text.headlineSmall?.copyWith(
                            color: Hues.coralInk,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dueInWords(deadline.due, now),
                          style: const TextStyle(fontSize: 16),
                        ),
                        if (alarmInWords(context, deadline) case final alarm?)
                          Row(
                            children: [
                              const Icon(Icons.alarm, size: 20),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  alarm,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (warningFor(deadline, now) case final warning?)
                          Text(
                            warning,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        if (isUnlikely(deadline, now)) const Text(unlikelyText),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  if (days < 2)
                    Text(
                      howLong(deadline.due.day, now),
                      style: text.titleLarge?.copyWith(color: Hues.coralInk),
                    )
                  else
                    Column(
                      children: [
                        Text(
                          '$days',
                          style: text.displaySmall?.copyWith(
                            fontSize: 48,
                            height: 1,
                            color: Hues.coralInk,
                          ),
                        ),
                        const Text(
                          'days left',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The open deadlines: the week ahead on top, then each day.
class _Due extends StatefulWidget {
  const _Due({super.key});

  @override
  State<_Due> createState() => _DueState();
}

class _DueState extends State<_Due> {
  static const _kept = 'week-choice';

  DateTime? _day;
  Category? _category;

  /// The choice outlives a visit to another tab.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final kept = PageStorage.of(context).readState(context, identifier: _kept);
    if (kept case (final DateTime? day, final Category? category)) {
      _day = day;
      _category = category;
    }
  }

  void _choose(DateTime? day, Category? category) {
    Touch.pick();
    setState(() {
      _day = day;
      _category = category;
    });
    PageStorage.of(context)
        .writeState(context, (day, category), identifier: _kept);
  }

  /// One card for each day of [deadlines], which are in order.
  List<Widget> _cards(
    List<Deadline> deadlines, {
    required bool showsCategory,
    bool showsDay = true,
  }) {
    final days = <DateTime, List<Deadline>>{};
    for (final d in deadlines) {
      (days[d.due.day] ??= []).add(d);
    }
    return [
      for (final MapEntry(key: day, value: all) in days.entries)
        DayCard(
          all,
          showsCategory: showsCategory,
          showsDay: showsDay,
          key: ValueKey(day),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final open = [
      for (final d in radar.deadlines)
        if ((sectionOf(d, now) ?? Section.done).index <= Section.later.index) d,
    ];
    final categories = {for (final d in open) d: radar.categoryOfDeadline(d)};
    final kinds = {
      for (final c in Category.values)
        if (categories.containsValue(c)) c,
    };
    final category = kinds.contains(_category) ? _category : null;
    final shown = [
      for (final d in open)
        if (category == null || categories[d] == category) d,
    ];
    final counts = <DateTime, int>{};
    for (final d in shown) {
      if (d.flags.contains(DeadlineFlag.postponedNoDate)) continue;
      counts[d.due.day] = (counts[d.due.day] ?? 0) + 1;
    }
    final day = _day == null || daysBetween(now, _day!) < 0 ? null : _day;
    final sections = sectionsOf(shown, now);
    final overdue = sections[Section.overdue]!;
    final next = sections[Section.nextDays]!;
    final later = sections[Section.later]!;
    final onDay = [
      for (final d in [...overdue, ...next, ...later])
        if (d.due.day == day) d,
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        WeekStrip(
          today: DateTime(now.year, now.month, now.day),
          selected: day,
          counts: counts,
          onSelect: (day) => _choose(day, _category),
        ),
        if (kinds.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                for (final c in [null, ...kinds])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c?.label ?? 'All'),
                      showCheckmark: false,
                      avatar: c == null ? null : CategoryIcon(c, size: 24),
                      selected: c == category,
                      onSelected: (_) =>
                          _choose(_day, c == category ? null : c),
                    ),
                  ),
              ],
            ),
          ),
        if (day != null) ...[
          PanelHeading('${howLong(day, now)}, ${dayInWords(day, now)}'),
          if (onDay.isEmpty) const PanelNote('Nothing due.'),
          ..._cards(onDay, showsCategory: kinds.length > 1, showsDay: false),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => setState(() => _day = null),
                child: const Text('Show all days'),
              ),
            ),
          ),
        ] else ...[
          if (overdue.isNotEmpty) ...[
            PanelHeading(
              'Overdue',
              count: overdue.length,
              color: Theme.of(context).colorScheme.error,
            ),
            ..._cards(overdue, showsCategory: kinds.length > 1),
          ],
          const PanelHeading('Next 7 days'),
          if (next.isEmpty)
            PanelNote(overdue.isEmpty ? 'Nothing due.' : 'Nothing else due.'),
          ..._cards(next, showsCategory: kinds.length > 1),
          if (later.isNotEmpty) ...[
            const PanelHeading('Later'),
            ..._cards(later, showsCategory: kinds.length > 1),
          ],
          if (radar.chats.isNotEmpty) ...[
            const PanelHeading('What the app has read'),
            Panel(
              children: [
                for (final group in radar.chats)
                  _ChatStatus(
                    group: group,
                    now: now,
                    isRead:
                        radar.isReading &&
                        radar.isRead(group) &&
                        radar.isAppRead(group),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

/// The way to the notifications that were swept away unopened.
class _Unopened extends StatefulWidget {
  final VoidCallback onOpen;

  const _Unopened(this.onOpen);

  @override
  State<_Unopened> createState() => _UnopenedState();
}

class _UnopenedState extends State<_Unopened> with WidgetsBindingObserver {
  List<Past> _all = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
      ..addObserver(this)
      ..addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final all = await RadarScope.of(context).missedPast();
    if (mounted) setState(() => _all = all);
  }

  @override
  Widget build(BuildContext context) {
    if (_all.isEmpty) return const SizedBox.shrink();
    final names = {for (final p in _all) p.title}.toList();
    final more = names.length - 2;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Panel(
        children: [
          ListTile(
            leading: const Sign(Icons.history, hue: Hues.sun),
            title: Text('${count(_all.length, 'notification')} not opened'),
            subtitle: Text(
              more > 0
                  ? '${names.take(2).join(', ')} and $more more'
                  : names.join(' and '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onOpen,
          ),
        ],
      ),
    );
  }
}

/// What changed while the student was away, until they put it away.
class _Missed extends StatefulWidget {
  final List<Change> changes;

  const _Missed(this.changes);

  @override
  State<_Missed> createState() => _MissedState();
}

class _MissedState extends State<_Missed> {
  static const _few = 4;
  var _isWhole = false;

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final all = widget.changes;
    final isCut = !_isWhole && all.length > _few + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeading('What you missed', count: all.length),
        PanelNote('Since ${momentInWords(radar.lookedAt!, radar.now)}'),
        Panel(
          children: [
            for (final c in isCut ? all.take(_few) : all)
              ListTile(
                title: Text(titleInWords(c.title)),
                subtitle: Text(
                  changeInWords(c, radar.now),
                  style: c.kind == ChangeKind.earlier
                      ? TextStyle(
                          color: colors.error,
                          fontWeight: FontWeight.w600,
                        )
                      : null,
                ),
                trailing: c.deadlineId == null
                    ? null
                    : const Icon(Icons.chevron_right),
                onTap: c.deadlineId == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DetailScreen(c.deadlineId!),
                        ),
                      ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                children: [
                  TextButton(
                    onPressed: radar.seeAll,
                    child: const Text('Got it'),
                  ),
                  if (isCut)
                    TextButton(
                      onPressed: () => setState(() => _isWhole = true),
                      child: Text('Show all ${all.length}'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// What is done, cancelled or long over.
class _Past extends StatelessWidget {
  const _Past({super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final sections = sectionsOf(radar.deadlines, radar.now);
    final parts = [
      for (final (section, name) in const [
        (Section.done, 'Done'),
        (Section.cancelled, 'Cancelled'),
        (Section.earlier, 'More than a week ago'),
      ])
        if (sections[section]!.isNotEmpty) (name, sections[section]!),
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (parts.isEmpty)
          const Hint(
            icon: Icons.check_circle_outline,
            title: 'Nothing done yet',
            text: 'Tap the circle of a deadline, or swipe it to the right.',
          ),
        if (sections[Section.done]!.isNotEmpty) _Month(radar),
        for (final (name, all) in parts) ...[
          PanelHeading(name, count: all.length),
          Panel(
            indent: 64,
            children: [
              for (final d in all)
                DeadlineRow(d, isAlone: true, key: ValueKey(d.id)),
            ],
          ),
        ],
      ],
    );
  }
}

/// How much of what is due this month is done.
class _Month extends StatelessWidget {
  final Radar radar;

  const _Month(this.radar);

  @override
  Widget build(BuildContext context) {
    final now = radar.now;
    final due = [
      for (final d in radar.deadlines)
        if (d.status == DeadlineStatus.open &&
            d.due.day.year == now.year &&
            d.due.day.month == now.month)
          d,
    ];
    final done = due.where((d) => d.ticked).length;
    if (done == 0) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.fromLTRB(22, 20, 20, 20),
      decoration: BoxDecoration(
        color: Hues.pine,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$done of ${due.length}',
                  style: text.displaySmall?.copyWith(color: Colors.white),
                ),
                Text(
                  'done of what is due in ${monthOf(now)}',
                  style: text.bodyLarge?.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          ExcludeSemantics(
            child: TweenAnimationBuilder(
              tween: Tween<double>(begin: 0, end: done / due.length),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, part, _) => SizedBox.square(
                dimension: 84,
                child: CircularProgressIndicator(
                  value: part,
                  strokeWidth: 14,
                  strokeCap: StrokeCap.round,
                  color: Hues.sun,
                  backgroundColor: const Color(0xFF1F7264),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What is wrong, if anything, and how much of each chat the app has seen.
class _Notes extends StatelessWidget {
  final Radar radar;
  final VoidCallback onSetup;
  final VoidCallback onSettings;

  const _Notes({
    required this.radar,
    required this.onSetup,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (radar.failed.isNotEmpty)
          _Banner(
            title:
                'Something went wrong with '
                '${radar.failed.map((g) => g.name).join(', ')}',
            text: 'Its deadlines may be missing or out of date.',
            action: 'Try again',
            onAction: radar.load,
            isBad: true,
          ),
        if (radar.hasStopped)
          _Banner(
            title: 'New messages are not being read',
            text: 'Changed deadlines can be missed until this is fixed.',
            action: 'Fix this',
            onAction: onSettings,
            isBad: true,
          )
        else if (!radar.canRemind && radar.deadlines.isNotEmpty)
          _Banner(
            title: 'Reminders are off',
            text: 'Allow notifications to be reminded of your deadlines.',
            action: 'Fix this',
            onAction: onSettings,
            isBad: true,
          )
        else if (radar.phoneState != null &&
            !radar.isReadingWanted &&
            !radar.isSetupPutOff &&
            radar.chats.isNotEmpty)
          _Banner(
            title: 'Let the app read new messages',
            text: 'Then you hear of a changed date without importing again.',
            action: 'Set it up',
            onAction: onSetup,
            onLater: radar.putOffSetup,
          )
        else if (RadarScope.updatesOf(context) case final updates?)
          ListenableBuilder(
            listenable: updates,
            builder: (context, _) => updates.found == null || updates.isPutOff
                ? const SizedBox.shrink()
                : _Banner(
                    title: 'Version ${updates.found!.name} of the app is there',
                    text: 'Your deadlines and choices stay when you update.',
                    action: 'See what is new',
                    onAction: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const UpdateScreen(),
                      ),
                    ),
                    onLater: updates.putOff,
                  ),
          ),
      ],
    );
  }
}

/// How much of a chat the app has seen.
class _ChatStatus extends StatelessWidget {
  final Group group;
  final DateTime now;

  /// Whether its new messages come in by themselves.
  final bool isRead;

  const _ChatStatus({
    required this.group,
    required this.now,
    required this.isRead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seen = group.lastSeen;
    final checked = group.checkedTo;
    final isOld =
        !isAppChat(group.id) &&
        (checked == null || daysBetween(checked, now) > _freshDays);
    final silent = seen == null ? 0 : daysBetween(seen, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(group.name, style: theme.textTheme.titleSmall),
          Text(
            [
              if (seen != null) 'Last message ${momentInWords(seen, now)}.',
              if (checked != null)
                'Fully checked up to ${momentInWords(checked, now)}.',
              if (isRead && seen == null)
                'No message seen yet. If that lasts, check the name in the '
                    'settings, and that the group is not muted.',
              if (isRead && silent >= _silentDays)
                'Nothing new for $silent days: is the group muted?',
              if (isOld) 'Import the chat again to be sure nothing is missing.',
            ].join(' '),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Something the student should set right, above the list.
class _Banner extends StatelessWidget {
  final String title;
  final String text;
  final String action;
  final VoidCallback onAction;
  final VoidCallback? onLater;
  final bool isBad;

  const _Banner({
    required this.title,
    required this.text,
    required this.action,
    required this.onAction,
    this.onLater,
    this.isBad = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      decoration: BoxDecoration(
        color: isBad ? scheme.errorContainer : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(text, style: theme.textTheme.bodyMedium),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              children: [
                if (onLater != null)
                  TextButton(onPressed: onLater, child: const Text('Not now')),
                TextButton(
                  onPressed: onAction,
                  style: isBad
                      ? TextButton.styleFrom(
                          foregroundColor: scheme.onErrorContainer,
                        )
                      : null,
                  child: Text(action),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      LinearProgressIndicator(),
      Padding(
        padding: EdgeInsets.all(24),
        child: Text('Reading your messages'),
      ),
    ],
  );
}

class _Empty extends StatelessWidget {
  final List<Group> chats;
  final VoidCallback onImport;
  final VoidCallback onAdd;

  /// Null when new messages are read already.
  final VoidCallback? onSetup;

  final Widget notes;

  const _Empty({
    required this.notes,
    required this.chats,
    required this.onImport,
    required this.onAdd,
    required this.onSetup,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final setup = onSetup;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const _Welcome(),
        notes,
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                chats.isEmpty
                    ? 'See every deadline before it reaches you'
                    : 'No deadlines in ${chats.map((c) => c.name).join(', ')} yet',
                style: text.headlineMedium?.copyWith(height: 1.12),
              ),
              const SizedBox(height: 12),
              Text(
                'It finds them in your class groups and mails. Import a '
                'WhatsApp chat to begin with what was said already. Your '
                'chats stay on this phone.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 24),
              if (setup != null) ...[
                FilledButton(
                  onPressed: setup,
                  child: const Text('Set up my radar'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Import chat'),
                ),
              ] else
                FilledButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Import chat'),
                ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: onAdd,
                child: const Text('Add a deadline by hand'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => restoreBackup(context),
                child: const Text('Restore a backup'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The radar before there is anything on it.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    Widget sign(double x, double y, IconData icon, Color hue) => Align(
      alignment: Alignment(x, y),
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: hue,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Icon(icon, size: 28, color: Hues.ink),
      ),
    );
    return ExcludeSemantics(
      child: Container(
        height: 300,
        color: Hues.pine,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(child: CustomPaint(painter: Rings())),
            sign(-0.66, -0.55, Icons.forum_outlined, Hues.mint),
            sign(
              0.62,
              -0.72,
              Icons.camera_alt_outlined,
              const Color(0xFFC3A8FF),
            ),
            sign(0.74, 0.28, Icons.mail_outline, Hues.coral),
            sign(-0.6, 0.46, Icons.school_outlined, Hues.sun),
            Align(
              alignment: const Alignment(0, 0.07),
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(32),
                ),
                child: const Icon(
                  Icons.notifications_active_outlined,
                  size: 48,
                  color: Hues.ink,
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                height: 28,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
