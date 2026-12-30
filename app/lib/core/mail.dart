/// The mail accounts, and what became of their mails.
library;

import 'package:deadline_engine/deadline_engine.dart';

/// What the listener gives for a mail with a one-time code.
const codeMark = '\u0000code';

/// How long what has no date stays in sight.
const keptFindingDays = 14;

/// How long what was left out can still be brought back.
const keptLeftOutDays = 7;

const _names = {
  'com.google.android.gm': 'Gmail',
  'com.microsoft.office.outlook': 'Outlook',
  'com.yahoo.mobile.client.android.mail': 'Yahoo Mail',
  'com.samsung.android.email.provider': 'Samsung Email',
};

/// What the phone calls the other apps that are read.
Map<String, String> appNames = const {};

String mailAppName(String app) => _names[app] ?? appNames[app] ?? app;

/// The app and the address in the id of a mail group.
({String app, String account}) mailAccount(String groupId) {
  final parts = groupId.split(':');
  return (app: parts[1], account: parts.skip(2).join(':'));
}

String mailGroupName(String groupId) {
  final (:app, :account) = mailAccount(groupId);
  return account.isEmpty ? mailAppName(app) : account;
}

/// What was done with a mail.
enum MailFate {
  important('listed as important'),
  unsure('put in Not sure'),
  promotion('left out'),
  code('dropped, it was a code or a sign-in alert');

  final String words;
  const MailFate(this.words);

  static MailFate of(MailSort sort) => switch (sort) {
    MailSort.important => important,
    MailSort.unsure => unsure,
    MailSort.promotion => promotion,
  };
}

/// The last mail of an account and how many had each fate.
class MailSeen {
  final DateTime last;
  final MailFate fate;
  final Map<MailFate, int> counts;

  const MailSeen({
    required this.last,
    required this.fate,
    required this.counts,
  });

  MailSeen.first(DateTime at, MailFate fate)
    : this(last: at, fate: fate, counts: {fate: 1});

  MailSeen and(DateTime at, MailFate fate) => MailSeen(
    last: at.isAfter(last) ? at : last,
    fate: at.isBefore(last) ? this.fate : fate,
    counts: {...counts, fate: (counts[fate] ?? 0) + 1},
  );

  Map<String, Object?> toJson() => {
    'last': last.microsecondsSinceEpoch,
    'fate': fate.name,
    'counts': {for (final e in counts.entries) e.key.name: e.value},
  };

  factory MailSeen.fromJson(Map<String, Object?> json) => MailSeen(
    last: DateTime.fromMicrosecondsSinceEpoch(json['last']! as int),
    fate: MailFate.values.byName(json['fate']! as String),
    counts: {
      for (final e in (json['counts']! as Map).entries)
        MailFate.values.byName(e.key as String): e.value as int,
    },
  );
}
