/// Which deadlines each clause of the chat was about.
library;

import 'clause.dart';
import 'model.dart';

/// One clause at its place in the chat.
typedef Said = ({ChatMessage message, Clause clause, int index, int position});

String clauseIdOf(Said said) => '${said.message.id}#${said.index}';

class ClauseLinks {
  final _deadlines = <String, Set<String>>{};

  /// Without those that a clause only raised a question about.
  final _joined = <String, Set<String>>{};
  final _clauseCounts = <String, int>{};
  var _count = 0;

  /// How many links there are.
  int get count => _count;

  /// Must be called before the message, which has this many [clauses], is read.
  void open(String messageId, int clauses) =>
      _clauseCounts[messageId] = clauses;

  /// [said] is about the deadline with [deadlineId]. Unless it [isJoined] to
  /// its history, that is only a question.
  void add(Said said, String deadlineId, {required bool isJoined}) {
    for (final links in [_deadlines, if (isJoined) _joined]) {
      final about = links.putIfAbsent(clauseIdOf(said), () => {});
      if (about.add(deadlineId)) _count++;
    }
  }

  /// The id of the only deadline that the clause with [clauseId] was about, or
  /// null when there is not exactly one.
  String? only(String clauseId) {
    final about = _deadlines[clauseId] ?? _aboutMessageOf(clauseId);
    return about.length == 1 ? about.single : null;
  }

  /// The id of the only deadline that the clause with [clauseId] is part of.
  String? joined(String clauseId) {
    final about = _joined[clauseId] ?? const {};
    return about.length == 1 ? about.single : null;
  }

  /// The clauses of the message with [messageId] that were about the deadline
  /// with [deadlineId].
  Set<String> about(String deadlineId, {required String messageId}) => {
    for (final id in _clausesOf(messageId))
      if (_deadlines[id]?.contains(deadlineId) ?? false) id,
  };

  /// An edited message can have fewer clauses than when the student saw it.
  /// Then its other clauses tell what the missing one was about.
  Set<String> _aboutMessageOf(String clauseId) {
    final at = clauseId.lastIndexOf('#');
    if (at < 0) return const {};
    final messageId = clauseId.substring(0, at);
    final index = int.tryParse(clauseId.substring(at + 1));
    if (index == null || index < (_clauseCounts[messageId] ?? 0)) {
      return const {};
    }
    return {for (final id in _clausesOf(messageId)) ...?_deadlines[id]};
  }

  Iterable<String> _clausesOf(String messageId) => [
    for (var i = 0; i < (_clauseCounts[messageId] ?? 0); i++) '$messageId#$i',
  ];
}
