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

  /// The keys of the sentences it is made of.
  final List<String> keys;

  const MailSummary({
    required this.text,
    required this.keys,
    required this.days,
    required this.amount,
    required this.isPart,
  });
}

/// The longest summary, about two lines on a phone.
const _limit = 130;

/// The longest one of two sentences.
const _limitOfTwo = 165;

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
  r'we (?:are|would|wish|regret)(?: \p{L}+)? to(?= (?:inform|remind|notify|tell|let|announce|update)\b)|'
  r'i am writing to)'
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

/// A sentence without its numbers and its opening, to find it again.
String sentenceKey(String sentence) => _letters
    .allMatches(_clean(sentence).toLowerCase())
    .map((w) => w[0]!)
    .where((w) => !RegExp(r'\d').hasMatch(w))
    .join(' ');

/// The sentences of [mail] that say something, for the student to pick from.
List<String> sentencesOf(String mail) => [
  for (final part in mailParts(mail).preview.split(_split))
    if (!_filler.hasMatch(part))
      if (_clean(part) case final s when sentenceKey(s).isNotEmpty) s,
];

/// Whether two sentences say the same thing about another day or number.
bool _isAlike(String a, String b) {
  if (a == b) return true;
  final (one, other) = (a.split(' ').toSet(), b.split(' ').toSet());
  final both = one.intersection(other).length;
  return both / (one.length + other.length - both) >= 0.6;
}

/// The sentences of [mail], to know what its sender says every time.
Set<String> sentenceKeys(String mail) => {
  for (final s in mailParts(mail).preview.split(_split))
    if (sentenceKey(s) case final key when key.isNotEmpty) key,
};

// How a sentence is built says what it is for, whatever it is about.

const _object =
    r'(?:the|an?|your|my|our|his|her|its|their|this|that|these|those|it|them|'
    r'him|us|me|any|all|some|more|one|two|both|yourself|here|out|up|in|on|to|'
    r'with|by|for|from|at|if|down|using|\p{Lu}[\p{L}\d]*)';

/// Starts with a verb that is told to someone: "Bring the form", and not
/// "The form", "Forms from last year" or "Bringing the form".
final _told = RegExp(
  r'(?:^|[,;:]\s+(?:please\s+|kindly\s+|then\s+|and\s+)?|\bplease\s+|\bkindly\s+)'
  r'(?!(?:[Tt]he|[Aa]n?|[Ii]t|[Hh]e|[Ss]he|[Ww]e|[Tt]hey|[Yy]ou|I|[Tt]h(?:is|at|ese|ose|ere|en|an)|'
  r'[Mm]y|[Oo]ur|[Yy]our|[Hh]is|[Hh]er|[Ii]ts|[Tt]heir|[Ii]f|[Ww]h\p{L}+|[Hh]ow|[Aa]s|[Aa]t|[Ii]n|'
  r'[Oo]n|[Bb]y|[Ff]or|[Ff]rom|[Tt]o|[Ww]ith|[Oo]f|[Oo]ut|[Uu]p|[Aa]nd|[Oo]r|[Bb]ut|[Ss]o|[Aa]ll|'
  r'[Aa]ny|[Ss]ome|[Oo]nly|[Bb]oth|[Oo]ne|[Tt]wo|[Uu]ntil|[Aa]fter|[Bb]efore|[Aa]lso|[Nn]ot?|'
  r'[Ii]s|[Aa]re|[Ww]as|[Ww]ere|[Ww]ill|[Cc]an|[Hh]as|[Hh]ave|[Bb]ecause|[Mm]ore|[Hh]ere)\b)'
  r'\p{L}{2,}(?<!(?:[^s]s|ed|ing|ly|ion|ment|ity|ness))\s+'
  '$_object'
  r'(?!\p{L})',
  unicode: true,
);

/// Asks for something, or says what has to be.
final _asked = _any(
  r'\?\s*$|\b(?:must|should|needs? to|ha(?:ve|s) to|required?|let (?:me|us) know|'
  r'do(?:n.t| not) (?!hesitate)\p{L}+|make sure|you can(?! follow)|you may)\b',
);

/// Something happened, changed or did not work.
final _happened = _any(
  r"\b(?:not|cannot|no longer|nobody|never|without|unfortunately|instead|stops?|until)\b|"
  r"n[’']t\b|\b(?:ha(?:s|ve)|was|were|is|are|been|being|be) (?:\p{L}+ly |now |almost |also )?"
  r'(?:\p{L}{2,}(?:ed|en|nt|ung|own|ost|ound)|made|put|cut|left|sent|full|low|short|late|closed)\b|'
  r'\bwill (?!be (?:happy|glad))\p{L}+|^(?:\p{L}+ ){1,3}(?:\p{L}{2,}ed|left|sent|came|went|gave|took|got|made|found|lost|'
  r'broke|fell|won|chose|brought|bought|kept|told|said|paid|met|held|began|wrote|put)\b|\bnow\b',
);

/// Tells of a certain thing, not of the sender or of life.
final _ofThing = _any(r'^(?:the|your|an?|my) ');

