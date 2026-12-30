/// Everything the app keeps, as one file that the student saves.
library;

import 'dart:convert';

import 'package:deadline_engine/deadline_engine.dart' show MessageSource;

import '../core/changes.dart';
import 'edit_codec.dart';

/// Why a file cannot be restored, in words for the student.
class BackupException implements Exception {
  final String message;

  const BackupException(this.message);

  @override
  String toString() => message;
}

typedef Row = Map<String, Object?>;

/// The tables, each after those it leans on, with the columns that are kept.
/// A type with "?" may be missing.
const backupTables = <String, Map<String, String>>{
  'chat_group': {
    'id': 'text',
    'name': 'text',
    'last_seen': 'int?',
    'checked_to': 'int?',
  },
  'subject': {'name': 'text', 'aliases': 'text'},
  'message': {
    'id': 'text',
    'group_id': 'text',
    'sender': 'text',
    'text': 'text',
    'sent_at': 'int',
    'source': 'text',
    'edited': 'int',
    'deleted': 'int',
  },
  'queue': {
    'group_id': 'text',
    'sender': 'text',
    'text': 'text',
    'sent_at': 'int',
  },
  'edit': {'group_id': 'text', 'json': 'text'},
  'shown': {'group_id': 'text', 'json': 'text'},
};

/// What the student decided. The other settings are about one phone: what it
/// has told already, and what it lets the app do.
const backupSettings = {
  'reminders',
  'reminders-off',
  'alarms',
  'wakes',
  'mail-apps',
  'mail-off',
  'mail-seen',
  'senders',
  'forgotten',
  'words',
  'not-read',
  'style',
  'whatsapp-off',
  'app-names',
};

class Backup {
  static const _app = 'Deadline Radar';

  /// Rises when an older app could not read the file.
  static const _version = 1;

  final DateTime madeAt;
  final Map<String, List<Row>> tables;
  final Map<String, Object?> settings;

  const Backup({
    required this.madeAt,
    required this.tables,
    required this.settings,
  });

  int get messages => tables['message']!.length;

  String write() => jsonEncode({
    'app': _app,
    'version': _version,
    'made': madeAt.toIso8601String(),
    'tables': tables,
    'settings': settings,
  });

  /// Reads a file that [write] made. Checks all of it, so that nothing of the
  /// app is replaced by a file that is broken.
  factory Backup.read(String text) {
    const isNone = BackupException('This file is not a Deadline Radar backup.');
    final Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException {
      throw text.contains('"app":"$_app"')
          ? const BackupException('This backup is damaged: a part is missing.')
          : isNone;
    }
    if (root is! Map || root['app'] != _app) throw isNone;
    final version = root['version'];
    if (version is! int) throw isNone;
    if (version > _version) {
      throw const BackupException(
        'This backup comes from a newer version of the app. Update the app '
        'first.',
      );
    }
    try {
      final tables = root['tables'] as Map;
      final backup = Backup(
        madeAt: DateTime.parse(root['made'] as String),
        tables: {
          for (final MapEntry(key: table, value: columns)
              in backupTables.entries)
            table: [
              for (final row in tables[table] as List)
                _row(row as Map, columns),
            ],
        },
        settings: {
          for (final MapEntry(:key, :value)
              in (root['settings'] as Map).entries)
            if (backupSettings.contains(key)) key as String: value,
        },
      );
      return backup.._check();
    } catch (_) {
      throw const BackupException('This backup is damaged.');
    }
  }

  static Row _row(Map<Object?, Object?> row, Map<String, String> columns) => {
    for (final MapEntry(key: name, value: type) in columns.entries)
      name: switch (type) {
        'text' => row[name] as String,
        'int' => row[name] as int,
        _ => row[name] as int?,
      },
  };

  /// Throws when something in it could not be read again later.
  void _check() {
    Object? json(Object? text) => jsonDecode(text! as String);
    final groups = {for (final g in tables['chat_group']!) g['id']};
    for (final MapEntry(key: table, value: rows) in tables.entries) {
      for (final row in rows) {
        if (row.containsKey('group_id') && !groups.contains(row['group_id'])) {
          throw FormatException('$table of an unknown group');
        }
        switch (table) {
          case 'message':
            MessageSource.values.byName(row['source']! as String);
          case 'edit':
            editFromJson((json(row['json']) as Map).cast());
          case 'subject':
            (json(row['aliases']) as List).cast<String>().toList();
          case 'shown':
            for (final s in json(row['json']) as List) {
              Shown.fromJson((s as Map).cast());
            }
        }
      }
    }
  }
}
