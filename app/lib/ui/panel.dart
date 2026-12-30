import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'touch.dart';

/// A sheet of paper on the page that holds what belongs together, with a line
/// between its rows.
class Panel extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets margin;

  /// Where the lines begin, below the text of the rows.
  final double indent;

  const Panel({
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
    this.indent = 16,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, indent: indent, endIndent: 16),
            child,
          ],
        ],
      ),
    ),
  );
}

/// The name of what follows, with how many there are.
class PanelHeading extends StatelessWidget {
  final String text;
  final int? count;
  final Color? color;

  /// How far the page already keeps from the edge.
  final double inset;

  const PanelHeading(
    this.text, {
    this.count,
    this.color,
    this.inset = 0,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20 - inset, 24, 20 - inset, 8),
      child: Semantics(
        header: true,
        child: Text(
          count == null ? text : '$text ($count)',
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: 20,
            color: color ?? theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Explains, below a heading.
class PanelNote extends StatelessWidget {
  final String text;

  const PanelNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// What an empty list is for.
class Hint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  const Hint({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 24),
      child: Column(
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action case final action?) ...[
            const SizedBox(height: 20),
            action,
          ],
        ],
      ),
    );
  }
}

/// The sign in front of a row, on its own colour.
class Sign extends StatelessWidget {
  final IconData icon;
  final Color hue;

  const Sign(this.icon, {this.hue = Hues.mint, super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: hue,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, size: 23, color: Hues.ink),
  );
}

/// A row with a switch that answers with a tick.
class SwitchRow extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry? contentPadding;

  const SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.leading,
    this.contentPadding,
    super.key,
  });

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: title,
    subtitle: subtitle,
    secondary: leading,
    contentPadding: contentPadding,
    value: value,
    onChanged: onChanged == null
        ? null
        : (on) {
            Touch.pick();
            onChanged!(on);
          },
  );
}
