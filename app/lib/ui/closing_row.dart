import 'package:material_ui/material_ui.dart';

import 'touch.dart';

/// A row that closes once it is done. It is also done by a swipe to the right
/// and removed by a swipe to the left.
class ClosingRow extends StatefulWidget {
  final String id;
  final Future<void> Function() onDone;

  /// Null when it cannot be done any more, such as when it was cancelled.
  final String? doneLabel;
  final IconData doneIcon;

  /// Null when it cannot be removed.
  final Future<void> Function()? onRemove;
  final String removeLabel;

  /// Draws the row. [close] marks it as done.
  final Widget Function(
    BuildContext context,
    VoidCallback close, {
    required bool isClosing,
  })
  builder;

  const ClosingRow({
    required this.id,
    required this.onDone,
    required this.builder,
    this.doneLabel = 'Done',
    this.doneIcon = Icons.check,
    this.onRemove,
    this.removeLabel = 'Remove',
    super.key,
  });

  @override
  State<ClosingRow> createState() => _ClosingRowState();
}

class _ClosingRowState extends State<ClosingRow>
    with SingleTickerProviderStateMixin {
  late final _closing = AnimationController(vsync: this);
  Future<void> Function()? _pending;

  Future<void> _finish() async {
    final edit = _pending;
    _pending = null;
    await edit?.call();
    if (mounted) setState(() => _closing.value = 0);
  }

  void _close() {
    if (_pending != null) return;
    Touch.done();
    setState(() => _pending = widget.onDone);
    _closing
      ..duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320)
      ..forward().whenComplete(_finish);
  }

  @override
  void dispose() {
    // It was tapped, so it is done even when the screen has gone.
    final edit = _pending;
    if (edit != null) Future<void>.microtask(edit);
    _closing.dispose();
    super.dispose();
  }

  Widget _behind(String label, IconData icon, {required bool isRemove}) {
    final scheme = Theme.of(context).colorScheme;
    final (paper, ink) = isRemove
        ? (scheme.errorContainer, scheme.onErrorContainer)
        : (scheme.primary, scheme.onPrimary);
    return Container(
      color: paper,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: isRemove ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: ink),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.doneLabel;
    final onRemove = widget.onRemove;
    final row = widget.builder(context, _close, isClosing: _pending != null);
    return SizeTransition(
      sizeFactor: Tween<double>(begin: 1, end: 0).animate(
        CurvedAnimation(
          parent: _closing,
          curve: const Interval(0.4, 1, curve: Curves.easeOutCubic),
        ),
      ),
      child: done == null && onRemove == null
          ? row
          : Dismissible(
              key: ValueKey(widget.id),
              direction: done == null
                  ? DismissDirection.endToStart
                  : onRemove == null
                  ? DismissDirection.startToEnd
                  : DismissDirection.horizontal,
              onUpdate: (swipe) {
                if (swipe.reached != swipe.previousReached) Touch.reach();
              },
              // The list drops the row itself, once the change is saved.
              confirmDismiss: (direction) async {
                Touch.done();
                direction == DismissDirection.startToEnd
                    ? await widget.onDone()
                    : await onRemove!();
                return false;
              },
              background: _behind(
                done ?? '',
                widget.doneIcon,
                isRemove: done == null,
              ),
              secondaryBackground: done == null || onRemove == null
                  ? null
                  : _behind(widget.removeLabel, Icons.close, isRemove: true),
              child: row,
            ),
    );
  }
}
