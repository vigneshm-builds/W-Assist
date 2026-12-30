import 'package:flutter/services.dart';

/// The short ticks that answer a touch. Only what the student did gives one,
/// never scrolling or opening a page. Android leaves them out when touch
/// feedback is off for the whole phone.
abstract final class Touch {
  /// Set from the student's settings.
  static var isOn = true;

  /// Another tab, day, choice or switch.
  static void pick() => _give(HapticFeedback.selectionClick);

  /// A swipe went far enough to count, or back again.
  static void reach() => _give(HapticFeedback.lightImpact);

  /// Something was finished or saved.
  static void done() => _give(HapticFeedback.mediumImpact);

  /// It was not possible.
  static void refuse() => _give(HapticFeedback.errorNotification);

  static void _give(Future<void> Function() tick) {
    if (isOn) tick().ignore();
  }
}
