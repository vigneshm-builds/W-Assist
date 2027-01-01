/// Types shared across the engine.
library;

/// How a message reached the app.
enum MessageSource { export, notification }

/// One WhatsApp message.
class ChatMessage {
  final String id;
  final String groupId;
  final String sender;
  final String text;
  final DateTime sentAt;
  final MessageSource source;
  final bool edited;
  final bool deleted;

  const ChatMessage({
    required this.id,
    required this.groupId,
    required this.sender,
    required this.text,
    required this.sentAt,
    required this.source,
    required this.edited,
    required this.deleted,
  });

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.groupId == groupId &&
      other.sender == sender &&
      other.text == text &&
      other.sentAt == sentAt &&
      other.source == source &&
      other.edited == edited &&
      other.deleted == deleted;

  @override
  int get hashCode =>
      Object.hash(id, groupId, sender, text, sentAt, source, edited, deleted);

  @override
  String toString() => 'ChatMessage($id, $sentAt, $sender: $text)';
}

/// A day with an optional time of day.
class DueDate implements Comparable<DueDate> {
  /// Local midnight of the due day.
  final DateTime day;

  /// Minutes after midnight, or null when no time was given.
  final int? minuteOfDay;

  const DueDate({required this.day, required this.minuteOfDay});

  static const _endOfDay = 24 * 60;

  /// Orders by day, then time. No time sorts as the end of the day.
  @override
  int compareTo(DueDate other) {
    final byDay = day.compareTo(other.day);
    if (byDay != 0) return byDay;
    return (minuteOfDay ?? _endOfDay).compareTo(other.minuteOfDay ?? _endOfDay);
  }

  @override
  bool operator ==(Object other) =>
      other is DueDate && other.day == day && other.minuteOfDay == minuteOfDay;

  @override
  int get hashCode => Object.hash(day, minuteOfDay);

  @override
  String toString() => 'DueDate($day, $minuteOfDay)';
}

/// The sort of work a deadline is for.
enum TaskKind {
  assignment,
  record,
  quiz,
  exam,
  viva,
  practical,
  presentation,
  retest,
  seminar,
  project,
  fee,
  form,
  other,
}

/// Work that is numbered less often than it runs over some days.
const heldOnce = {
  TaskKind.exam,
  TaskKind.viva,
  TaskKind.practical,
  TaskKind.presentation,
  TaskKind.seminar,
  TaskKind.retest,
};

/// What a clause is about.
class Topic {
  final String? subject;
  final TaskKind? kind;
  final int? number;

  /// A word nobody knows where a subject or a kind of work would stand. Beside
  /// a [subject] it is what the change is about, as in "DBMS hackathon".
  final String? unknownSubject;

  const Topic({
    required this.subject,
    required this.kind,
    required this.number,
    required this.unknownSubject,
  });

  @override
  bool operator ==(Object other) =>
      other is Topic &&
      other.subject == subject &&
      other.kind == kind &&
      other.number == number &&
      other.unknownSubject == unknownSubject;

  @override
  int get hashCode => Object.hash(subject, kind, number, unknownSubject);

  @override
  String toString() => 'Topic($subject, $kind, $number, $unknownSubject)';
}

/// A subject the student takes, with the short names used in chat.
class Subject {
  final String name;
  final List<String> aliases;

  const Subject({required this.name, required this.aliases});

  @override
  bool operator ==(Object other) =>
      other is Subject &&
      other.name == name &&
      _sameList(other.aliases, aliases);

  @override
  int get hashCode => Object.hash(name, Object.hashAll(aliases));

  @override
  String toString() => 'Subject($name, $aliases)';
}

enum DeadlineStatus { open, cancelled, dismissed }

enum DeadlineFlag {
  checkDate,
  postponedNoDate,
  sourceDeleted,

  /// Only talk that names a day: once over, nothing was missed.
  casual,

  /// The student mostly removed what is like it. A guess, so it only says so.
  unlikely,
}

/// One thing a message or the student did to a deadline.
class HistoryEntry {
  /// Both empty for what the student did.
  final String messageId;
  final String sender;
  final DateTime at;

  /// The due date before and after. Both equal for a confirmation, [from] null
  /// for the first announcement, [to] null for a cancellation.
  final DueDate? from;
  final DueDate? to;

  /// Why the message was matched to this deadline, in plain words.
  final List<String> reasons;

  const HistoryEntry({
    required this.messageId,
    required this.sender,
    required this.at,
    required this.from,
    required this.to,
    required this.reasons,
  });

  @override
  bool operator ==(Object other) =>
      other is HistoryEntry &&
      other.messageId == messageId &&
      other.sender == sender &&
      other.at == at &&
      other.from == from &&
      other.to == to &&
      _sameList(other.reasons, reasons);

  @override
  int get hashCode =>
      Object.hash(messageId, sender, at, from, to, Object.hashAll(reasons));

  @override
  String toString() => 'HistoryEntry($messageId, $sender, $from -> $to)';
}