/// Only polite, or praises the sender.
final _polite = _any(
  r'\b(?:thank(?:s| you)|hop(?:e|ing)|wish(?:es)?|wonderful|lovely|great|nice|best|love|'
  r'enjoy(?:ed)?|happy|glad|delighted|proud|pride|sorry|apologi[sz]e|regret the|appreciated?|'
  r'welcom(?:e|ing)|look(?:ing)? forward|committed|priority|strive|believes?|'
  r'(?:we|you) (?:value|care)|means (?:everything|a lot)|follow us|rate (?:us|your)|'
  r'visit us|stay (?:safe|healthy|tuned)|take care|keep it up|good (?:day|luck)|'
  r'have a|see you|safety is|always)\b|!\s*$',
);

/// Says why the mail was sent, not what it is about.
final _aboutMail = _any(
  r'you(?: are|.re| have)? receiv(?:ed|ing) this|this is an? (?:system|auto)|'
  r'^reply to this e-?mail|^for (?:help|any|more|further)\b|team$',
);

final _name = RegExp(r'(?<=[\p{L}\d,] )\p{Lu}[\p{L}\d]+|\d', unicode: true);

Set<String> _namesIn(String text) => {
  for (final w in _letters.allMatches(text.toLowerCase()))
    if (w[0]!.length > 3) w[0]!,
};

bool _isTold(String s) =>
    _told.hasMatch(s) || _asked.hasMatch(s) || askWords.hasMatch(s);

double _worth(
  String s, {
  required Set<String> about,
  required bool hasDay,
  required bool isUsual,
}) {
  final isTold = _isTold(s);
  final isShort = _letters.allMatches(s).length < 3;
  return (isTold ? 3 : 0) +
      // "Do not" and "until" belong to what is told.
      (_happened.hasMatch(s) ? (isTold ? 1 : 2.5) : 0) +
      (_ofThing.hasMatch(s) ? 1 : 0) +
      (hasDay ? 2.5 : 0) +
      (_amount.hasMatch(s) ? 2 : 0) +
      (_name.hasMatch(s) ? 1 : 0) +
      (_any(r'\byour?\b').hasMatch(s) ? 0.5 : 0) +
      (_namesIn(s).intersection(about).isNotEmpty ? 1 : 0) +
      (strongWords.hasMatch(s) ? 2 : 0) +
      (kindWords.values.any((w) => w.hasMatch(s)) ? 0.5 : 0) -
      (_polite.hasMatch(s) ? 4 : 0) -
      (_aboutMail.hasMatch(s) ? 4 : 0) -
      (isUsual ? 4 : 0) -
      (isShort ? 1.5 : 0);
}

/// [daysIn] reads the days that a sentence names. [usual] holds what the
/// sender also says in other mails. [picks] holds what the student picked in
/// mails of the same sender, and [own] in this one.
MailSummary summarise(
  String mail, {
  required List<DueDate> Function(String sentence) daysIn,
  Set<String> usual = const {},
  List<PickSummary> picks = const [],
  PickSummary? own,
}) {
  final (:subject, :preview) = mailParts(mail);
  final about = _namesIn(subject);
  final lately = [...picks]..sort((a, b) => b.madeAt.compareTo(a.madeAt));

  /// What the latest pick that knows a sentence like this one says of it.
  double taught(String key) {
    for (final p in lately) {
      if (p.wanted.any((k) => _isAlike(k, key))) return 8;
      if (p.unwanted.any((k) => _isAlike(k, key))) return -6;
    }
    return 0;
  }

  double worth(String s) {
    final key = sentenceKey(s);
    return _worth(
          s,
          about: about,
          hasDay: daysIn(s).isNotEmpty,
          isUsual: usual.contains(key),
        ) +
        taught(key);
  }

  final known = {
    for (final w in _letters.allMatches(subject.toLowerCase())) w[0]!,
  };
  bool isNew(String s) =>
      _letters.allMatches(s.toLowerCase()).any((w) => !known.contains(w[0]));

  final sentences = [
    for (final s in sentencesOf(mail))
      if (own == null
          ? s.length > 2 && isNew(s)
          : own.wanted.contains(sentenceKey(s)))
        s,
  ];
  // The earlier of two that are worth the same.
  final ranked = [
    for (final (i, s) in sentences.indexed)
      (at: i, text: s, worth: worth(s) - i * 0.3),
  ]..sort((a, b) => b.worth.compareTo(a.worth));

  final chosen = <({int at, String text, double worth})>[];
  var length = 0;
  for (final s in ranked) {
    // What is the matter and what to do about it: two are enough.
    if (chosen.length == 2) break;
    if (chosen.isNotEmpty &&
        own == null &&
        (s.worth < 2 || length + s.text.length > _limitOfTwo)) {
      continue;
    }
    chosen.add(s);
    length += s.text.length;
  }
  // "Fix that and mail it again" needs what comes before it.
  if (chosen.length == 1 && _isTold(chosen.single.text)) {
    final reason = ranked
        .where((s) => s.at == chosen.single.at - 1 && s.worth > -1)
        .firstOrNull;
    if (reason != null && length + reason.text.length <= _limitOfTwo) {
      chosen.add(reason);
    }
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
    keys: [for (final s in chosen) sentenceKey(s.text)],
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
