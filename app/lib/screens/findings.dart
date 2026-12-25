import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mail.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../ui/scope.dart';

String _when(DateTime at, DateTime now) => dueInWords(
  DueDate(
    day: DateTime(at.year, at.month, at.day),
    minuteOfDay: at.hour * 60 + at.minute,
  ),
  now,
);

/// Something that matters but has no date.
class FindingRow extends StatelessWidget {
  final Finding finding;

  const FindingRow(this.finding, {super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final f = finding;
    final source = radar.sourceName(f.groupId);
    return ListTile(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => FindingScreen(f.id))),
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
      title: Text(
        titleInWords(f.title),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text('${f.sender}, ${_when(f.at, radar.now)}\n$source'),
      trailing: Checkbox(
        value: f.ticked,
        semanticLabel: 'Done: ${f.title}',
        onChanged: (_) => _tick(context, radar, f),
      ),
    );
  }
}

Future<void> _tick(BuildContext context, Radar radar, Finding f) async {
  final messenger = ScaffoldMessenger.of(context);
  await radar.tickFinding(f);
  showDone(
    messenger,
    'Marked as done',
    onUndo: () => radar.takeBack(f.groupId),
  );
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
    final said = radar.message(groupId, messageId)?.text ?? '';
    if (!isMailGroup(groupId)) return Text(said, style: text.bodyLarge);
    final (:subject, :preview) = mailParts(said);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(subject, style: text.titleMedium),
        if (preview.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(preview, style: text.bodyLarge),
        ],
      ],
    );
  }
}

/// Leads from a part of a mail to the whole.
class OpenMail extends StatelessWidget {
  final String groupId;

  const OpenMail(this.groupId, {super.key});

  @override
  Widget build(BuildContext context) {
    final app = mailAccount(groupId).app;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'The app sees only the start of a mail. Read the rest in '
          '${mailAppName(app)}.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => RadarScope.of(context).phone?.openApp(app),
          icon: const Icon(Icons.open_in_new),
          label: Text('Open ${mailAppName(app)}'),
        ),
      ],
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
          Text(
            isUnsure ? 'Does this mail matter?' : titleInWords(f.title),
            style: text.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'From ${f.sender}, ${_when(f.at, radar.now)}\n'
            '${radar.sourceName(f.groupId)}',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 16),
          FoundText(groupId: f.groupId, messageId: f.messageId),
          const SizedBox(height: 24),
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
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _do(
                context,
                () => radar.dismissFinding(f),
                'Removed from your list',
                takeBack,
              ),
              child: const Text('Not important'),
            ),
            if (isMail) ...[
              const SizedBox(height: 8),
              NeverButton(f.sender, onDone: () => Navigator.of(context).pop()),
            ],
          ],
          if (isMail) ...[const SizedBox(height: 24), OpenMail(f.groupId)],
        ],
      ),
    );
  }
}

/// Hides all mails of a sender.
class NeverButton extends StatelessWidget {
  final String sender;
  final VoidCallback? onDone;

  const NeverButton(this.sender, {this.onDone, super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: () => decide(context, sender, SenderRule.never, onDone),
    child: Text('Never from $sender'),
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
          Text(
            mails.isEmpty
                ? 'No mails to check.'
                : 'The app could not tell whether these matter. They are '
                      'deleted from this app after $keptFindingDays days.',
            style: text.bodyLarge,
          ),
          for (final f in mails)
            Padding(
              key: ValueKey(f.id),
              padding: const EdgeInsets.only(top: 28),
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
    );
  }
}
