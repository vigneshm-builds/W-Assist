/// Joins messages from exports and notifications without duplicates.
library;

import 'export_parser.dart';
import 'model.dart';

const _window = Duration(minutes: 2);

/// Adds [incoming] to [stored] and returns the result sorted by time, ties in
/// stored then incoming order. Neither list is modified.
///
/// An incoming message is matched only against [stored], never against another
/// incoming one, and each stored message is matched at most once.
List<ChatMessage> mergeMessages(
  List<ChatMessage> stored,
  List<ChatMessage> incoming,
) {
  final merged = [...stored];
  final usedStored = <int>{};
  final matched = <int>{};

  _pairByText(stored, incoming, merged, usedStored, matched);
  _matchChanges(stored, incoming, merged, usedStored, matched);

  final usedIds = {for (final m in stored) m.id};
  for (var i = 0; i < incoming.length; i++) {
    if (!matched.contains(i)) merged.add(_withFreeId(incoming[i], usedIds));
  }
  return _sortedByTime(merged);
}

/// Matches copies with equal text, the most likely pairs first: same sender,
/// then nearest in time.
void _pairByText(
  List<ChatMessage> stored,
  List<ChatMessage> incoming,
  List<ChatMessage> merged,
  Set<int> usedStored,
  Set<int> matched,
) {
  final index = _TimeIndex(stored, (m) => (m.groupId, _normalise(m.text)));
  final pairs = <({int other, Duration gap, int s, int i})>[];
  for (var i = 0; i < incoming.length; i++) {
    final placeholder = isDeletedPlaceholder(incoming[i].text);
    for (final s in index.near(incoming[i])) {
      // Every placeholder reads the same, so only the sender tells them apart.
      if (placeholder && stored[s].sender != incoming[i].sender) continue;
      pairs.add((
        other: stored[s].sender == incoming[i].sender ? 0 : 1,
        gap: _rankGap(stored[s], incoming[i]),
        s: s,
        i: i,
      ));
    }
  }
  pairs.sort((a, b) {
    var order = a.other.compareTo(b.other);
    if (order == 0) order = a.gap.compareTo(b.gap);
    if (order == 0) order = a.s.compareTo(b.s);
    return order != 0 ? order : a.i.compareTo(b.i);
  });
  for (final pair in pairs) {
    if (usedStored.contains(pair.s) || matched.contains(pair.i)) continue;
    usedStored.add(pair.s);
    matched.add(pair.i);
    merged[pair.s] = _combine(stored[pair.s], incoming[pair.i]);
  }
}

/// Matches what has no equal text: an edit or deletion to its original, and an
/// original to the stored message that was already edited or deleted. Acts only
/// when the sender has exactly one such message nearby.
///
/// Only export copies are matched here. A notification may well be a new
/// message, and a live message must never be lost.
void _matchChanges(
  List<ChatMessage> stored,
  List<ChatMessage> incoming,
  List<ChatMessage> merged,
  Set<int> usedStored,
  Set<int> matched,
) {
  final index = _TimeIndex(stored, (m) => (m.groupId, m.sender));
  List<int> candidates(ChatMessage message) => [
    for (final s in index.near(message))
      if (!usedStored.contains(s) && (_changed(message) || _changed(stored[s])))
        s,
  ];

  // Changes go first, then the nearest in time, which keeps an edit on its own
  // original when the sender wrote several messages.
  final order = <({int plain, Duration gap, int i})>[];
  for (var i = 0; i < incoming.length; i++) {
    if (matched.contains(i) || incoming[i].source != MessageSource.export) {
      continue;
    }
    final gaps = [
      for (final s in candidates(incoming[i])) _rankGap(stored[s], incoming[i]),
    ]..sort();
    if (gaps.isEmpty) continue;
    order.add((plain: _changed(incoming[i]) ? 0 : 1, gap: gaps.first, i: i));
  }
  order.sort((a, b) {
    var result = a.plain.compareTo(b.plain);
    if (result == 0) result = a.gap.compareTo(b.gap);
    return result != 0 ? result : a.i.compareTo(b.i);
  });

  for (final (plain: _, gap: _, :i) in order) {
    final found = candidates(incoming[i]);
    if (found.length != 1) continue;
    final s = found.single;
    usedStored.add(s);
    matched.add(i);
    merged[s] = _combine(
      stored[s],
      incoming[i],
      text: _newerText(stored[s], incoming[i]),
    );
  }
}

