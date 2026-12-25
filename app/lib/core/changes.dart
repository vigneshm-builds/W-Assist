/// What an update did to the list, compared with what the student saw before.
library;

import 'package:deadline_engine/deadline_engine.dart';

import '../data/edit_codec.dart';

/// Ordered by how much it matters to see it: an earlier date comes first.
enum ChangeKind { earlier, added, restored, later, cancelled, removed }

class Change {
  final ChangeKind kind;
  final String title;

  /// Null for what is no longer in the list.
  final String? deadlineId;
  final DueDate? before;
  final DueDate? after;

  const Change({
    required this.kind,
    required this.title,
    required this.deadlineId,
    required this.before,
    required this.after,
  });

  @override
  String toString() => 'Change(${kind.name}, $title, $before -> $after)';
}

/// A deadline as it was last shown.
class Shown {
  final String id;
  final String title;
  final DueDate due;
  final DeadlineStatus status;
  final Set<String> messageIds;

  const Shown({
    required this.id,
    required this.title,
    required this.due,
    required this.status,
    required this.messageIds,
  });

  Shown.of(Deadline d)
    : this(
        id: d.id,
        title: d.title,
        due: d.due,
        status: d.status,
        messageIds: d.messageIds,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'due': dueToJson(due),
    'status': status.name,
    'messages': messageIds.toList(),
  };

  factory Shown.fromJson(Map<String, Object?> json) => Shown(
    id: json['id']! as String,
    title: json['title']! as String,
    due: dueFromJson((json['due']! as Map).cast<String, Object?>()),
    status: DeadlineStatus.values.byName(json['status']! as String),
    messageIds: {...(json['messages']! as List).cast<String>()},
  );
}

/// The changes from [before] to [after], the most important first. A deadline
/// whose id changed, because an older message came in, is still the same one.
List<Change> changesBetween(List<Shown> before, List<Deadline> after) {
  final left = [...before];
  Shown? take(bool Function(Shown) isSame) {
    final index = left.indexWhere(isSame);
    return index < 0 ? null : left.removeAt(index);
  }

  final known = <String, Shown?>{
    for (final d in after) d.id: take((s) => s.id == d.id),
  };
  for (final d in after) {
    known[d.id] ??= take((s) => s.messageIds.any(d.messageIds.contains));
  }
  // An older announcement can take the place of the one it was known by.
  for (final d in after) {
    known[d.id] ??= take((s) => s.title == d.title);
  }

  final changes = <Change>[];
  for (final d in after) {
    final old = known[d.id];
    final isOpen = d.status == DeadlineStatus.open;
    final wasOpen = old?.status == DeadlineStatus.open;
    final ChangeKind? kind;
    if (old == null) {
      kind = isOpen ? ChangeKind.added : null;
    } else if (isOpen && !wasOpen) {
      kind = ChangeKind.restored;
    } else if (!isOpen && wasOpen) {
      kind = d.status == DeadlineStatus.cancelled
          ? ChangeKind.cancelled
          : ChangeKind.removed;
    } else if (isOpen && d.due != old.due) {
      kind = d.due.compareTo(old.due) < 0
          ? ChangeKind.earlier
          : ChangeKind.later;
    } else {
      kind = null;
    }
    if (kind == null) continue;
    changes.add(
      Change(
        kind: kind,
        title: d.title,
        deadlineId: d.id,
        before: old?.due,
        after: d.due,
      ),
    );
  }
  for (final gone in left) {
    if (gone.status != DeadlineStatus.open) continue;
    changes.add(
      Change(
        kind: ChangeKind.removed,
        title: gone.title,
        deadlineId: null,
        before: gone.due,
        after: null,
      ),
    );
  }
  return changes..sort((a, b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    return (a.after ?? a.before!).compareTo(b.after ?? b.before!);
  });
}
