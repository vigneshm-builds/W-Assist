import 'package:material_ui/material_ui.dart';

import '../core/category.dart';

extension CategoryLook on Category {
  IconData get icon => switch (this) {
    Category.study => Icons.menu_book_outlined,
    Category.payment => Icons.account_balance_wallet_outlined,
    Category.form => Icons.description_outlined,
    Category.interview => Icons.work_outline,
    Category.event => Icons.groups_outlined,
    Category.appointment => Icons.event_available_outlined,
    Category.travel => Icons.directions_bus_outlined,
    Category.dayOff => Icons.wb_sunny_outlined,
    Category.other => Icons.campaign_outlined,
  };

  /// The ink and the paper of the category.
  (Color, Color) inks(Brightness brightness) => brightness == Brightness.light
      ? switch (this) {
          Category.study => (const Color(0xFF17693B), const Color(0xFFDDEFE2)),
          Category.payment => (
            const Color(0xFF7D4900),
            const Color(0xFFFCE7CC),
          ),
          Category.form => (const Color(0xFF1F5A9E), const Color(0xFFDCE8F8)),
          Category.interview => (
            const Color(0xFF005E6E),
            const Color(0xFFD2EDF3),
          ),
          Category.event => (const Color(0xFF9C3A5C), const Color(0xFFF9DFE7)),
          Category.appointment => (
            const Color(0xFF625200),
            const Color(0xFFF3E9BC),
          ),
          Category.travel => (const Color(0xFF435A74), const Color(0xFFE0E7EF)),
          Category.dayOff => (const Color(0xFF4A6000), const Color(0xFFE6EFC7)),
          Category.other => (const Color(0xFF4A574F), const Color(0xFFE3E9E4)),
        }
      : switch (this) {
          Category.study => (const Color(0xFF8AD6A6), const Color(0xFF1F3B2A)),
          Category.payment => (
            const Color(0xFFF2BD7A),
            const Color(0xFF40301A),
          ),
          Category.form => (const Color(0xFFA6C8FA), const Color(0xFF1E3149)),
          Category.interview => (
            const Color(0xFF7FD3E6),
            const Color(0xFF123842),
          ),
          Category.event => (const Color(0xFFF5AFC4), const Color(0xFF452532)),
          Category.appointment => (
            const Color(0xFFDCC96A),
            const Color(0xFF38320F),
          ),
          Category.travel => (const Color(0xFFB6C7DC), const Color(0xFF2A3542)),
          Category.dayOff => (const Color(0xFFB9D06E), const Color(0xFF2C3613)),
          Category.other => (const Color(0xFFB4C0B8), const Color(0xFF2C352F)),
        };
}

/// The sign of a category on its own colour.
class CategoryIcon extends StatelessWidget {
  final Category category;
  final double size;

  const CategoryIcon(this.category, {this.size = 40, super.key});

  @override
  Widget build(BuildContext context) {
    final (ink, paper) = category.inks(Theme.of(context).brightness);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(category.icon, size: size * 0.55, color: ink),
    );
  }
}
