/// Whose message, or which words, call the student like an alarm. The phone
/// compares them itself (Waking.kt), so that it works while the app is closed.
library;

import 'alarms.dart';

enum WakeHow {
  vibrate('Vibrate'),
  ring('Ring'),
  both('Both');

  final String label;
  const WakeHow(this.label);
}

class Wake {
  final String id;
  final String app;
  final String appName;

  /// A person, a group or the sender of a mail. Empty for anyone.
  final String from;

  /// Words in the message. Empty for any message.
  final String word;
  final WakeHow how;
  final bool isOn;

  /// What was sent before does not count.
  final DateTime since;

  const Wake({
    required this.id,
    required this.app,
    required this.appName,
    required this.from,
    required this.word,
    required this.how,
    required this.since,
    this.isOn = true,
  });

  factory Wake.fromJson(Map<String, Object?> json) => Wake(
    id: json['id']! as String,
    app: json['app']! as String,
    appName: json['name']! as String,
    from: json['from']! as String,
    word: json['word']! as String,
    how: WakeHow.values.byName(json['how']! as String),
    isOn: json['on']! as bool,
    since: DateTime.fromMillisecondsSinceEpoch(json['since']! as int),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'app': app,
    'name': appName,
    'from': from,
    'word': word,
    'how': how.name,
    'on': isOn,
    'since': since.millisecondsSinceEpoch,
  };

  Wake turned({required bool on, required DateTime now}) => Wake(
    id: id,
    app: app,
    appName: appName,
    from: from,
    word: word,
    how: how,
    isOn: on,
    since: now,
  );

  bool get rings => how != WakeHow.vibrate;

  String get title => from.isEmpty ? '"$word"' : from;

  String get says => [
    appName,
    if (from.isNotEmpty && word.isNotEmpty) 'with "$word"',
    switch (how) {
      WakeHow.vibrate => 'vibrates',
      WakeHow.ring => 'rings',
      WakeHow.both => 'rings and vibrates',
    },
  ].join(', ');

  /// To see how it is.
  AlarmCall call(DateTime now) => AlarmCall(
    deadlineId: 'wake:$id',
    groupId: 'wake',
    title: title,
    body: 'New message in $appName',
    at: now,
    rings: rings,
    vibrates: how != WakeHow.ring,
  );
}