/// The stored message, updated with what its other copy adds.
ChatMessage _combine(ChatMessage stored, ChatMessage copy, {String? text}) =>
    ChatMessage(
      id: stored.id,
      groupId: stored.groupId,
      sender: stored.sender,
      text: text ?? stored.text,
      sentAt: !_hasSeconds(stored.sentAt) && _hasSeconds(copy.sentAt)
          ? copy.sentAt
          : stored.sentAt,
      source: stored.source,
      edited: stored.edited || copy.edited,
      deleted: stored.deleted || copy.deleted,
    );

/// An edit's text wins, and real text always wins over a deletion placeholder.
String _newerText(ChatMessage stored, ChatMessage copy) {
  if (isDeletedPlaceholder(copy.text)) return stored.text;
  if (copy.edited || isDeletedPlaceholder(stored.text)) return copy.text;
  return stored.text;
}

ChatMessage _withFreeId(ChatMessage message, Set<String> usedIds) {
  var id = message.id;
  if (usedIds.contains(id)) {
    final base = messageId(message.groupId, message.sentAt, message.text);
    for (var n = 1; usedIds.contains(id); n++) {
      id = '$base-$n';
    }
  }
  usedIds.add(id);
  if (id == message.id) return message;
  return ChatMessage(
    id: id,
    groupId: message.groupId,
    sender: message.sender,
    text: message.text,
    sentAt: message.sentAt,
    source: message.source,
    edited: message.edited,
    deleted: message.deleted,
  );
}

/// `List.sort` is not stable, so the position breaks ties.
List<ChatMessage> _sortedByTime(List<ChatMessage> messages) {
  final entries = messages.indexed.toList()
    ..sort((a, b) {
      final order = a.$2.sentAt.compareTo(b.$2.sentAt);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  return [for (final (_, message) in entries) message];
}

bool _changed(ChatMessage m) => m.edited || m.deleted;

bool _hasSeconds(DateTime time) => time.second != 0 || time.millisecond != 0;

Duration _gap(ChatMessage a, ChatMessage b) =>
    a.sentAt.difference(b.sentAt).abs();

/// The gap used to choose between candidates. A time without seconds was cut to
/// the minute, so against one with seconds only the minutes are compared.
Duration _rankGap(ChatMessage a, ChatMessage b) {
  if (_hasSeconds(a.sentAt) == _hasSeconds(b.sentAt)) return _gap(a, b);
  int minute(ChatMessage m) => m.sentAt.millisecondsSinceEpoch ~/ 60000;
  return Duration(minutes: (minute(a) - minute(b)).abs());
}

final _whitespace = RegExp(r'\s+');

String _normalise(String text) =>
    text.toLowerCase().replaceAll(_whitespace, ' ').trim();

/// Finds messages with the same key sent close in time, without comparing
/// every pair.
class _TimeIndex {
  final List<ChatMessage> messages;
  final Object Function(ChatMessage) keyOf;
  final _slots = <(Object, int), List<int>>{};

  _TimeIndex(this.messages, this.keyOf) {
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      _slots.putIfAbsent((keyOf(m), _slot(m)), () => []).add(i);
    }
  }

  static int _slot(ChatMessage m) =>
      m.sentAt.millisecondsSinceEpoch ~/ _window.inMilliseconds;

  /// Positions of the messages sharing [message]'s key within the window.
  Iterable<int> near(ChatMessage message) sync* {
    final key = keyOf(message);
    final slot = _slot(message);
    for (var at = slot - 1; at <= slot + 1; at++) {
      for (final i in _slots[(key, at)] ?? const <int>[]) {
        if (_gap(messages[i], message) <= _window) yield i;
      }
    }
  }
}
