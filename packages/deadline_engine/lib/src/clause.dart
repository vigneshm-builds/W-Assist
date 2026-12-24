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

  /// The clause as the sender wrote it.
  final String text;

  const Clause({
    required this.type,
    required this.topic,
    required this.date,
    required this.oldDate,
    required this.extendByDays,
    required this.text,
  });

  @override
  String toString() =>
      'Clause(${type.name}, $topic, $date, $oldDate, $extendByDays)';
}
