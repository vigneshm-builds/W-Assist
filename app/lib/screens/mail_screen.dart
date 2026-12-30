import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mail.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import 'apps_screen.dart';

/// Which mails are read, and what became of them.
class MailScreen extends StatelessWidget {
  const MailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final accounts = radar.mailAccounts;
    final senders = radar.senders.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Mails and other apps')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          PanelNote(
            'Only what a notification shows can be read. That needs no password '
            'and no internet. A mail without a notification is not seen.',
          ),
          if (radar.phoneState?.canRead == false)
            Panel(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.error_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: const Text('Notification access is off'),
                  subtitle: const Text('Tap to turn it on.'),
                  onTap: () => radar.phone?.open(PhonePage.access),
                ),
              ],
            ),
          Panel(
            children: [
              ListTile(
                leading: const Sign(Icons.apps),
                title: const Text('Choose the apps'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AppsScreen()),
                ),
              ),
            ],
          ),
          if (radar.mailApps.isNotEmpty) ...[
            PanelHeading('What came in'),
            PanelNote(
              accounts.isEmpty
                  ? 'Nothing has come in yet. Each account and app appears here '
                        'with its first notification.'
                  : 'Turn off what should not be read. Compare this with your '
                        'inbox now and then.',
            ),
            if (accounts.isNotEmpty)
              Panel(
                children: [
                  for (final account in accounts)
                    SwitchRow(
                      title: Text(account.name),
                      subtitle: Text(_seen(radar, account.id)),
                      value: radar.isMailRead(account),
                      onChanged: (on) => radar.setMailRead(account, on),
                    ),
                ],
              ),
          ],
          if (senders.isNotEmpty) ...[
            PanelHeading('Senders you decided on'),
            Panel(
              children: [
                for (final MapEntry(key: sender, value: rule) in senders)
                  ListTile(
                    title: Text(sender),
                    subtitle: Text(
                      rule == SenderRule.always ? 'Always listed' : 'Left out',
                    ),
                    trailing: IconButton(
                      onPressed: () => radar.setSender(sender, null),
                      tooltip: 'Forget $sender',
                      icon: const Icon(Icons.close),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _seen(Radar radar, String id) {
    final account = radar.mailAccounts.firstWhere((a) => a.id == id);
    final seen = radar.mailSeen(account);
    if (seen == null) return mailAppName(mailAccount(id).app);
    final last = dueInWords(
      DueDate(
        day: DateTime(seen.last.year, seen.last.month, seen.last.day),
        minuteOfDay: seen.last.hour * 60 + seen.last.minute,
      ),
      radar.now,
    );
    int n(MailFate fate) => seen.counts[fate] ?? 0;
    return 'Last one $last: ${seen.fate.words}.\n'
        'So far ${n(MailFate.important)} important, '
        '${n(MailFate.unsure)} not sure, '
        '${n(MailFate.promotion) + n(MailFate.code)} left out.';
  }
}
