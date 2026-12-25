import 'package:material_ui/material_ui.dart';

import '../core/choices.dart';
import '../core/wording.dart';
import '../ui/scope.dart';

/// More answers than this would push the deadlines off the first screen.
const _shortList = 3;

/// A question of the app, the message it is about, and the possible answers.
class QuestionCard extends StatefulWidget {
  final Asked asked;

  /// Shown in place of a long list of answers, to open them elsewhere.
  final VoidCallback? onMore;

  const QuestionCard({required this.asked, this.onMore, super.key});

  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  bool _isBusy = false;

  Future<void> _answer(Choice choice) async {
    final radar = RadarScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final asked = widget.asked;
    setState(() => _isBusy = true);
    final isSettled = await radar.answer(asked, choice);
    if (mounted) setState(() => _isBusy = false);
    if (!isSettled) {
      showDone(
        messenger,
        'That answer does not fit this message. '
        'Pick another, or change the date yourself.',
      );
    } else if (choice.newSubject != null) {
      showDone(messenger, '${choice.newSubject} added to your subjects');
    } else {
      showDone(
        messenger,
        'Answer saved',
        onUndo: () => radar.takeBack(asked.groupId),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = RadarScope.of(context).now;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final message = widget.asked.message;
    final choices = choicesFor(widget.asked, now);
    final onMore = choices.length > _shortList ? widget.onMore : null;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                questionInWords(widget.asked, now),
                style: text.titleMedium?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(
                '“${message.text.trim()}”',
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: text.bodyLarge?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${message.sender}, ${momentInWords(message.sentAt, now)}',
                style: text.bodyMedium?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (onMore != null)
              FilledButton(
                onPressed: onMore,
                child: const Text('Choose an answer'),
              )
            else
              for (final choice in choices) ...[
                const SizedBox(height: 8),
                _ChoiceButton(
                  choice: choice,
                  onPressed: _isBusy ? null : () => _answer(choice),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  final Choice choice;
  final VoidCallback? onPressed;

  const _ChoiceButton({required this.choice, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final detail = choice.detail;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        side: BorderSide(color: colors.outline),
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(choice.label, style: theme.textTheme.titleSmall),
          if (detail != null)
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// Every open question, for when there is more than one.
class QuestionsScreen extends StatelessWidget {
  const QuestionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final questions = RadarScope.of(context).questions;
    return Scaffold(
      appBar: AppBar(title: const Text('Needs your answer')),
      body: questions.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'All answered. Your deadlines are up to date.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: questions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (_, i) => QuestionCard(
                key: ValueKey((questions[i].groupId, questions[i].question.id)),
                asked: questions[i],
              ),
            ),
    );
  }
}
