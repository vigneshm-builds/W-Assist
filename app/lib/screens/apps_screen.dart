import 'package:material_ui/material_ui.dart';

import '../core/apps.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import '../ui/touch.dart';
import 'groups_list.dart';
import 'mail_screen.dart';

/// Which apps are read, changed at any time.
class AppsScreen extends StatelessWidget {
  const AppsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return Scaffold(
      appBar: AppBar(title: const Text('Apps to read')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            'Only the apps you light up. No deadline is looked for in the others. '
            'They are only read for whom you let wake you, and kept in the '
            'history if you turned that on.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          AppsGrid(
            chosen: radar.readApps,
            onChanged: (app, on) => radar.setApp(app, on),
          ),
          const SizedBox(height: 16),
          Panel(
            margin: EdgeInsets.zero,
            indent: 74,
            children: [
              ListTile(
                leading: const Sign(Icons.forum_outlined),
                title: const Text('Choose the groups and chats'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const GroupsScreen()),
              ),
              ListTile(
                leading: const Sign(Icons.mail_outline, hue: Hues.coral),
                title: const Text('Mails and what other apps say'),
                subtitle: const Text('What was listed and what was left out'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const MailScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The apps that are on and those most need, and a way to the others.
class AppsGrid extends StatefulWidget {
  final Set<String> chosen;
  final void Function(PhoneApp app, bool isOn) onChanged;

  const AppsGrid({required this.chosen, required this.onChanged, super.key});

  @override
  State<AppsGrid> createState() => _AppsGridState();
}

class _AppsGridState extends State<AppsGrid> {
  List<PhoneApp>? _apps;

  /// Stays in sight once it was on, for a second thought.
  final _shown = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final apps = await RadarScope.of(context).phone?.apps();
      if (mounted) setState(() => _apps = apps ?? const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    if (apps == null) return const LinearProgressIndicator();
    _shown.addAll(widget.chosen);
    final byId = {for (final a in apps) a.id: a};
    final cards = [
      for (final id in suggestedApps) ?byId[id],
      for (final a in apps)
        if (_shown.contains(a.id) && !suggestedApps.contains(a.id)) a,
    ];
    final isWide = MediaQuery.textScalerOf(context).scale(16) > 22;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final app in cards)
                SizedBox(
                  width: isWide ? box.maxWidth : (box.maxWidth - 12) / 2,
                  key: ValueKey(app.id),
                  child: _AppCard(
                    app,
                    isOn: widget.chosen.contains(app.id),
                    onTap: () {
                      Touch.pick();
                      widget.onChanged(app, !widget.chosen.contains(app.id));
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          margin: EdgeInsets.zero,
          children: [
            ListTile(
              leading: const Sign(Icons.search),
              title: const Text('All other apps'),
              subtitle: const Text('Find one on this phone'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _AllApps(
                    apps: apps,
                    chosen: {...widget.chosen},
                    onChanged: widget.onChanged,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AppCard extends StatelessWidget {
  final PhoneApp app;
  final bool isOn;
  final VoidCallback onTap;

  const _AppCard(this.app, {required this.isOn, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final paper = isOn
        ? (isDark ? const Color(0xFF1F7264) : Hues.pine)
        : scheme.surfaceContainerLowest;
    final ink = isOn ? Colors.white : scheme.onSurface;
    return Semantics(
      checked: isOn,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppIcon(app.id),
                      Icon(
                        isOn ? Icons.check_circle : Icons.circle_outlined,
                        size: 28,
                        color: isOn ? Hues.mint : scheme.outline,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    app.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isOn ? howRead(app.id) : 'Off',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isOn
                          ? const Color(0xFFC4E2D8)
                          : scheme.onSurfaceVariant,
                    ),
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

/// The app's own icon, as the student knows it.
class AppIcon extends StatefulWidget {
  final String app;

  const AppIcon(this.app, {super.key});

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  static final _known = <String, ImageProvider?>{};

  @override
  void initState() {
    super.initState();
    if (_known.containsKey(widget.app)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final png = await RadarScope.of(context).phone?.appIcon(widget.app);
      _known[widget.app] = png == null ? null : MemoryImage(png);
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final icon = _known[widget.app];
    return icon == null
        ? Sign(
            mailAppIds.contains(widget.app)
                ? Icons.mail_outline
                : isWhatsApp(widget.app) || chatApps.contains(widget.app)
                ? Icons.forum_outlined
                : Icons.apps,
          )
        : Image(image: icon, width: 42, height: 42, excludeFromSemantics: true);
  }
}

class _AllApps extends StatefulWidget {
  final List<PhoneApp> apps;
  final Set<String> chosen;
  final void Function(PhoneApp app, bool isOn) onChanged;

  const _AllApps({
    required this.apps,
    required this.chosen,
    required this.onChanged,
  });

  @override
  State<_AllApps> createState() => _AllAppsState();
}

class _AllAppsState extends State<_AllApps> {
  late final _chosen = widget.chosen;
  var _wanted = '';

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final a in widget.apps)
        if (a.name.toLowerCase().contains(_wanted.trim().toLowerCase())) a,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('All apps')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              onChanged: (text) => setState(() => _wanted = text),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Name of the app',
              ),
            ),
          ),
          if (found.isEmpty) const PanelNote('No app has this name.'),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.only(
                bottom: 24 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: found.length,
              itemBuilder: (context, i) {
                final app = found[i];
                final isOn = _chosen.contains(app.id);
                return SwitchRow(
                  key: ValueKey(app.id),
                  leading: AppIcon(app.id),
                  title: Text(app.name),
                  subtitle: isOn ? Text(howRead(app.id)) : null,
                  value: isOn,
                  onChanged: (on) {
                    setState(
                      () => on ? _chosen.add(app.id) : _chosen.remove(app.id),
                    );
                    widget.onChanged(app, on);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The groups and chats to read.
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Groups to read')),
    body: ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: const [GroupsList()],
    ),
  );
}
