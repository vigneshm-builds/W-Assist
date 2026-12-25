import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/wording.dart';
import 'scope.dart';

/// A mail in a line or two, with its dates and its amount. The rest of what
/// the app has of it opens with a tap.
class MailText extends StatefulWidget {
  final ChatMessage mail;

  const MailText(this.mail, {super.key});

  @override
  State<MailText> createState() => _MailTextState();
}

class _MailTextState extends State<MailText> {
  var _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final (:subject, :preview) = mailParts(widget.mail.text);
    final summary = radar.summaryOf(widget.mail);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(subject, style: text.titleMedium),
        if (summary.text.isNotEmpty || _isOpen) ...[
          const SizedBox(height: 4),
          AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: AlignmentDirectional.topStart,
            child: Text(
              _isOpen ? preview : summary.text,
              style: text.bodyLarge,
            ),
          ),
        ],
        if (summary.days.isNotEmpty || summary.amount != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final day in summary.days.take(3))
                  _Fact(Icons.event_outlined, dueInWords(day, radar.now)),
                if (summary.amount case final amount?)
                  _Fact(Icons.payments_outlined, amount),
              ],
            ),
          ),
        if (summary.isPart)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => setState(() => _isOpen = !_isOpen),
            child: Text(_isOpen ? 'Show less' : 'Show all of it'),
          ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Fact(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: theme.textTheme.labelLarge?.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}
