import 'package:material_ui/material_ui.dart';

import '../core/radar.dart';
import '../core/updates.dart';
import '../data/chat_files.dart';
import 'touch.dart';

/// Gives the screens the [Radar] and redraws them when it changes.
class RadarScope extends InheritedNotifier<Radar> {
  final ChatFiles files;
  final Updates? updates;

  const RadarScope({
    required Radar radar,
    required this.files,
    this.updates,
    required super.child,
    super.key,
  }) : super(notifier: radar);

  static Radar of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RadarScope>()!.notifier!;

  static ChatFiles filesOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RadarScope>()!.files;

  static Updates? updatesOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RadarScope>()!.updates;
}

/// Says what was done, with a way back.
void showDone(
  ScaffoldMessengerState messenger,
  String text, {
  VoidCallback? onUndo,
}) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        duration: const Duration(seconds: 6),
        action: onUndo == null
            ? null
            : SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  Touch.pick();
                  onUndo();
                },
              ),
      ),
    );
}

/// Asks before something is lost for good.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