/// A deadline as the messages so far describe it.
class Deadline {
  final String id;
  final String groupId;
  final Topic topic;
  final String title;
  final DueDate due;
  final DeadlineStatus status;
  final bool ticked;
  final Set<DeadlineFlag> flags;

  /// Every date to remind for: [due] plus any unanswered proposal, in order.
  final List<DueDate> reminderDates;
  final List<HistoryEntry> history;

  /// Every message that announced, confirmed or changed this deadline.
  final Set<String> messageIds;

  /// Rises with every change message and student edit.
  final int revision;

  const Deadline({
    required this.id,
    required this.groupId,
    required this.topic,
    required this.title,
    required this.due,
    required this.status,
    required this.ticked,
    required this.flags,
    required this.reminderDates,
    required this.history,
    required this.messageIds,
    required this.revision,
  });

  Deadline copyWith({
    Topic? topic,
    String? title,
    DueDate? due,
    DeadlineStatus? status,
    bool? ticked,
    Set<DeadlineFlag>? flags,
    List<DueDate>? reminderDates,
    List<HistoryEntry>? history,
    Set<String>? messageIds,
    int? revision,
  }) => Deadline(
    id: id,
    groupId: groupId,
    topic: topic ?? this.topic,
    title: title ?? this.title,
    due: due ?? this.due,
    status: status ?? this.status,
    ticked: ticked ?? this.ticked,
    flags: flags ?? this.flags,
    reminderDates: reminderDates ?? this.reminderDates,
    history: history ?? this.history,
    messageIds: messageIds ?? this.messageIds,
    revision: revision ?? this.revision,
  );

  @override
  bool operator ==(Object other) =>
      other is Deadline &&
      other.id == id &&
      other.groupId == groupId &&
      other.topic == topic &&
      other.title == title &&
      other.due == due &&
      other.status == status &&
      other.ticked == ticked &&
      _sameSet(other.flags, flags) &&
      _sameList(other.reminderDates, reminderDates) &&
      _sameList(other.history, history) &&
      _sameSet(other.messageIds, messageIds) &&
      other.revision == revision;

  @override
  int get hashCode => Object.hash(id, groupId, topic, due, status, revision);

  @override
  String toString() => 'Deadline($id, $title, $due, ${status.name})';
}

enum QuestionKind {
  whichDeadline,
  whichDate,
  newOrChange,
  conflict,
  lateExtension,
  unknownSubject,
  ownDateChanged,
}

/// Something only the student can settle.
class Question {
  final String id;
  final QuestionKind kind;
  final String messageId;
  final List<String> deadlineIds;
  final DueDate? proposed;
  final DueDate? alternative;
  final String? subjectWord;

  /// Whether the message gives a date of its own, so that it can be about work
  /// that is not in the list yet. An extension "by 2 days" cannot.
  final bool canBeNew;

  const Question({
    required this.id,
    required this.kind,
    required this.messageId,
    required this.deadlineIds,
    required this.proposed,
    required this.alternative,
    required this.subjectWord,
    required this.canBeNew,
  });

  @override
  bool operator ==(Object other) =>
      other is Question &&
      other.id == id &&
      other.kind == kind &&
      other.messageId == messageId &&
      _sameList(other.deadlineIds, deadlineIds) &&
      other.proposed == proposed &&
      other.alternative == alternative &&
      other.subjectWord == subjectWord &&
      other.canBeNew == canBeNew;

  @override
  int get hashCode => Object.hash(id, kind, messageId, proposed, alternative);

  @override
  String toString() => 'Question($id, ${kind.name}, $proposed)';
}

/// Something the student did to the list. Kept apart from the messages, so
/// importing again never loses it.
///
/// A deadline is named by the id it had when the student made the edit. The
/// edit still belongs to it when an older message is imported later and gives
/// the deadline another id. An edit that fits nothing has no effect.
sealed class StudentEdit {
  final DateTime madeAt;

  const StudentEdit({required this.madeAt});

  /// What tells this edit from another of its kind made at the same time.
  List<Object?> get _content;

  @override
  bool operator ==(Object other) =>
      other is StudentEdit &&
      other.runtimeType == runtimeType &&
      other.madeAt == madeAt &&
      _sameList(other._content, _content);

  @override
  int get hashCode =>
      Object.hash(runtimeType, madeAt, Object.hashAll(_content));

  @override
  String toString() => '$runtimeType($madeAt, ${_content.join(', ')})';
}

/// The student marked a deadline as done, or not done after all.
class Tick extends StudentEdit {
  final String deadlineId;
  final bool ticked;

  const Tick({
    required super.madeAt,
    required this.deadlineId,
    required this.ticked,
  });

  @override
  List<Object?> get _content => [deadlineId, ticked];
}

/// The student gave a deadline a date. It stays until the student changes it;
/// a message with another one only raises a question.
class SetDate extends StudentEdit {
  final String deadlineId;
  final DueDate due;

  const SetDate({
    required super.madeAt,
    required this.deadlineId,
    required this.due,
  });

