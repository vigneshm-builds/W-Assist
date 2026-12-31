import 'package:material_ui/material_ui.dart';

import '../core/updates.dart';
import '../data/phone.dart';
import '../data/releases.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';

/// The version of the app, and a newer one when there is one.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key});

  static Future<void> _try(
    BuildContext context,
    Future<void> Function() work, {
    String? done,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await work();
      if (done != null) showDone(messenger, done);
    } on UpdateException catch (e) {
      showDone(messenger, e.message);
    }
  }

  static Future<void> _look(BuildContext context, Updates updates) async {
    final messenger = ScaffoldMessenger.of(context);
    await _try(context, () async {
      await updates.look();
      if (updates.found == null) {
        showDone(messenger, 'You have the newest version.');
      }
    });
  }

  static Future<void> _install(BuildContext context, Updates updates) async {
    final messenger = ScaffoldMessenger.of(context);
    final step = await updates.install();
    switch (step) {
      case InstallStep.asked:
        break;
      case InstallStep.allowFirst:
        showDone(
          messenger,
          'Allow Deadline Radar to install, come back and tap Install again.',
        );
      case InstallStep.refused:
        showDone(
          messenger,
          'This file is not a newer version of the app. Download it again.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final updates = RadarScope.updatesOf(context)!;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('App version')),
      body: ListenableBuilder(
        listenable: updates,
        builder: (context, _) {
          final found = updates.found;
          final part = updates.part;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Text(
                found == null
                    ? 'You have version ${updates.name}.'
                    : 'Version ${found.name} is there. You have '
                          '${updates.name}.',
                style: text.titleLarge,
              ),
              if (found != null) ...[
                if (found.notes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(found.notes, style: text.bodyLarge),
                ],
                const SizedBox(height: 24),
                if (part != null) ...[
                  LinearProgressIndicator(value: part),
                  const SizedBox(height: 8),
                  Text(
                    '${(part * 100).floor()}% of ${_size(found.size)}',
                    style: text.bodyLarge,
                  ),
                ] else if (updates.isLoaded)
                  FilledButton.icon(
                    onPressed: () => _install(context, updates),
                    icon: const Icon(Icons.system_update_outlined),
                    label: const Text('Install'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => _try(context, updates.load),
                    icon: const Icon(Icons.download_outlined),
                    label: Text('Download, ${_size(found.size)}'),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Android asks you before it installs. Your deadlines and '
                  'choices stay.',
                  style: text.bodyMedium,
                ),
              ] else ...[
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: updates.isLooking
                      ? null
                      : () => _look(context, updates),
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    updates.isLooking ? 'Looking…' : 'Look for a new version',
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Panel(
                margin: EdgeInsets.zero,
                children: [
                  SwitchRow(
                    title: const Text('Look by itself'),
                    subtitle: const Text(
                      'Each time you open the app and about every 30 minutes, '
                      'and tells you when there is a new one. It asks GitHub '
                      'for the newest version and sends nothing about you.',
                    ),
                    value: updates.isOn,
                    onChanged: updates.setOn,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static String _size(int bytes) => '${(bytes / 1000000).ceil()} MB';
}
