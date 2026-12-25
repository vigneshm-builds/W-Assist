import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mail.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../data/phone.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';

/// Which mails are read, and what became of them.
class MailScreen extends StatefulWidget {
  const MailScreen({super.key});

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> {
  List<String>? _installed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final apps = await RadarScope.of(context).phone?.mailApps();
      if (mounted) setState(() => _installed = apps ?? const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final apps = {...?_installed, ...radar.mailApps}.toList()..sort();
    final accounts = radar.mailAccounts;
    final senders = radar.senders.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Mail')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          PanelNote(
            'The app reads the notifications of your mail app, as it does for '
            'WhatsApp. It needs no password and no internet. A mail without a '
            'notification is not seen.',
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
          PanelHeading('Mail apps to read'),
          if (_installed != null && apps.isEmpty)
            PanelNote(
              'No mail app that can be read was found. Gmail, Outlook, Yahoo '
              'Mail and Samsung Email work.',
            ),
          if (apps.isNotEmpty)
            Panel(
              indent: 64,
              children: [
                for (final app in apps)
                  SwitchListTile(
                    secondary: const Icon(Icons.mail_outline),
                    title: Text(mailAppName(app)),
                    value: radar.mailApps.contains(app),
                    onChanged: (on) => radar.setMailApp(app, on),
                  ),
              ],
            ),
          if (radar.mailApps.isNotEmpty) ...[
            PanelHeading('Mail check'),
            PanelNote(
              accounts.isEmpty
                  ? 'No mail has come in yet. Each account appears here with '
                        'its first new mail. If one does not, turn on its '
                        'notifications in the mail app.'
                  : 'Turn off the accounts that should not be read. Compare '
                        'this with your inbox now and then.',
            ),
            if (accounts.isNotEmpty)
              Panel(
                children: [
                  for (final account in accounts)
                    SwitchListTile(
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
    return 'Last mail $last: ${seen.fate.words}.\n'
        'So far ${n(MailFate.important)} important, '
        '${n(MailFate.unsure)} not sure, '
        '${n(MailFate.promotion) + n(MailFate.code)} left out.';
  }
}