  @override
  List<Object?> get _content => [deadlineId, due];
}

/// "Not a deadline". It leaves the list and does not come back.
class Dismiss extends StudentEdit {
  final String deadlineId;

  const Dismiss({required super.madeAt, required this.deadlineId});

  @override
  List<Object?> get _content => [deadlineId];
}

/// The student undid what a message, and those that repeated it, did to a
/// deadline.
class UndoChange extends StudentEdit {
  final String deadlineId;
  final String messageId;

  const UndoChange({
    required super.madeAt,
    required this.deadlineId,
    required this.messageId,
  });

  @override
  List<Object?> get _content => [deadlineId, messageId];
}

/// The student said which deadline a message is about: [deadlineId], a new one
/// when [isNew], or none when neither is given.
class AnswerDeadline extends StudentEdit {
  final String questionId;
  final String? deadlineId;
  final bool isNew;

  const AnswerDeadline({
    required super.madeAt,
    required this.questionId,
    required this.deadlineId,
    required this.isNew,
  });

  @override
  List<Object?> get _content => [questionId, deadlineId, isNew];
}

/// The student said which date is right for the deadline of a question.
class AnswerDate extends StudentEdit {
  final String questionId;
  final DueDate due;

  const AnswerDate({
    required super.madeAt,
    required this.questionId,
    required this.due,
  });

  @override
  List<Object?> get _content => [questionId, due];
}

/// A deadline the student added. Messages can change it like any other.
class AddByHand extends StudentEdit {
  /// The id of the new deadline, chosen by the app.
  final String id;
  final String groupId;
  final String title;
  final DueDate due;

  const AddByHand({
    required super.madeAt,
    required this.id,
    required this.groupId,
    required this.title,
    required this.due,
  });

  @override
  List<Object?> get _content => [id, groupId, title, due];
}

/// What the student said about the list without changing any date in it. The
/// messages are read as if it had not been said.
sealed class Remark extends StudentEdit {
  const Remark({required super.madeAt});
}

/// The student gave something in the list another name.
class Rename extends Remark {
  final String id;
  final String title;

  const Rename({required super.madeAt, required this.id, required this.title});

  @override
  List<Object?> get _content => [id, title];
}

/// The student said which sentences of a mail tell what matters. It holds all
/// that is learned from it, for the mail itself is not kept for ever.
class PickSummary extends Remark {
  final String messageId;
  final String sender;

  /// The keys of the sentences, see [sentenceKey].
  final List<String> wanted;

  /// The keys of those that were shown and do not matter.
  final List<String> unwanted;

  const PickSummary({
    required super.madeAt,
    required this.messageId,
    required this.sender,
    required this.wanted,
    required this.unwanted,
  });

  @override
  List<Object?> get _content => [
    messageId,
    sender,
    ...wanted,
    '|',
    ...unwanted,
  ];
}

/// Something worth knowing, or worth a look, that has no date.
class Finding {
  final String id;
  final String groupId;
  final String messageId;
  final String title;
  final String sender;
  final DateTime at;
  final bool ticked;

  const Finding({
    required this.id,
    required this.groupId,
    required this.messageId,
    required this.title,
    required this.sender,
    required this.at,
    this.ticked = false,
  });

  Finding named(String title) => Finding(
    id: id,
    groupId: groupId,
    messageId: messageId,
    title: title,
    sender: sender,
    at: at,
    ticked: ticked,
  );

  @override
  bool operator ==(Object other) =>
      other is Finding &&
      other.id == id &&
      other.groupId == groupId &&
      other.title == title &&
      other.sender == sender &&
      other.at == at &&
      other.ticked == ticked;

  @override
  int get hashCode => Object.hash(id, groupId, title, at, ticked);

  @override
  String toString() => 'Finding($id, $title)';
}

/// Everything the engine knows after reading the messages.
class ReplayResult {
  final List<Deadline> deadlines;
  final List<Question> questions;

  /// What matters but has no date, oldest first.
  final List<Finding> notices;

  /// Mails that may matter or not, oldest first.
  final List<Finding> unsure;

  /// What is not shown: promotions, and what the student does not want.
  final List<Finding> leftOut;

  const ReplayResult({
    required this.deadlines,
    required this.questions,
    this.notices = const [],
    this.unsure = const [],
    this.leftOut = const [],
  });

  @override
  bool operator ==(Object other) =>
      other is ReplayResult &&
      _sameList(other.deadlines, deadlines) &&
      _sameList(other.questions, questions) &&
      _sameList(other.notices, notices) &&
      _sameList(other.unsure, unsure) &&
      _sameList(other.leftOut, leftOut);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(deadlines),
    Object.hashAll(questions),
    Object.hashAll(notices),
    Object.hashAll(unsure),
    Object.hashAll(leftOut),
  );

  @override
  String toString() => 'ReplayResult($deadlines, $questions)';
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameSet<T>(Set<T> a, Set<T> b) =>
    a.length == b.length && a.containsAll(b);
