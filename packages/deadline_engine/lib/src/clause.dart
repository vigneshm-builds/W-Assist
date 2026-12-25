import 'date_reader.dart';
import 'model.dart';

/// What a clause does.
enum MessageClass {
  newDeadline,
  change,
  cancellation,
  confirmation,
  question,
  hearsay,
  postponedNoDate,
  unrelated,
}

/// One statement inside a message.
class Clause {
  final MessageClass type;
  final Topic topic;
  final DateReading? date;

  /// The date the message says is no longer right, as in "Wednesday one is now
  /// Friday".
  final DueDate? oldDate;
  final int? extendByDays;

  /// Whether a new deadline has its day from another part of the message that
  /// may not have meant this task too, as "OS record" has in "DBMS quiz friday,
  /// dont forget OS record". Such a day must not replace a stored one unasked.
  final bool dayBorrowed;

  /// Whether a hearsay clause calls its day wrong or fake, as "8 Jan is wrong"
  /// does. "I heard it is on 8 Jan" does not.
  final bool disownsDay;

  /// Whether a change names no work and only puts a date right, as "Sorry, its
  /// 7 Jan" does. [oldDate] is then the date it calls wrong.
  final bool isCorrection;

  /// Whether a correction only asks, as "Its thursday sir said now" does.
  final bool isUnsure;

  /// What a change without a date says of the time, which only asks.
  final TimeHint? hint;

  /// The clause as the sender wrote it.
  final String text;

  const Clause({
    required this.type,
    required this.topic,
    required this.date,
    required this.oldDate,
    required this.extendByDays,
    required this.text,
    this.dayBorrowed = false,
    this.disownsDay = false,
    this.isCorrection = false,
    this.isUnsure = false,
    this.hint,
  });

  Clause copyWith({Topic? topic, bool? dayBorrowed, bool? isCorrection}) =>
      Clause(
        type: type,
        topic: topic ?? this.topic,
        date: date,
        oldDate: oldDate,
        extendByDays: extendByDays,
        text: text,
        dayBorrowed: dayBorrowed ?? this.dayBorrowed,
        disownsDay: disownsDay,
        isCorrection: isCorrection ?? this.isCorrection,
        isUnsure: isUnsure,
        hint: hint,
      );

  /// The same without its date counting, for "Not sure though" after it, or for
  /// "That is fake", which [disowns] it.
  Clause asHearsay({bool disowns = false}) => switch (type) {
    MessageClass.newDeadline ||
    MessageClass.change ||
    MessageClass.cancellation ||
    MessageClass.postponedNoDate => Clause(
      type: MessageClass.hearsay,
      topic: topic,
      date: date,
      oldDate: null,
      extendByDays: null,
      text: text,
      disownsDay: disowns,
    ),
    _ => this,
  };

  @override
  String toString() =>
      'Clause(${type.name}, $topic, $date, $oldDate, $extendByDays'
      '${dayBorrowed ? ', borrowed' : ''}${disownsDay ? ', disowned' : ''}'
      '${isCorrection ? ', correction' : ''})';
}

/// Whether both clauses say the same of the same work.
bool saysTheSame(Clause a, Clause b) =>
    a.type == b.type &&
    a.topic == b.topic &&
    a.date?.due == b.date?.due &&
    a.oldDate == b.oldDate &&
    a.extendByDays == b.extendByDays &&
    a.hint == b.hint;
