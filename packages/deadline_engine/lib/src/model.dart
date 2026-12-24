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
enum TaskKind { assignment, record, quiz, exam, project, fee, form, other }

/// What a clause is about.
class Topic {
  final String? subject;
  final TaskKind? kind;
  final int? number;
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
