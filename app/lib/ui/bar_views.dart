import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'touch.dart';

/// The views of one page, to choose at the top of it.
class BarViews extends StatelessWidget {
  final List<String> names;
  final int chosen;
  final ValueChanged<int> onChosen;

  /// Whether it stands on the pine of a header.
  final bool isOnPine;

  const BarViews({
    required this.names,
    required this.chosen,
    required this.onChosen,
    this.isOnPine = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ground = isOnPine
        ? const Color(0xFF165A4E)
        : scheme.surfaceContainerHighest;
    final (lit, ink, rest) = isOnPine
        ? (Hues.mint, Hues.ink, Colors.white)
        : (scheme.primary, scheme.onPrimary, scheme.onSurface);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          for (final (i, name) in names.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == chosen,
                child: Material(
                  color: i == chosen ? lit : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (i != chosen) Touch.pick();
                      onChosen(i);
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Center(
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: i == chosen
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == chosen ? ink : rest,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
