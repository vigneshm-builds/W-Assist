/// Tamil words in English letters. Everyone spells them in a way of their own,
/// so they are known by how they sound and end, not from a list.
library;

/// The perfect of a verb, after its stem: "-tanga", "-rukaanga", "-tar",
/// "-yachu", "-duchu", "-yirukku". The question ("-tangala", "-yacha") is not
/// one of them, for a word has to end here.
const _done =
    '(?:'
    '(?:[iuy]*(?:t+|r[iu]*k+))(?:a+ng+h?a+|a+r+u*|a+n|o+m|e+n)'
    '|[iuy]*(?:ya+|a+)ch+[iu]+'
    '|[iuy]*(?:[dtgr][iu]+)+ch+[iu]+'
    '|[iuy]*r[iu]+k+[iu]+'
    ')';

const _forDay = r'(?:[ \t]*(?:u?k+u+l+a+)|u?k+u+)?';

/// The days by their Tamil names, Monday first.
const _days = {
  'monday': 'th?inga+l?',
  'tuesday': '(?:s|ch)ev+a+i?',
  'wednesday': '[bp]h?u(?:dh?|th?)a+n?',
  'thursday': 'v[iy]+[ae]*(?:zh|lh?|z)a+n?',
  'friday': 'vel+i+',
  'saturday': 'sa+ni+',
  'sunday': '(?:g?n|n?g)[yj]?a+y?i[rt]+u+',
};

const _kizhamai = r'[ \t]*k+[ie](?:zh?|lh?|y)a+m[ae]+i?';

/// What tells that a name such as "velli", which is also silver, is a day.
const _beforeDay =
    r'(?:next week|next|last date|last day|date|naal|indha|this|by|on)[ \t]+';

final _rules = <(RegExp, String Function(Match))>[
  _word('n[ae]+l+a*n+(?:a+i?|i+)k+(?:u+|i+|e+)', 'naalanniku'),
  _word('n[ae]+l(?:a+i*|i+)k+(?:u+|i+|e+)', 'naalaiku'),
  // Not "enakku", for me.
  _word('(?:i+n+(?:a+i*|i+)|en+(?:a+i+|i+))k+(?:u+|i+|e+)', 'innaiku'),
  _word(r'ad[uh]*th*a+[ \t]*va+ra+m', 'next week'),
  _word(r'ad[uh]*th*a+(?=[ \t]+\p{L})', 'next'),
  _word(r'kada+i?si+[ \t]+(?:na+l(?:u+)?|date|day)', 'last date'),
  for (final MapEntry(key: day, value: name) in _days.entries) ...[
    _dayRule('$name$_kizhamai($_forDay)', day),
    if (day != 'saturday') ...[
      _dayRule('(?<=$_beforeDay)$name($_forDay)', day),
      _dayRule('$name(u?k+u+(?:l+a+)?|[ \\t]+k+u+l+a+)', day),
    ],
  ],
  _word('ma+th+(?:$_done)', 'maathitanga'),
  _word(
    'thal+i+[ \\t]*(?:v[ae]ch+|po+(?:t+|y+|i+|n+)?)(?:$_done)',
    'thalli vechutanga',
  ),
  // "Has it not been?" says no more than "it has not".
  _word('a+ga+l+a+i?y[ae]+', 'aagala'),
  _word('pan+a+l+a+i?y[ae]+', 'pannala'),
  _word(r'kudu\p{L}*num', 'kudukanum'),
  _word(r'mudi\p{L}*num', 'mudikanum'),
  _word(r'pan+\p{L}*num', 'pannanum'),
  _word('pan+i[dr]u+n?ga+', 'pannunga'),
  _word('mudi(?:ch+)?[iu][dr]u+n?ga+', 'mudinga'),
  _word('kudu(?:th+)?[iu][dr]u+n?ga+', 'kudunga'),
  _word('sa+ya+n(?:g|dh?|th?)[ai][lr][ae]m', 'saayandhiram'),
  _word('ka+la+i?(?:yi)?la+', 'kaalaila'),
  _word('man+i+k+u+', 'manikku'),
];

RegExp _whole(String pattern) => RegExp(
  '(?<![\\p{L}\\p{M}\\p{N}])(?:$pattern)(?![\\p{L}\\p{M}\\p{N}])',
  unicode: true,
);

(RegExp, String Function(Match)) _word(String pattern, String word) =>
    (_whole(pattern), (_) => word);

(RegExp, String Function(Match)) _dayRule(String pattern, String day) => (
  _whole(pattern),
  (m) {
    final end = m[1] ?? '';
    if (end.isEmpty) return day;
    return '$day ${RegExp('l+a').hasMatch(end) ? 'kulla' : 'ku'}';
  },
);

/// [text], in lower case, with these words as the word list spells them.
String spellTanglish(String text) {
  for (final (pattern, word) in _rules) {
    text = text.replaceAllMapped(pattern, word);
  }
  return text;
}

/// Tamil words that only hold a sentence together: small words, times of the
/// day, and verbs by how they end, such as "pannanum", "vaanga" and "irukku".
final _filler = RegExp(
  '^(?:ku|la|da|di|pa|ma|nu|ah|dei|dai|machi|machan|thaan|than|um|oda|kooda|'
  'kulla|munnadi|varaikum|namma|enga|unga|naan|nee|ellar[a-z]*|ella[a-z]*|'
  'n[ae]+l+a[a-z]*k[uie]+|inn[a-z]*k[uie]+|mani(?:k+u?|yil|la)?|kaalaila|'
  'ki[zl]ha?mai|vel+i|sani|irun?[dk][a-z]*|illa(?:ma|i)?|ven[ua]m|kandipa|'
  // Not Malayalam, nor a place such as Arunachalam.
  '[a-z]{2,}(?:anum|[au]nga|angha|(?<!ay|ch)alam|arom|irom|(?<!gl)[iu]ten|'
  'uvan?ga|achu|iruku))\$',
);

/// Whether [word] says nothing about what a message is about. It is in small
/// letters.
bool isTamilFiller(String word) => _isFiller[word] ??= _filler.hasMatch(word);

/// The answers so far, for the same words come again and again.
final _isFiller = <String, bool>{};
