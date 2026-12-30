/// Everything the app keeps, in one SQLite file in its private storage.
///
/// Messages are stored as they came and never edited by the app. What the
/// student did is stored apart from them.
library;

import 'dart:convert';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:sqflite/sqflite.dart';

import '../core/changes.dart';
import 'backup.dart';
import 'edit_codec.dart';

/// A chosen WhatsApp group. The [ownGroup] holds what the student adds without
/// one.
class Group {
  final String id;
  final String name;

  /// When its newest message was sent.
  final DateTime? lastSeen;

  /// How far the last import reached.
  final DateTime? checkedTo;

  const Group({
    required this.id,
    required this.name,
    this.lastSeen,
    this.checkedTo,
  });
}

const ownGroup = Group(id: 'own', name: 'Added by you');

/// A message read from a notification that no update has handled yet.
typedef Queued = ({int seq, ChatMessage message});

class RadarStore {
  final Database _db;

  RadarStore._(this._db);

  /// With [isShared] false the store has a connection of its own, for one
  /// short edit while the app may be open.
  static Future<RadarStore> open(
    DatabaseFactory factory,
    String path, {
    bool isShared = true,
  }) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        singleInstance: isShared,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
        onUpgrade: (db, from, to) => db.execute(_settingTable),
      ),
    );
    return RadarStore._(db);
  }

  static const _settingTable =
      'CREATE TABLE setting (name TEXT PRIMARY KEY, value TEXT NOT NULL)';

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch();
    for (final table in const [
      '''CREATE TABLE chat_group (
        id TEXT PRIMARY KEY, name TEXT NOT NULL,
        last_seen INTEGER, checked_to INTEGER)''',
      '''CREATE TABLE message (
        id TEXT NOT NULL,
        group_id TEXT NOT NULL REFERENCES chat_group (id) ON DELETE CASCADE,
        sender TEXT NOT NULL, text TEXT NOT NULL, sent_at INTEGER NOT NULL,
        source TEXT NOT NULL, edited INTEGER NOT NULL, deleted INTEGER NOT NULL,
        PRIMARY KEY (group_id, id))''',
      '''CREATE TABLE edit (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        group_id TEXT NOT NULL REFERENCES chat_group (id) ON DELETE CASCADE,
        json TEXT NOT NULL)''',
      '''CREATE TABLE subject (name TEXT PRIMARY KEY, aliases TEXT NOT NULL)''',
      '''CREATE TABLE queue (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        group_id TEXT NOT NULL REFERENCES chat_group (id) ON DELETE CASCADE,
        sender TEXT NOT NULL, text TEXT NOT NULL, sent_at INTEGER NOT NULL,
        UNIQUE (group_id, sender, text, sent_at))''',
      '''CREATE TABLE shown (
        group_id TEXT PRIMARY KEY REFERENCES chat_group (id) ON DELETE CASCADE,
        json TEXT NOT NULL)''',
      _settingTable,
    ]) {
      batch.execute(table);
    }
    batch.insert('chat_group', {'id': ownGroup.id, 'name': ownGroup.name});
    await batch.commit(noResult: true);
  }

  Future<void> close() => _db.close();

  // Groups and subjects.

  Future<List<Group>> groups() async => [
    for (final row in await _db.query('chat_group', orderBy: 'name'))
      Group(
        id: row['id']! as String,
        name: row['name']! as String,
        lastSeen: _time(row['last_seen']),
        checkedTo: _time(row['checked_to']),
      ),
  ];

  Future<void> addGroup(Group group) => _db.insert('chat_group', {
    'id': group.id,
    'name': group.name,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<List<Subject>> subjects() async => [
    for (final row in await _db.query('subject', orderBy: 'name'))
      Subject(
        name: row['name']! as String,
        aliases: (jsonDecode(row['aliases']! as String) as List).cast<String>(),
      ),
  ];

  Future<void> setSubjects(List<Subject> subjects) =>
      _db.transaction((txn) async {
        await txn.delete('subject');
        for (final s in subjects) {
          await txn.insert('subject', {
            'name': s.name,
            'aliases': jsonEncode(s.aliases),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

  // Messages.

  Future<List<ChatMessage>> messages(String groupId) async => [
    for (final row in await _db.query(
      'message',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'sent_at, rowid',
    ))
      ChatMessage(
        id: row['id']! as String,
        groupId: groupId,
        sender: row['sender']! as String,
        text: row['text']! as String,
        sentAt: _time(row['sent_at'])!,
        source: MessageSource.values.byName(row['source']! as String),
        edited: row['edited'] == 1,
        deleted: row['deleted'] == 1,
      ),
  ];

  /// Keeps a message from a notification until the next update.
  Future<void> enqueue(ChatMessage message) => _db.insert('queue', {
    'group_id': message.groupId,
    'sender': message.sender,
    'text': message.text,
    'sent_at': message.sentAt.microsecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<List<Queued>> queued(String groupId) async => [
    for (final row in await _db.query(
      'queue',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'seq',
    ))
      (
        seq: row['seq']! as int,
        message: () {
          final sentAt = _time(row['sent_at'])!;
          final text = row['text']! as String;
          return ChatMessage(
            id: messageId(groupId, sentAt, text),
            groupId: groupId,
            sender: row['sender']! as String,
            text: text,
            sentAt: sentAt,
            source: MessageSource.notification,
            edited: false,
            deleted: false,
          );
        }(),
      ),
  ];

  // Settings, as JSON.

  Future<Object?> setting(String name) async {
    final rows = await _db.query(
      'setting',
      where: 'name = ?',
      whereArgs: [name],
    );
    return rows.isEmpty ? null : jsonDecode(rows.single['value']! as String);
  }

  /// What the student decided about senders of mails.
  Future<Map<String, SenderRule>> senders() async => {
    for (final MapEntry(:key, :value)
        in (await setting('senders') as Map? ?? const {}).entries)
      key as String: SenderRule.values.byName(value as String),
  };

  /// The rules the student took away, and when.
  Future<Map<String, DateTime>> forgotten() async => {
    for (final MapEntry(:key, :value)
        in (await setting('forgotten') as Map? ?? const {}).entries)
      key as String: DateTime.fromMicrosecondsSinceEpoch(value as int),
  };

  /// Words of the student's groups, each with one that the app knows.
  Future<Map<String, String>> words() async =>
      (await setting('words') as Map? ?? const {}).cast<String, String>();

  Future<void> setSetting(String name, Object? value) => _db.insert('setting', {
    'name': name,
    'value': jsonEncode(value),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  // The student's edits.

  Future<int> editCount(String groupId) async =>
      Sqflite.firstIntValue(
        await _db.rawQuery('SELECT COUNT(*) FROM edit WHERE group_id = ?', [
          groupId,
        ]),
      ) ??
      0;

  Future<List<StudentEdit>> edits(String groupId) async => [
    for (final row in await _db.query(
      'edit',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'seq',
    ))
      editFromJson(_object(row['json'])),
  ];

  /// Gives the number to take it back with.
  Future<int> addEdit(String groupId, StudentEdit edit) => _db.insert('edit', {
    'group_id': groupId,
    'json': jsonEncode(editToJson(edit)),
  });

  Future<void> removeEdit(int seq) =>
      _db.delete('edit', where: 'seq = ?', whereArgs: [seq]);

  /// Forgets the summaries the student picked for mails of [sender].
  Future<void> removePicks(String sender) async {
    for (final row in await _db.query('edit')) {
      if (editFromJson(_object(row['json']))
          case PickSummary(sender: final other) when other == sender) {
        await removeEdit(row['seq']! as int);
      }
    }
  }

  // Updates.

  Future<List<Shown>> shown(String groupId) async {
    final rows = await _db.query(
      'shown',
      where: 'group_id = ?',
      whereArgs: [groupId],
    );
    if (rows.isEmpty) return const [];
    return [
      for (final json in jsonDecode(rows.single['json']! as String) as List)
        Shown.fromJson((json as Map).cast<String, Object?>()),
    ];
  }

  /// Stores all that an update found, or nothing when it is interrupted.
  Future<void> saveUpdate({
    required String groupId,
    required List<ChatMessage> messages,
    required List<Shown> shown,
    int? handledTo,
    DateTime? checkedTo,
  }) => _db.transaction((txn) async {
    final batch = txn.batch()
      ..delete('message', where: 'group_id = ?', whereArgs: [groupId]);
    for (final m in messages) {
      batch.insert('message', {
        'id': m.id,
        'group_id': groupId,
        'sender': m.sender,
        'text': m.text,
        'sent_at': m.sentAt.microsecondsSinceEpoch,
        'source': m.source.name,
        'edited': m.edited ? 1 : 0,
        'deleted': m.deleted ? 1 : 0,
      });
    }
    if (handledTo != null) {
      batch.delete(
        'queue',
        where: 'group_id = ? AND seq <= ?',
        whereArgs: [groupId, handledTo],
      );
    }
    batch.insert('shown', {
      'group_id': groupId,
      'json': jsonEncode([for (final s in shown) s.toJson()]),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    final last = messages.isEmpty
        ? null
        : messages
              .map((m) => m.sentAt.microsecondsSinceEpoch)
              .reduce((a, b) => a > b ? a : b);
    batch.rawUpdate(
      'UPDATE chat_group SET last_seen = COALESCE(?, last_seen), '
      'checked_to = MAX(COALESCE(?, checked_to), COALESCE(checked_to, ?)) '
      'WHERE id = ?',
      [
        last,
        checkedTo?.microsecondsSinceEpoch,
        checkedTo?.microsecondsSinceEpoch,
        groupId,
      ],
    );
    await batch.commit(noResult: true);
  });

  /// Deletes a group with its messages and edits.
  Future<void> removeGroup(String groupId) =>
      _db.delete('chat_group', where: 'id = ?', whereArgs: [groupId]);

  /// Deletes every message, edit, group, subject and setting, and wipes them
  /// from the file.
  Future<void> deleteAll() async {
    await _deleteAll();
    await _db.execute('VACUUM');
  }

  /// Everything that a backup holds.
  Future<Backup> backup(DateTime madeAt) => _db.transaction(
    (txn) async => Backup(
      madeAt: madeAt,
      tables: {
        for (final MapEntry(key: table, value: columns) in backupTables.entries)
          table: await txn.query(
            table,
            columns: [...columns.keys],
            orderBy: const {'edit', 'queue'}.contains(table) ? 'seq' : 'rowid',
          ),
      },
      settings: {
        for (final row in await txn.query('setting'))
          if (backupSettings.contains(row['name']))
            row['name']! as String: jsonDecode(row['value']! as String),
      },
    ),
  );

  /// Puts [backup] in the place of everything, or changes nothing at all.
  Future<void> restore(Backup backup) => _db.transaction((txn) async {
    await _empty(txn);
    await txn.delete('chat_group');
    final batch = txn.batch();
    for (final MapEntry(key: table, value: rows) in backup.tables.entries) {
      for (final row in rows) {
        batch.insert(table, row);
      }
    }
    // Every list needs it, whatever the file says.
    batch.insert('chat_group', {
      'id': ownGroup.id,
      'name': ownGroup.name,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    for (final MapEntry(:key, :value) in backup.settings.entries) {
      batch.insert('setting', {'name': key, 'value': jsonEncode(value)});
    }
    await batch.commit(noResult: true);
  });

  Future<void> _deleteAll() => _db.transaction(_empty);

  static Future<void> _empty(Transaction txn) async {
    for (final table in const [
      'setting',
      'queue',
      'shown',
      'edit',
      'message',
      'subject',
      'chat_group',
    ]) {
      await txn.delete(table);
    }
    await txn.insert('chat_group', {'id': ownGroup.id, 'name': ownGroup.name});
  }

  static DateTime? _time(Object? value) =>
      value == null ? null : DateTime.fromMicrosecondsSinceEpoch(value as int);

  static Map<String, Object?> _object(Object? json) =>
      (jsonDecode(json! as String) as Map).cast<String, Object?>();
}
