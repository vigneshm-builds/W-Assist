/// The questions still waiting for the student.
library;

import 'announcement.dart';
import 'model.dart';

/// A question with the message that raised it.
typedef AskedQuestion = ({Question question, ChatMessage message});

class OpenQuestions {
  final _open = <({AskedQuestion asked, Topic topic})>[];

  Iterable<AskedQuestion> get all => _open.map((q) => q.asked);

  /// Adds [question] about [topic], unless the same is already being asked.
  void add(Question question, ChatMessage message, Topic topic) {
    final known = _open.any(
      (q) => q.topic == topic && _asksTheSame(q.asked.question, question),
    );
    if (known) return;
    _open.add((asked: (question: question, message: message), topic: topic));
  }

  /// Whether a question about [deadlineId], of [kind] if given, already has
  /// [date] as a possible date.
  bool offers(String deadlineId, DueDate date, {QuestionKind? kind}) =>
      _open.any((q) {
        final question = q.asked.question;
        return question.deadlineIds.contains(deadlineId) &&
            (kind == null || question.kind == kind) &&
            _offers(question, date);
      });

  /// [deadlineId] moved to [date], or was cancelled when that is null. Its
  /// questions are settled. One that names other deadlines too stays open for
  /// those, unless this was the date it asked about.
  void settle(String deadlineId, DueDate? date) {
    for (var i = _open.length - 1; i >= 0; i--) {
      final (:asked, :topic) = _open[i];
      final question = asked.question;
      if (!question.deadlineIds.contains(deadlineId)) continue;
      final others = [
        for (final id in question.deadlineIds)
          if (id != deadlineId) id,
      ];
      if (others.isEmpty || (date != null && _offers(question, date))) {
        _open.removeAt(i);
      } else {
        final rest = _withDeadlines(question, others);
        _open[i] = (
          asked: (question: rest, message: asked.message),
          topic: topic,
        );
      }
    }
  }

  /// [deadlineId] was said again to be due on [date], its date already. That
  /// answers only a choice between dates that has this one: the sender may not
  /// know of any other proposal.
  void confirm(String deadlineId, DueDate date) => _open.removeWhere((q) {
    final question = q.asked.question;
    return question.deadlineIds.contains(deadlineId) &&
        (question.kind == QuestionKind.whichDate ||
            question.kind == QuestionKind.conflict) &&
        _offers(question, date);
  });

  /// Every possible date by deadline id.
  Map<String, Set<DueDate>> get possibleDates {
    final dates = <String, Set<DueDate>>{};
    for (final (:question, message: _) in all) {
      for (final id in question.deadlineIds) {
        dates.putIfAbsent(id, () => {}).addAll([
          ?question.proposed,
          ?question.alternative,
        ]);
      }
    }
    return dates;
  }
}

bool _asksTheSame(Question a, Question b) =>
    a == _copy(b, id: a.id, messageId: a.messageId);

bool _offers(Question question, DueDate date) => [
  ?question.proposed,
  ?question.alternative,
].any((offered) => agree(offered, date));

Question _withDeadlines(Question question, List<String> deadlineIds) =>
    _copy(question, deadlineIds: deadlineIds);

Question _copy(
  Question question, {
  String? id,
  String? messageId,
  List<String>? deadlineIds,
}) => Question(
  id: id ?? question.id,
  kind: question.kind,
  messageId: messageId ?? question.messageId,
  deadlineIds: deadlineIds ?? question.deadlineIds,
  proposed: question.proposed,
  alternative: question.alternative,
  subjectWord: question.subjectWord,
);
