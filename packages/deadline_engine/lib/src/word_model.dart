/// A small model that learns from the student's taps which messages matter.
///
/// It is logistic regression: every word has a weight, the weights of a
/// message are added up, and [sigmoid] turns the total into a chance. It is
/// trained anew from the lessons each time, so nothing has to be stored and a
/// tap that is taken back is forgotten by itself.
library;

import 'dart:math';
import 'dart:typed_data';

import 'tanglish.dart';

typedef WordLesson = ({String text, bool isWanted});

double sigmoid(double total) => 1 / (1 + exp(-total));

final _word = RegExp(r'[\p{L}\p{M}]{2,}', unicode: true);

/// Words that are in every sort of message.
const _common = {
  'the', 'and', 'for', 'you', 'your', 'our', 'from', 'with', 'this', 'that', //
  'are', 'was', 'has', 'have', 'will', 'is', 'in', 'on', 'at', 'to', 'of', 'by',
  'be', 'we', 'it', 'as', 'or', 'an', 'all', 'am', 'pm', 'before', 'today',
  'tomorrow', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday',
  'saturday', 'sunday', 'please', 'dear', 'everyone', 'students',
};

/// What the model looks at: each word once, and each two words in a row.
Set<String> wordsAndPairs(String text) {
  final all = [
    for (final w in _word.allMatches(text.toLowerCase()))
      if (!_common.contains(w[0]) && !isTamilFiller(w[0]!)) w[0]!,
  ];
  return {
    ...all,
    for (var i = 1; i < all.length; i++) '${all[i - 1]} ${all[i]}',
  };
}

class WordModel {
  /// How far one mistake moves the weights.
  static const _step = 0.5;

  /// Pulls the weights back towards nothing, so that few lessons are not
  /// learned by heart.
  static const _pull = 0.01;

  /// How often the lessons are gone through.
  static const _rounds = 30;

  final Map<String, double> _weights;
  final double _bias;

  const WordModel._(this._weights, this._bias);

  /// Learns from [lessons], the oldest first.
  factory WordModel.train(List<WordLesson> lessons) {
    // Words go by number, for speed.
    final numbers = <String, int>{};
    final read = [
      for (final l in lessons)
        (
          words: [
            for (final w in wordsAndPairs(l.text))
              numbers.putIfAbsent(w, () => numbers.length),
          ],
          goal: l.isWanted ? 1.0 : 0.0,
        ),
    ];
    final weights = Float64List(numbers.length);
    var bias = 0.0;
    for (var round = 0; round < _rounds; round++) {
      for (final (:words, :goal) in read) {
        if (words.isEmpty) continue;
        final share = 1 / sqrt(words.length);
        var total = 0.0;
        for (final w in words) {
          total += weights[w];
        }
        final error = goal - sigmoid(bias + total * share);
        bias += _step * error * share;
        for (final w in words) {
          weights[w] += _step * (error * share - _pull * weights[w]);
        }
      }
    }
    return WordModel._({
      for (final MapEntry(key: word, value: number) in numbers.entries)
        word: weights[number],
    }, bias);
  }

  /// A long message does not count for more than a short one.
  static double _total(Set<String> words, Map<String, double> w, double bias) =>
      words.isEmpty
      ? bias
      : bias +
            words.fold(0.0, (sum, x) => sum + (w[x] ?? 0)) / sqrt(words.length);

  /// How likely it is that the student wants [text], from 0 to 1.
  double chance(String text) =>
      sigmoid(_total(wordsAndPairs(text), _weights, _bias));

  /// The same from the words of [text] alone. Who removes nearly everything
  /// makes [chance] low also for what was never seen before; this is not.
  double chanceOfWords(String text) =>
      sigmoid(_total(wordsAndPairs(text), _weights, 0));

  /// The words of [text] that decided, the strongest first.
  List<({String word, double weight})> reasons(String text) => [
    for (final w in wordsAndPairs(text))
      if (_weights[w] case final weight?) (word: w, weight: weight),
  ]..sort((a, b) => b.weight.abs().compareTo(a.weight.abs()));
}
