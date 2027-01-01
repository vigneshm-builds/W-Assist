import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_engine/src/tanglish.dart';
import 'package:deadline_engine/src/word_model.dart';
import 'package:test/test.dart';

void main() {
  const taps = [
    (text: 'Nimbus placement OA on Friday', isWanted: true),
    (text: 'Cricket trials on Friday', isWanted: false),
    (text: 'Placement talk by Vertex', isWanted: true),
    (text: 'Cricket jersey payment', isWanted: false),
    (text: 'OA link for Orbit placement', isWanted: true),
    (text: 'Inter-college cricket match', isWanted: false),
  ];

  test('the sigmoid turns a total into a chance', () {
    expect(sigmoid(0), 0.5);
    expect(sigmoid(1.7), closeTo(0.85, 0.01));
    expect(sigmoid(-0.2), closeTo(0.45, 0.01));
  });

  test('without lessons it does not know', () {
    expect(WordModel.train(const []).chance('Placement OA'), 0.5);
  });

  test('a message it never saw gets the side of its words', () {
    final model = WordModel.train(taps);
    expect(model.chance('Zenith placement OA tomorrow'), greaterThan(0.7));
    expect(model.chance('Cricket practice tomorrow'), lessThan(0.3));
  });

  test('words it never saw decide nothing', () {
    final model = WordModel.train(taps);
    expect(model.chance('Photography walk'), closeTo(0.5, 0.15));
  });

  test('it learns from two letters, such as OA', () {
    final model = WordModel.train(const [
      (text: 'OA link', isWanted: true),
      (text: 'Cricket link', isWanted: false),
    ]);
    expect(model.chance('OA'), greaterThan(model.chance('Cricket')));
  });

  test('"not important" counts as a pair of words', () {
    expect(wordsAndPairs('Not important'), contains('not important'));
  });

  test('it says which words decided', () {
    final why = WordModel.train(taps).reasons('Zenith placement tomorrow');
    expect(why.first.word, 'placement');
    expect(why.first.weight, greaterThan(0));
  });

  test('a lesson taken away is forgotten', () {
    final without = WordModel.train(taps.take(5).toList());
    final again = WordModel.train([...taps]..removeLast());
    expect(again.chance('Cricket'), without.chance('Cricket'));
  });

  test('strange text breaks nothing', () {
    final model = WordModel.train(taps);
    for (final text in [
      '',
      '   ',
      '12:30',
      '🎉🎉',
      'நாளை தேர்வு',
      'a' * 5000,
    ]) {
      expect(model.chance(text), inInclusiveRange(0, 1), reason: text);
    }
  });

  test('Tamil filler is no lesson, and names and English stay', () {
    expect(wordsAndPairs('Machi cricket match iruku, ellarum vaanga'), {
      'cricket',
      'match',
      'cricket match',
    });
    for (final word in [
      'manikandan', 'manifest', 'change', 'village', 'malayalam', 'plan', //
      'arunachalam', 'gluten', 'written', 'sanitizer', 'velocity', 'umbrella',
      'illustration', 'indoor', 'inning', 'dance', 'paper', 'lab',
    ]) {
      expect(isTamilFiller(word), isFalse, reason: word);
    }
  });

  test('filler is known in the spelling the app gives it', () {
    final lexicon = Lexicon.fromJson(
      File('lib/lexicon.json').readAsStringSync(),
    );
    final text = lexicon.normalise('Quanta 2 maniku varanum, naalaikku venum');
    expect(wordsAndPairs(text), {'quanta'});
  });
}
