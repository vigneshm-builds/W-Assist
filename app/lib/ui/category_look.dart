import 'package:material_ui/material_ui.dart';

import '../core/category.dart';
import 'theme.dart';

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

  /// The colour the category has everywhere. Dark ink reads well on each.
  Color get hue => switch (this) {
    Category.study => Hues.sun,
    Category.payment => const Color(0xFFC3A8FF),
    Category.form => const Color(0xFF7CC4FF),
    Category.interview => const Color(0xFFFF9FBC),
    Category.event => Hues.mint,
    Category.appointment => const Color(0xFFF1E07C),
    Category.travel => const Color(0xFFA9C0DC),
    Category.dayOff => const Color(0xFFC6DE84),
    Category.other => const Color(0xFFCBDAD3),
  };
}

/// The sign of a category on its own colour.
class CategoryIcon extends StatelessWidget {
  final Category category;
  final double size;

  /// Another ground, such as coral for what is close.
  final Color? hue;

  const CategoryIcon(this.category, {this.size = 44, this.hue, super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: hue ?? category.hue,
      borderRadius: BorderRadius.circular(size * 0.33),
    ),
    child: Icon(category.icon, size: size * 0.55, color: Hues.ink),
  );
}
