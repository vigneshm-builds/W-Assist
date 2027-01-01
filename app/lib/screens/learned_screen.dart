import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mail.dart';
import '../core/radar.dart';
import '../core/wording.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import 'findings.dart';

/// What was not shown, so that nothing is lost without a trace.
class LeftOutScreen extends StatelessWidget {
  const LeftOutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final all = radar.leftOut;
    return Scaffold(
      appBar: AppBar(title: const Text('Left out')),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: all.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return all.isEmpty
                ? const Hint(
                    icon: Icons.filter_alt_outlined,
                    title: 'Nothing left out',
                    text:
                        'Promotions and what you do not want are kept here '
                        'for $keptLeftOutDays days.',
                  )
                : Text(
                    'If one of these matters, tap Important. The app then '
                    'lists others like it. They are kept here for '
                    '$keptLeftOutDays days.',
                    style: text.bodyMedium,
                  );
          }
          final f = all[i - 1];
          return Panel(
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
                      '${f.sender}, ${momentInWords(f.at, radar.now)}\n'
                      '${radar.sourceName(f.groupId)}',
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        await radar.keepFinding(f);
                        showDone(
                          messenger,
                          'Added to your list',
                          onUndo: () => radar.takeBack(f.groupId),
                        );
                      },
                      child: const Text('Important'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// What a rule is about.
String ruleInWords(Radar radar, LearnedRule r) {
  // A chat goes by the id of its group.
  final group = radar.sourceName(r.sender);
  final from = group.isEmpty ? r.sender : group;
  return switch (r.kind) {
    RuleKind.sender => 'All mails from ${r.sender}',
    RuleKind.similar => 'Like “${r.example.replaceAll('\n', ' ')}” from $from',
    RuleKind.word => 'Mails about “${r.example}”',
    RuleKind.name => 'Messages about “${r.example}”, in every group',
  };
}

/// What it does.
String effectInWords(LearnedRule r) => switch ((r.kind, r.isWanted)) {
  (RuleKind.word, true) => 'More likely to be listed',
  (RuleKind.word, false) => 'Put in Not sure',
  (_, true) => 'Listed as important',
  (_, false) => 'Left out',
};

/// The rules the app made from the student's choices.
class LearnedScreen extends StatefulWidget {
  const LearnedScreen({super.key});

  @override
  State<LearnedScreen> createState() => _LearnedScreenState();
}

class _LearnedScreenState extends State<LearnedScreen> {
  List<LearnedRule>? _rules;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final rules = await RadarScope.of(context).learnedRules();
    if (mounted) setState(() => _rules = rules);
  }

  Future<void> _forget(LearnedRule rule) async {
    final messenger = ScaffoldMessenger.of(context);
    await RadarScope.of(context).forget(rule);
    await _load();
    showDone(messenger, 'Forgotten');
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final rules = _rules;
    final words = radar.words;
    final picked = radar.pickedSenders;

    return Scaffold(
      appBar: AppBar(title: const Text('What the app learned')),
      body: rules == null
          ? const LinearProgressIndicator()
          : ListView(
              padding: EdgeInsets.only(
                bottom: 32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (words.isNotEmpty) ...[
                  const PanelHeading('Words of your groups'),
                  Panel(
                    indent: 56,
                    children: [
                      for (final MapEntry(key: word, value: meaning)
                          in words.entries)
                        ListTile(
                          leading: const Icon(Icons.translate),
                          title: Text('“$word”'),
                          subtitle: Text('Means ${dayNameInWords(meaning)}'),
                          trailing: IconButton(
                            onPressed: () => radar.teachWord(word, null),
                            tooltip: 'Forget: $word',
                            icon: const Icon(Icons.close),
                          ),
                        ),
                    ],
                  ),
                ],
                if (picked.isNotEmpty) ...[
                  const PanelHeading('Summaries'),
                  Panel(
                    indent: 56,
                    children: [
                      for (final sender in picked)
                        ListTile(
                          leading: const Icon(Icons.short_text),
                          title: Text('Mails from $sender'),
                          subtitle: const Text('Like the ones you chose'),
                          trailing: IconButton(
                            onPressed: () => radar.forgetPicks(sender),
                            tooltip: 'Forget the summaries of $sender',
                            icon: const Icon(Icons.close),
                          ),
                        ),
                    ],
                  ),
                ],
                if (rules.isNotEmpty && (words.isNotEmpty || picked.isNotEmpty))
                  const PanelHeading('What matters to you'),
                if (rules.isEmpty && words.isEmpty && picked.isEmpty)
                  const Hint(
                    icon: Icons.school_outlined,
                    title: 'Nothing learned yet',
                    text:
                        'Tap Important or Not important on a mail, or swipe '
                        'it away. The app then does the same with others like '
                        'it. What you put right with “This is wrong” is '
                        'listed here too.',
                  ),
                if (rules.isNotEmpty) ...[
                  const PanelNote(
                    'From your own choices, on this phone only. Mails about '
                    'exams, fees, interviews and forms are never left out for '
                    'this. After 20 choices about chats the app also marks what is '
                    'probably not for you. That stays listed and reminds you.',
                  ),
                  Panel(
                    indent: 56,
                    children: [
                      for (final rule in rules)
                        ListTile(
                          key: ValueKey(rule.key),
                          leading: Icon(
                            rule.isWanted
                                ? Icons.star_outline
                                : Icons.visibility_off_outlined,
                          ),
                          title: Text(
                            ruleInWords(radar, rule),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(effectInWords(rule)),
                          trailing: IconButton(
                            onPressed: () => _forget(rule),
                            tooltip: 'Forget: ${ruleInWords(radar, rule)}',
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
}
