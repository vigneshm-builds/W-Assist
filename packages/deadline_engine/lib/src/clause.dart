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
  });

  Clause copyWith({Topic? topic, bool? dayBorrowed}) => Clause(
    type: type,
    topic: topic ?? this.topic,
    date: date,
    oldDate: oldDate,
    extendByDays: extendByDays,
    text: text,
    dayBorrowed: dayBorrowed ?? this.dayBorrowed,
  );

  @override
  String toString() =>
      'Clause(${type.name}, $topic, $date, $oldDate, $extendByDays'
      '${dayBorrowed ? ', borrowed' : ''})';
}
