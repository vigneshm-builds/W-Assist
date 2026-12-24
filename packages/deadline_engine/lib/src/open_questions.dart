/// The questions still waiting for the student.
library;

import 'announcement.dart';
import 'clause.dart';
import 'model.dart';
import 'tracked_deadline.dart';

/// A question with the message that raised it.
typedef AskedQuestion = ({Question question, ChatMessage message});

class OpenQuestions {
  final _open = <_Open>[];

  Iterable<AskedQuestion> get all =>
      _open.map((q) => (question: q.question, message: q.message));

  /// Adds [question], raised by [clause], unless the same is already being
  /// asked.
  void add(Question question, ChatMessage message, Clause clause) {
    final known = _open.any(
      (q) =>
          q.clause.topic == clause.topic && _asksTheSame(q.question, question),
    );
    if (!known) {
      _open.add(_Open(question, message, clause, _datesOf(question)));
    }
  }

  /// The dates in the question of [kind] about [deadlineId], or null when there
  /// is none.
  Set<DueDate>? datesOf(String deadlineId, QuestionKind kind) => _open
      .where((q) => q.question.kind == kind && q.names(deadlineId))
      .firstOrNull
      ?.dates;

  /// Asks [question] about [dates], in place of the one of its kind already open
  /// for its deadline. The question itself holds only the first and the last of
  /// them.
  void replace(
    Question question,
    ChatMessage message,
    Clause clause,
    Set<DueDate> dates,
  ) => _open
    ..removeWhere(
      (q) =>
          q.question.kind == question.kind &&
          q.names(question.deadlineIds.single),
    )
    ..add(_Open(question, message, clause, dates));

  /// Whether a question about [deadlineId], of one of [kinds] if given, has
  /// [date] as a possible date.
  bool offers(String deadlineId, DueDate date, {Set<QuestionKind>? kinds}) =>
      _open.any(
        (q) =>
            q.names(deadlineId) &&
            (kinds == null || kinds.contains(q.question.kind)) &&
            q.offers(date),
      );

  /// [deadlineId] moved to [date]. A question that offers this date is
  /// answered. Any other stays open for the other deadlines it names, and for
  /// what may be new work.
  void settle(String deadlineId, DueDate date) =>
      _settle(deadlineId, (q) => q.offers(date));

  /// [deadlineId] was cancelled, which also answers which one was meant by an
  /// earlier cancellation.
  void settleCancelled(String deadlineId) =>
      _settle(deadlineId, (q) => q.clause.type == MessageClass.cancellation);

  void _settle(String deadlineId, bool Function(_Open) isAnswered) {
    for (var i = _open.length - 1; i >= 0; i--) {
      final open = _open[i];
      if (!open.names(deadlineId)) continue;
      final others = [
        for (final id in open.question.deadlineIds)
          if (id != deadlineId) id,
      ];
      if (isAnswered(open)) {
        _open.removeAt(i);
      } else if (open.question.kind == QuestionKind.newOrChange) {
        continue;
      } else if (others.isEmpty) {
        _open.removeAt(i);
      } else {
        _open[i] = _Open(
          _copy(open.question, deadlineIds: others),
          open.message,
          open.clause,
          open.dates,
        );
      }
    }
  }

  /// [deadlineId] was said again to be due on [date], its date already. That
  /// answers only a choice between dates that has this one: the sender may not
  /// know of any other proposal.
  void confirm(String deadlineId, DueDate date) => _open.removeWhere(
    (q) =>
        q.names(deadlineId) &&
        datesInDoubt.contains(q.question.kind) &&
        q.offers(date),
  );

  /// [deadlineId] was said again to be cancelled at [time]. That ends a conflict
  /// whose last word is no longer recent.
  void confirmCancelled(String deadlineId, DateTime time) => _open.removeWhere(
    (q) =>
        q.question.kind == QuestionKind.conflict &&
        q.names(deadlineId) &&
        time.difference(q.message.sentAt) > conflictWindow,
  );

  /// A deadline about [topic] now due on [date] is what a change without a deadline
  /// to change was about. A question naming a deadline that [isOther] accepts may
  /// still be about that one.
  void settleNew(
    Topic topic,
    DueDate date, {
    bool Function(String deadlineId)? isOther,
  }) => _open.removeWhere(
    (q) =>
        (q.question.kind == QuestionKind.newOrChange ||
            q.question.kind == QuestionKind.lateExtension) &&
        sameWork(q.clause.topic, topic) &&
        q.offers(date) &&
        !(isOther != null && q.question.deadlineIds.any(isOther)),
  );

  /// Every possible date by deadline id.
  Map<String, Set<DueDate>> get possibleDates {
    final dates = <String, Set<DueDate>>{};
    for (final open in _open) {
      for (final id in open.question.deadlineIds) {
        dates.putIfAbsent(id, () => {}).addAll(open.dates);
      }
    }
    return dates;
  }
}

/// The questions about which of several dates a known deadline has.
const datesInDoubt = {QuestionKind.whichDate, QuestionKind.conflict};

class _Open {
  final Question question;
  final ChatMessage message;
  final Clause clause;
  final Set<DueDate> dates;

  _Open(this.question, this.message, this.clause, this.dates);

  bool names(String deadlineId) => question.deadlineIds.contains(deadlineId);

  bool offers(DueDate date) => dates.any((d) => agree(d, date));
}

Set<DueDate> _datesOf(Question question) => {
  ?question.proposed,
  ?question.alternative,
};

bool _asksTheSame(Question a, Question b) =>
    a == _copy(b, id: a.id, messageId: a.messageId);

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
