/// Says in a line or two what a mail wants, in the mail's own words.
library;

import 'general_words.dart';
import 'mail_sorter.dart';
import 'model.dart';

class MailSummary {
  /// The part that matters, or empty when the subject says it all.
  final String text;

  /// The days it names, the first first.
  final List<DueDate> days;

  /// "Rs 840", or null.
  final String? amount;

  /// Whether the mail says more than this.
  final bool isPart;

  const MailSummary({
    required this.text,
    required this.days,
    required this.amount,
    required this.isPart,
  });
}

/// The longest summary, about two lines on a phone.
const _limit = 130;

RegExp _any(String source) =>
    RegExp(source, caseSensitive: false, unicode: true);

final _link = _any(r'(?:https?://|www\.)\S+');
final _split = RegExp(
  r'\n+|\s*[•|]\s*|(?<=[.!?])(?<!\b(?:Rs|Dr|Mr|Ms|Mrs|Prof|No|St|vs|a\.m|p\.m)\.)\s+(?=[\p{L}\p{N}₹"“])',
  unicode: true,
);

/// Greets, or leads up to what is meant.
final _opening = _any(
  r'^\s*(?:(?:dear|hi|hello|hey|greetings|good (?:morning|afternoon|evening))'
  r'(?:\s[^,.!:]{0,40})?[,.!:]+\s*|'
  r'(?:this (?:mail |email |message )?is (?:just )?(?:to|a (?:gentle |kind |final )?reminder)|'
  r'we (?:are|would|wish)(?: \p{L}+)? to|we regret to|i am writing to)'
  r'(?: (?:inform|remind|notify|tell|let|announce|update))?(?: you)?(?: know)?(?: all)?(?: that| to)?\s+|'
  r'(?:please |kindly )?(?:note|be informed|be reminded)(?: that)?[:,]?\s+|'
  r'as you (?:may |might |already )*know,?\s+|(?:gentle )?reminder[:,]\s*)',
);

/// Says nothing about the matter.
final _filler = _any(
  r'unsubscribe|view (?:this |it )?(?:e-?mail |mail )?in (?:your |a )?browser|'
  r'(?:do not|don.t) reply|privacy policy|all rights reserved|©|'
  r'hope (?:this|you|all)|^\W*(?:thank(?:s| you)|(?:best |kind |warm )?regards|'
  r'yours (?:sincerely|faithfully)|sincerely|cheers|click here|read more|'
  r'learn more|view details)\b|sent from my|automatically generated|'
  r'intended (?:only )?for the (?:recipient|addressee)',
);

final _amount = _any(
  r'(?:₹|\brs\.?|\binr|\$|€|£)\s?\d[\d,]*(?:\.\d{1,2})?|'
  r'\b\d[\d,]*(?:\.\d{1,2})? ?(?:rupees|rs|inr)\b',
);
final _letters = RegExp(r'[\p{L}\p{N}]+', unicode: true);

String _clean(String sentence) {
  var s = sentence.replaceAll(_link, ' ').replaceAll(RegExp(r'\s+'), ' ');
  for (var before = ''; before != s;) {
    before = s;
    s = s.replaceFirst(_opening, '');
  }
  return s.replaceAll(RegExp(r'^[\s,;:>*–-]+|[\s,;:*–-]+$'), '');
}

/// [daysIn] reads the days that a sentence names.
MailSummary summarise(
  String mail, {
  required List<DueDate> Function(String sentence) daysIn,
}) {
  final (:subject, :preview) = mailParts(mail);
  double worth(String s) =>
      (askWords.hasMatch(s) ? 3 : 0) +
      (actionWords.hasMatch(s) ? 2 : 0) +
      (daysIn(s).isNotEmpty ? 3 : 0) +
      (_amount.hasMatch(s) ? 2 : 0) +
      (strongWords.hasMatch(s) ? 3 : 0) +
      (kindWords.values.any((w) => w.hasMatch(s)) ? 2 : 0);

  final known = {
    for (final w in _letters.allMatches(subject.toLowerCase())) w[0]!,
  };
  bool isNew(String s) =>
      _letters.allMatches(s.toLowerCase()).any((w) => !known.contains(w[0]));

  final sentences = [
    for (final part in preview.split(_split))
      if (!_filler.hasMatch(part))
        if (_clean(part) case final s when s.length > 2 && isNew(s)) s,
  ];
  // The earlier of two that are worth the same.
  final ranked = [
    for (final (i, s) in sentences.indexed)
      (at: i, text: s, worth: worth(s) - i * 0.2),
  ]..sort((a, b) => b.worth.compareTo(a.worth));

  final chosen = <({int at, String text, double worth})>[];
  var length = 0;
  for (final s in ranked) {
    // A second sentence must have something to say.
    if (chosen.isNotEmpty && (s.worth < 3 || length + s.text.length > _limit)) {
      continue;
    }
    chosen.add(s);
    length += s.text.length;
  }
  chosen.sort((a, b) => a.at.compareTo(b.at));
  final text = chosen
      .map((s) => _capital(_shorten(s.text, worth)))
      .map((s) => RegExp(r'[.!?…]$').hasMatch(s) ? s : '$s.')
      .join(' ');

  final days = <DateTime, DueDate>{};
  for (final s in mail.split(_split)) {
    for (final d in daysIn(s)) {
      final have = days[d.day];
      if (have?.minuteOfDay == null) days[d.day] = d;
    }
  }
  return MailSummary(
    text: text,
    days: days.values.toList()..sort((a, b) => a.compareTo(b)),
    amount: _amount.firstMatch(mail)?[0]?.trim(),
    isPart:
        _letters.allMatches(text).length < _letters.allMatches(preview).length,
  );
}

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Keeps the clause that matters and as much around it as fits.
String _shorten(String sentence, double Function(String) worth) {
  if (sentence.length <= _limit) return sentence;
  final parts = sentence.split(RegExp(r'(?<=[,;:])\s+|\s+(?=[–-]\s)'));
  var from = 0;
  for (var i = 1; i < parts.length; i++) {
    if (worth(parts[i]) > worth(parts[from])) from = i;
  }
  var to = from + 1;
  int size() => parts.sublist(from, to).join(' ').length;
  while (true) {
    if (to < parts.length && size() + parts[to].length < _limit) {
      to++;
    } else if (from > 0 && size() + parts[from - 1].length < _limit) {
      from--;
    } else {
      break;
    }
  }
  var s = parts.sublist(from, to).join(' ');
  final isCut = s.length > _limit;
  if (isCut) s = s.substring(0, s.lastIndexOf(' ', _limit).clamp(60, _limit));
  s = s.replaceAll(RegExp(r'[\s,;:]+$'), '');
  return '${from > 0 ? '…' : ''}$s'
      '${isCut || to < parts.length ? '…' : ''}';
}
