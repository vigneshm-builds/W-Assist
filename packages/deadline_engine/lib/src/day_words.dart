/// Finds the word of a message that named a day the app did not understand.
library;

import 'date_reader.dart';
import 'everyday_words.dart';
import 'lexicon.dart';
import 'model.dart';

const _weekdays = [
  'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', //
  'sunday',
];

final _word = RegExp(r'\p{L}[\p{L}\p{M}]{2,}', unicode: true);

/// How [day] is named by someone who writes at [sentAt]: "tomorrow", or by its
/// weekday. Empty when it is too far away for either.
List<String> namesOfDay(DateTime day, DateTime sentAt) {
  final days = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(sentAt.year, sentAt.month, sentAt.day)).inDays;
  return [
    if (days >= 0 && days < 3)
      const ['today', 'tomorrow', 'day after tomorrow'][days],
    if (days > 0 && days < 7) _weekdays[day.weekday - 1],
  ];
}

/// The words of [said] that nobody knows and that give [day] when they stand
/// for one of [namesOfDay]. Empty when the message names the day already.
List<String> dayWords(
  ChatMessage said,
  DateTime day,
  Lexicon Function(Map<String, String> taught) lexiconWith,
  List<Subject> subjects,
) {
  final names = namesOfDay(day, said.sentAt);
  final lexicon = lexiconWith(const {});
  final text = lexicon.normalise(said.text);
  bool gives(Lexicon lexicon) =>
      DateReader(lexicon)
          .read(lexicon.normalise(said.text), said.sentAt)
          .any((d) => d.due.day == day);
  if (names.isEmpty || gives(lexicon)) return const [];
  final own = {
    for (final s in subjects)
      for (final alias in [s.name, ...s.aliases])
        ...alias.toLowerCase().split(RegExp(r'\s+')),
  };
  final words = {for (final m in _word.allMatches(text)) m[0]!}.where(
    (w) =>
        !lexicon.knows(w) &&
        !everydayWords.contains(w) &&
        !describingWords.contains(w) &&
        !own.contains(w),
  );
  return [
    for (final w in words.take(12))
      if (names.any((name) => gives(lexiconWith({w: name})))) w,
  ];
}
