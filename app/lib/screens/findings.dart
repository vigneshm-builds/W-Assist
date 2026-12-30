import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mail.dart';
import '../core/wording.dart';
import '../ui/category_look.dart';
import '../ui/closing_row.dart';
import '../ui/mail_text.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import 'wrong_screens.dart';

String _when(DateTime at, DateTime now) => dueInWords(
  DueDate(
    day: DateTime(at.year, at.month, at.day),
    minuteOfDay: at.hour * 60 + at.minute,
  ),
  now,
);

/// What matters without a date, the newest first, and the mails to check.
class NewsList extends StatelessWidget {
  final VoidCallback onUnsure;
  final VoidCallback onMail;
  final VoidCallback onLeftOut;

  const NewsList({
    required this.onUnsure,
    required this.onMail,
    required this.onLeftOut,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final now = radar.now;
    final all = [...radar.important]..sort((a, b) => b.at.compareTo(a.at));
    final parts = <String, List<Finding>>{};
    for (final f in all) {
      final name = switch (daysBetween(f.at, now)) {
        <= 0 => 'Today',
        1 => 'Yesterday',
        < 7 => 'This week',
        _ => 'Earlier',
      };
      (parts[name] ??= []).add(f);
    }
    final hasMail = radar.mailApps.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 32),
      children: [
        if (radar.unsure.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Material(
              color: Hues.pine,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
                leading: const Sign(
                  Icons.mark_email_unread_outlined,
                  hue: Hues.sun,
                ),
                title: Text(
                  '${count(radar.unsure.length, 'mail')} to check',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'The app is not sure whether they matter.',
                  style: TextStyle(color: Color(0xFFC4E2D8)),
                ),
                trailing: const Icon(Icons.chevron_right, color: Colors.white),
                onTap: onUnsure,
              ),
            ),
          ),
        if (all.isEmpty)
          Hint(
            icon: Icons.campaign_outlined,
            title: 'Nothing new',
            text:
                'Results, room changes and mails that matter are listed here '
                'when they name no date. Those with a date are on your radar.',
            action: hasMail
                ? null
                : FilledButton.icon(
                    onPressed: onMail,
                    icon: const Icon(Icons.mail_outline),
                    label: const Text('Read important mails'),
                  ),
          ),
        for (final MapEntry(key: name, value: found) in parts.entries) ...[
          PanelHeading(name),
          Panel(
            indent: 64,
            children: [
              for (final f in found) FindingRow(f, key: ValueKey(f.id)),
            ],
          ),
        ],
        if (radar.leftOut.isNotEmpty) ...[
          const SizedBox(height: 24),
          Panel(
            children: [
              ListTile(
                leading: const Sign(Icons.filter_alt_outlined),
                title: Text('${radar.leftOut.length} left out'),
                subtitle: const Text('Look here when you miss something.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onLeftOut,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Something that matters but has no date.
class FindingRow extends StatelessWidget {
  final Finding finding;

  const FindingRow(this.finding, {super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final theme = Theme.of(context);
    final f = finding;
    final messenger = ScaffoldMessenger.of(context);
    final summary = radar.summaryOfFinding(f);
    void takeBack() => radar.takeBack(f.groupId);
    return ClosingRow(
      id: f.id,
      onDone: () async {
        await radar.tickFinding(f);
        showDone(messenger, 'Marked as done', onUndo: takeBack);
      },
      onRemove: () async {
        await radar.dismissFinding(f);
        showDone(messenger, 'Removed from your list', onUndo: takeBack);
      },
      removeLabel: 'Not important',
      builder: (context, close, {required isClosing}) => Material(
        color: theme.colorScheme.surfaceContainerLowest,
        child: InkWell(
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => FindingScreen(f.id))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            child: Row(
              children: [
                CategoryIcon(radar.categoryOfNews(f), hue: Hues.mint),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleInWords(f.title),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          decoration: isClosing
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      if (summary.isNotEmpty)
                        Text(
                          summary,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      if (summary.isNotEmpty) const SizedBox(height: 3),
                      Text(
                        '${f.sender}, ${momentInWords(f.at, radar.now)}\n'
                        '${radar.sourceName(f.groupId)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Checkbox(
                  value: f.ticked || isClosing,
                  semanticLabel: 'Done: ${f.title}',
                  onChanged: (_) => close(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the message or mail says, as far as the app has it.
class FoundText extends StatelessWidget {
  final String groupId;
  final String messageId;

  const FoundText({required this.groupId, required this.messageId, super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final said = radar.message(groupId, messageId);
    if (said == null) return const SizedBox.shrink();
    return isMailGroup(groupId)
        ? MailText(said)
        : Text(said.text, style: text.bodyLarge);
  }
}

/// Leads from a part of a mail to the whole.
class OpenMail extends StatelessWidget {
  final String groupId;

  const OpenMail(this.groupId, {super.key});

  @override
  Widget build(BuildContext context) {
    final app = mailAccount(groupId).app;
    return ListTile(
      leading: const Icon(Icons.open_in_new),
      title: Text('Open ${mailAppName(app)}'),
      subtitle: const Text('This app sees only the start of a mail.'),
      onTap: () => RadarScope.of(context).phone?.openApp(app),
    );
  }
}

class FindingScreen extends StatelessWidget {
  final String id;

  const FindingScreen(this.id, {super.key});

  Future<void> _do(
    BuildContext context,
    Future<void> Function() edit,
    String done,
    VoidCallback onUndo,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await edit();
    showDone(messenger, done, onUndo: onUndo);
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final f = radar.finding(id);
    if (f == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This is no longer in your list.')),
      );
    }
    final isUnsure = radar.unsure.any((u) => u.id == id);
    final isMail = isMailGroup(f.groupId);
    void takeBack() => radar.takeBack(f.groupId);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Panel(
            margin: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CategoryIcon(radar.categoryOfNews(f), size: 48),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              isUnsure
                                  ? 'Does this mail matter?'
                                  : titleInWords(f.title),
                              style: text.titleLarge,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'From ${f.sender}, ${_when(f.at, radar.now)}\n'
                            '${radar.sourceName(f.groupId)}',
                            style: text.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FoundText(groupId: f.groupId, messageId: f.messageId),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isUnsure)
            UnsureButtons(f, onDone: () => Navigator.of(context).pop())
          else ...[
            FilledButton.icon(
              onPressed: () => _do(
                context,
                () => radar.tickFinding(f),
                'Marked as done',
                takeBack,
              ),
              icon: const Icon(Icons.check),
              label: const Text('Mark as done'),
            ),
          ],
          if (isMail || !isUnsure) ...[
            const SizedBox(height: 12),
            Panel(
              margin: EdgeInsets.zero,
              indent: 56,
              children: [
                if (isMail) OpenMail(f.groupId),
                if (isMail && !isUnsure)
                  NeverTile(
                    f.sender,
                    onDone: () => Navigator.of(context).pop(),
                  ),
                if (!isUnsure || isMail)
                  WrongTile(
                    finding: f,
                    mail: isMail ? radar.message(f.groupId, f.messageId) : null,
                  ),
                if (!isUnsure)
                  ListTile(
                    leading: const Icon(Icons.close),
                    iconColor: Theme.of(context).colorScheme.error,
                    textColor: Theme.of(context).colorScheme.error,
                    title: const Text('Not important'),
                    onTap: () => _do(
                      context,
                      () => radar.dismissFinding(f),
                      'Removed from your list',
                      takeBack,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Hides all mails of a sender.
class NeverTile extends StatelessWidget {
  final String sender;
  final VoidCallback? onDone;

  const NeverTile(this.sender, {this.onDone, super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.block),
    title: Text('Never from $sender'),
    onTap: () => decide(context, sender, SenderRule.never, onDone),
  );
}

Future<void> decide(
  BuildContext context,
  String sender,
  SenderRule rule,
  VoidCallback? onDone,
) async {
  final radar = RadarScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final before = radar.senders[sender];
  onDone?.call();
  await radar.setSender(sender, rule);
  showDone(
    messenger,
    rule == SenderRule.always
        ? 'Mails from $sender are always listed'
        : 'Mails from $sender are left out',
    onUndo: () => radar.setSender(sender, before),
  );
}

/// The four ways to settle a mail the app is not sure about.
class UnsureButtons extends StatelessWidget {
  final Finding finding;
  final VoidCallback? onDone;

  const UnsureButtons(this.finding, {this.onDone, super.key});

  Future<void> _settle(
    BuildContext context,
    Future<void> Function() edit,
    String done,
  ) async {
    final radar = RadarScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    onDone?.call();
    await edit();
    showDone(messenger, done, onUndo: () => radar.takeBack(finding.groupId));
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final f = finding;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        FilledButton(
          onPressed: () => _settle(
            context,
            () => radar.keepFinding(f),
            'Added to your list',
          ),
          child: const Text('Important'),
        ),
        OutlinedButton(
          onPressed: () =>
              _settle(context, () => radar.dismissFinding(f), 'Removed'),
          child: const Text('Not important'),
        ),
        TextButton(
          onPressed: () => decide(context, f.sender, SenderRule.always, onDone),
          child: const Text('Always from this sender'),
        ),
        TextButton(
          onPressed: () => decide(context, f.sender, SenderRule.never, onDone),
          child: const Text('Never from this sender'),
        ),
      ],
    );
  }
}

/// The mails that may matter or not.
class NotSureScreen extends StatelessWidget {
  const NotSureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final mails = radar.unsure;
    return Scaffold(
      appBar: AppBar(title: const Text('Not sure')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (mails.isEmpty)
            const Hint(
              icon: Icons.mark_email_read_outlined,
              title: 'No mails to check',
              text: 'Mails the app is not sure about are listed here.',
            )
          else
            Text(
              'The app could not tell whether these matter. They are '
              'deleted from this app after $keptFindingDays days.',
              style: text.bodyMedium,
            ),
          for (final f in mails)
            Panel(
              key: ValueKey(f.id),
              margin: const EdgeInsets.only(top: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FoundText(groupId: f.groupId, messageId: f.messageId),
                      const SizedBox(height: 4),
                      Text(
                        'From ${f.sender}, ${_when(f.at, radar.now)}\n'
                        '${radar.sourceName(f.groupId)}',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      UnsureButtons(f),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
