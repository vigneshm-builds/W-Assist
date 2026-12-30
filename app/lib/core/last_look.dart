/// What the list was when the student last looked, to tell what changed since.
library;

import 'package:deadline_engine/deadline_engine.dart';

import 'changes.dart';
import 'home_list.dart';

class LastLook {
  final DateTime at;

  /// By group. One that is not here had nothing.
  final Map<String, List<Shown>> _groups;

  LastLook(this.at, this._groups);

  factory LastLook.fromJson(Map<String, Object?> json) =>
      LastLook(DateTime.parse(json['at']! as String), {
        for (final MapEntry(:key, :value) in (json['groups']! as Map).entries)
          key as String: [
            for (final s in value as List) Shown.fromJson((s as Map).cast()),
          ],
      });

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'groups': {
      for (final MapEntry(:key, :value) in _groups.entries)
        key: [for (final s in value) s.toJson()],
    },
  };

  /// What others changed in [groupId] since, without what is over anyway.
  List<Change> changes(String groupId, List<Deadline> now, DateTime time) {
    final done = {
      for (final d in now)
        if (d.ticked) d.id,
    };
    return [
      for (final c in changesBetween(_groups[groupId] ?? const [], now))
        if (!done.contains(c.deadlineId) &&
            (c.kind == ChangeKind.earlier ||
                !isPast(c.after ?? c.before!, time)))
          c,
    ];
  }

  /// The student made [own] in [groupId], and so knows of it.
  LastLook knowing(String groupId, List<Change> own, List<Deadline> now) {
    if (own.isEmpty) return this;
    final byId = {for (final d in now) d.id: d};
    final seen = [...?_groups[groupId]];
    for (final c in own) {
      final d = byId[c.deadlineId];
      seen.removeWhere(
        (s) =>
            s.id == c.deadlineId ||
            (d == null
                ? s.title == c.title && s.due == c.before
                : s.messageIds.any(d.messageIds.contains)),
      );
      if (d != null) seen.add(Shown.of(d));
    }
    return LastLook(at, {..._groups, groupId: seen});
  }
}
