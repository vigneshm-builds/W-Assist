/// Saves everything to a file, and brings it back.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/wording.dart';
import '../data/backup.dart';
import '../ui/scope.dart';

Future<void> saveBackup(BuildContext context) async {
  final radar = RadarScope.of(context);
  final files = RadarScope.filesOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final isSure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Save a backup'),
      content: const SingleChildScrollView(
        child: Text(
          'The file holds your deadlines, your choices and the messages and '
          'mails they come from. It is not locked: whoever has the file can '
          'read it. Keep it where only you can get at it, and not only on '
          'this phone.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Choose a place'),
        ),
      ],
    ),
  );
  if (isSure != true) return;
  try {
    final backup = await radar.backup();
    String two(int n) => '$n'.padLeft(2, '0');
    final at = backup.madeAt;
    final isSaved = await files.save(
      'Deadline Radar ${at.year}-${two(at.month)}-${two(at.day)}.json',
      utf8.encode(backup.write()),
    );
    if (isSaved) showDone(messenger, 'Backup saved');
  } on PlatformException catch (e) {
    showDone(messenger, e.message ?? 'The backup could not be saved.');
  }
}

Future<void> restoreBackup(BuildContext context) async {
  final radar = RadarScope.of(context);
  final files = RadarScope.filesOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final bytes = await files.open();
    if (bytes == null || !context.mounted) return;
    final backup = Backup.read(utf8.decode(bytes, allowMalformed: true));
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: SingleChildScrollView(
          child: Text(
            'Saved ${momentInWords(backup.madeAt, radar.now)}, with '
            '${count(backup.messages, 'message')} and mails.\n\n'
            'It replaces everything that is in the app now.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep what is here'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (isSure != true) return;
    await radar.restore(backup);
    navigator.popUntil((route) => route.isFirst);
    showDone(messenger, 'Backup restored');
  } on BackupException catch (e) {
    showDone(messenger, e.message);
  } on PlatformException catch (e) {
    showDone(messenger, e.message ?? 'The file could not be opened.');
  }
}
