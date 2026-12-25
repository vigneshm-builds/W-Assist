/// Tells mails that matter from advertising.
library;

import 'general_words.dart';

enum MailSort { important, unsure, promotion }

/// What the student decided for a sender.
enum SenderRule { always, never }

const _mail = 'mail:';

const _dear = [
  GeneralKind.payment,
  GeneralKind.form,
  GeneralKind.interview,
  GeneralKind.study,
  GeneralKind.appointment,
];

/// The id of the group that holds the mails of one account.
String mailGroupId(String app, String account) => '$_mail$app:$account';

bool isMailGroup(String groupId) => groupId.startsWith(_mail);

/// The subject and the preview of a mail, kept as the text of a message.
({String subject, String preview}) mailParts(String text) {
  final cut = text.indexOf('\n');
  return cut < 0
      ? (subject: text.trim(), preview: '')
      : (
          subject: text.substring(0, cut).trim(),
          preview: text.substring(cut + 1).trim(),
        );
}

/// Whether a mail may be about an exam, a fee, an interview or a form: too much
/// to lose to leave it out.
bool isDearMail(String text) => _dear.any((k) => kindWords[k]!.hasMatch(text));

/// Sorts a mail by what it says. One word alone never decides: a mail that
/// both sells and asks for something is unsure, as is one that does neither.
/// [hasDate] says whether it names a day.
MailSort sortMail(String text, {required bool hasDate, SenderRule? rule}) {
  switch (rule) {
    case SenderRule.always:
      return MailSort.important;
    case SenderRule.never:
      return MailSort.promotion;
    case null:
  }
  final isAbout = kindWords.values.any((w) => w.hasMatch(text));
  final matters =
      strongWords.hasMatch(text) ||
      isAbout && (hasDate || actionWords.hasMatch(text)) ||
      hasDate && askWords.hasMatch(text);
  final sells = advertWords.hasMatch(text);
  return switch ((matters, sells)) {
    (true, false) => MailSort.important,
    (false, true) when !isDearMail(text) => MailSort.promotion,
    _ => MailSort.unsure,
  };
}
