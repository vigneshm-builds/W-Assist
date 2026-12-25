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
  /// asked. Then that one stands for both.
  void add(Question question, ChatMessage message, Clause clause) {
    final known = _open
        .where(
          (q) =>
              q.clause.topic == clause.topic &&
              asksTheSame(q.question, question),
        )
        .firstOrNull;
    if (known == null) {
      _open.add(_Open(question, message, clause, _datesOf(question)));
    } else {
      known.ids.add(question.id);
    }
  }

  /// Whether an announcement after the one in [founderId] may be about
  /// [deadlineId] or may be other work.
  bool hasDoubtful(String deadlineId, {required String founderId}) => _open.any(
    (q) =>
        q.names(deadlineId) &&
        q.clause.type == MessageClass.newDeadline &&
        q.message.id != founderId,
  );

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
  /// what may be new work. A date that was only [counted] says nothing about a
  /// question that offers others.
  void settle(String deadlineId, DueDate date, {bool counted = false}) =>
      _settle(
        deadlineId,
        (q) => q.offers(date),
        isKept: (q) => counted && q.dates.isNotEmpty,
      );

  /// The student gave [deadlineId] the date [date]. That answers which of its
  /// dates is right. Anything else stays open unless it asked for this date and
  /// can be about no other deadline.
  void settleByStudent(String deadlineId, DueDate date) => _open.removeWhere(
    (q) =>
        q.names(deadlineId) &&
        q.question.deadlineIds.length == 1 &&
        (aboutDates.contains(q.question.kind) ||
            // Unless the student only put right a date that had passed.
            q.question.kind == QuestionKind.lateExtension &&
                !date.day.isBefore(_dayOf(q.message.sentAt)) ||
            q.offers(date)),
  );

  /// [deadlineId] is no deadline. A date that may be for new work, or a subject
  /// nobody knows, is still a question without it.
  void withdraw(String deadlineId) {
    for (var i = _open.length - 1; i >= 0; i--) {
      final open = _open[i];
      if (!open.names(deadlineId)) continue;
      final others = [...open.question.deadlineIds]..remove(deadlineId);
      _open.removeAt(i);
      if (others.isEmpty && !mayBeNew.contains(open.question.kind)) continue;
      _open.insert(i, open.about(others));
    }
  }

  /// The question about which work was meant that [clause] with [clauseId]
  /// raised, or else one that was open already when it said the same.
  Question? choiceAskedBy(String clauseId, Clause clause) {
    final found = _open.where((q) => _isChoiceBy(q, clauseId, clause)).toList();
    return (found
                .where((q) => q.question.id == questionId(clauseId))
                .firstOrNull ??
            found.firstOrNull)
        ?.question;
  }

  /// Removes every question that [choiceAskedBy] could give.
  void removeChoice(String clauseId, Clause clause) =>
      _open.removeWhere((q) => _isChoiceBy(q, clauseId, clause));

  bool _isChoiceBy(_Open open, String clauseId, Clause clause) =>
      !aboutDates.contains(open.question.kind) &&
      (open.ids.contains(questionId(clauseId)) ||
          isSameStatement(open.clause, clause));

  /// The question about the dates of a single deadline that the clause with
  /// [clauseId] raised or, failing that, one about [deadlineId].
  ({Question question, Set<DueDate> dates, Clause clause})? datesAskedBy(
    String clauseId,
    String? deadlineId,
  ) {
    final possible = _open.where(
      (q) =>
          q.question.deadlineIds.length == 1 &&
          (aboutDates.contains(q.question.kind) ||
              q.question.kind == QuestionKind.lateExtension),
    );
    final found =
        possible
            .where((q) => q.question.id == questionId(clauseId))
            .firstOrNull ??
        possible.where((q) => q.names(deadlineId ?? '')).firstOrNull;
    return found == null
        ? null
        : (question: found.question, dates: found.dates, clause: found.clause);
  }

  void remove(Question question) =>
      _open.removeWhere((q) => q.question == question);

  /// [deadlineId] was cancelled, which also answers which one was meant by an
  /// earlier cancellation.
  void settleCancelled(String deadlineId) =>
      _settle(deadlineId, (q) => q.clause.type == MessageClass.cancellation);

  void _settle(
    String deadlineId,
    bool Function(_Open) isAnswered, {
    bool Function(_Open)? isKept,
  }) {
    for (var i = _open.length - 1; i >= 0; i--) {
      final open = _open[i];
      if (!open.names(deadlineId)) continue;
      final others = [
        for (final id in open.question.deadlineIds)
          if (id != deadlineId) id,
      ];
      if (isAnswered(open)) {
        _open.removeAt(i);
      } else if (open.question.kind == QuestionKind.newOrChange ||
          (isKept?.call(open) ?? false)) {
        continue;
      } else if (others.isEmpty) {
        _open.removeAt(i);
      } else {
        _open[i] = open.about(others);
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

/// The questions about which date a deadline has, or whether it still stands.
const aboutDates = {...datesInDoubt, QuestionKind.ownDateChanged};

/// The questions that can be about work not yet in the list.
const mayBeNew = {QuestionKind.newOrChange, QuestionKind.unknownSubject};

String questionId(String clauseId) => '$clauseId?';

/// Whether two clauses make the same statement about the same work.
bool isSameStatement(Clause a, Clause b) =>
    a.topic == b.topic &&
    _isDated(a) == _isDated(b) &&
    (_isDated(a) || a.type == b.type) &&
    a.extendByDays == b.extendByDays &&
    a.date?.due == b.date?.due &&
    a.date?.alternative == b.date?.alternative;

bool _isDated(Clause clause) =>
    clause.type == MessageClass.newDeadline ||
    clause.type == MessageClass.change;

class _Open {
  final Question question;
  final ChatMessage message;
  final Clause clause;
  final Set<DueDate> dates;

  /// The ids of this question and of those it also stands for.
  final Set<String> ids;

  _Open(
    this.question,
    this.message,
    this.clause,
    this.dates, {
    Set<String>? ids,
  }) : ids = {question.id, ...?ids};

  /// The same question, now about [deadlineIds].
  _Open about(List<String> deadlineIds) => _Open(
    _copy(question, deadlineIds: deadlineIds),
    message,
    clause,
    dates,
    ids: ids,
  );

  bool names(String deadlineId) => question.deadlineIds.contains(deadlineId);

  bool offers(DueDate date) => dates.any((d) => agree(d, date));
}

DateTime _dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

Set<DueDate> _datesOf(Question question) => {
  ?question.proposed,
  ?question.alternative,
};

/// Whether [a] and [b] differ only in the message that raised them.
bool asksTheSame(Question a, Question b) =>
    a == _copy(b, id: a.id, messageId: a.messageId, canBeNew: a.canBeNew);

Question _copy(
  Question question, {
  String? id,
  String? messageId,
  List<String>? deadlineIds,
  bool? canBeNew,
}) => Question(
  id: id ?? question.id,
  kind: question.kind,
  messageId: messageId ?? question.messageId,
  deadlineIds: deadlineIds ?? question.deadlineIds,
  proposed: question.proposed,
  alternative: question.alternative,
  subjectWord: question.subjectWord,
  canBeNew: canBeNew ?? question.canBeNew,
);
