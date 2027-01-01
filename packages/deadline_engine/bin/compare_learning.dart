/// Compares ways of learning which messages a student wants.
///
/// The messages are in test/learning_messages.txt, all made up. A made-up student decides about some of
/// them, each way learns from that, and is asked about the others.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:deadline_engine/src/word_model.dart';

/// Which topics each made-up student wants.
const students = {
  'looking for a job': {'placement', 'college', 'learning'},
  'already placed': {'sport', 'club', 'social', 'college'},
  'sporty': {'sport', 'social', 'college'},
  'only what is official': {'college', 'placement'},
};

typedef Sample = ({String text, bool isWanted});

/// From 0 (not wanted) to 1, and whether to say "probably not for you".
typedef Answer = ({double score, bool isFlagged});
typedef Way = Answer Function(String text);

/// Below this chance a message is flagged. Chosen before the first run.
const limit = 0.2;

ChatMessage message(int i, String text, DateTime at) => ChatMessage(
  id: 'm$i',
  groupId: 'class',
  sender: 'A',
  text: text,
  sentAt: at,
  source: MessageSource.notification,
  edited: false,
  deleted: false,
);

Learned _learn(List<Sample> known) => Learned([
  for (final (i, s) in known.indexed)
    Lesson(
      sender: 'class',
      title: s.text,
      isWanted: s.isWanted,
      at: DateTime(2027, 1, 1, 0, i),
      isMail: false,
      isPicked: s.isWanted,
    ),
]);

/// What the app leaves out.
Way rules(List<Sample> known) {
  final learned = _learn(known);
  return (text) {
    final m = message(0, text, DateTime(2027, 2));
    final isFlagged = learned.isUnwanted(m);
    return (
      score: isFlagged
          ? 0
          : learned.isWanted(m)
          ? 1
          : 0.5,
      isFlagged: isFlagged,
    );
  };
}

/// What the app leaves out or marks as probably not for the student.
Way app(List<Sample> known) {
  final learned = _learn(known);
  final (said, guess) = (rules(known), regression(known));
  return (text) {
    final a = said(text);
    final isMarked = learned.isUnlikely(message(0, text, DateTime(2027, 2)));
    return (
      score: a.score == 0.5 ? guess(text).score : a.score,
      isFlagged: a.isFlagged || isMarked,
    );
  };
}

Way bayes(List<Sample> known) {
  final counts = {true: <String, int>{}, false: <String, int>{}};
  final size = {true: 0, false: 0};
  for (final s in known) {
    size[s.isWanted] = size[s.isWanted]! + 1;
    for (final w in wordsAndPairs(s.text)) {
      counts[s.isWanted]!.update(w, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return (text) {
    var total = log((size[true]! + 1) / (size[false]! + 1));
    for (final w in wordsAndPairs(text)) {
      double share(bool side) =>
          ((counts[side]![w] ?? 0) + 1) / (size[side]! + 2);
      if (counts.values.any((c) => c.containsKey(w))) {
        total += log(share(true) / share(false));
      }
    }
    final score = sigmoid(total);
    return (score: score, isFlagged: score < limit);
  };
}

Way regression(List<Sample> known) {
  final model = WordModel.train(known);
  return (text) {
    final score = model.chance(text);
    return (score: score, isFlagged: score < limit);
  };
}

/// How often a wanted message is placed above an unwanted one. A half is
/// guessing.
double ranking(List<double> wanted, List<double> unwanted) {
  var sum = 0.0;
  for (final a in wanted) {
    for (final b in unwanted) {
      sum += a > b
          ? 1
          : a == b
          ? 0.5
          : 0;
    }
  }
  return sum / (wanted.length * unwanted.length);
}

typedef Message = ({String topic, String style, String text, bool isLocked});

List<Message> read() => [
  for (final line in File('test/learning_messages.txt').readAsLinesSync())
    if (line.isNotEmpty && !line.startsWith('#'))
      if (line.split(' | ') case [final topic, final style, final text])
        (
          topic: topic.replaceFirst('!', ''),
          style: style,
          text: text.replaceAll(r'\n', '\n'),
          isLocked: topic.startsWith('!'),
        ),
];

const ways = {
  'rules': rules,
  'Naive Bayes': bayes,
  'model': regression,
  'app (rules + model)': app,
};

String percent(num part, num all) =>
    all == 0 ? '-' : '${(100 * part / all).toStringAsFixed(1)}%';

/// Each way after [taps] decisions, as lines of a table.
String compare(int taps, {required bool isLast, int runs = 50}) {
  final all = read();
  final open = [
    for (final m in all)
      if (!m.isLocked) m,
  ];
  final out = StringBuffer();
  for (final MapEntry(key: name, value: way) in ways.entries) {
    final order = <String, List<double>>{};
    final caught = <String, int>{}, unwanted = <String, int>{};
    final wrong = <String, int>{}, wanted = <String, int>{};
    for (final likes in students.values) {
      for (var run = 0; run < runs; run++) {
        final random = Random(run);
        final mixed = [...open]..shuffle(random);
        final answer = way([
          for (final m in mixed.take(taps))
            (
              text: m.text,
              // One tap in twenty is a slip of the finger.
              isWanted: likes.contains(m.topic) != (random.nextInt(20) == 0),
            ),
        ]);
        final asked = isLast
            ? [
                for (final m in all)
                  if (m.isLocked) m,
              ]
            : mixed.skip(taps).toList();
        final scores = <String, Map<bool, List<double>>>{};
        for (final m in asked) {
          final a = answer(m.text), isWanted = likes.contains(m.topic);
          for (final style in [m.style, 'all']) {
            (scores[style] ??= {true: [], false: []})[isWanted]!.add(a.score);
            void add(Map<String, int> to, bool it) =>
                to[style] = (to[style] ?? 0) + (it ? 1 : 0);
            add(isWanted ? wanted : unwanted, true);
            add(isWanted ? wrong : caught, a.isFlagged);
          }
        }
        for (final MapEntry(key: style, value: s) in scores.entries) {
          if (s[true]!.isNotEmpty && s[false]!.isNotEmpty) {
            (order[style] ??= []).add(ranking(s[true]!, s[false]!));
          }
        }
      }
    }
    for (final style in ['short', 'long', 'tanglish', 'all']) {
      final o = order[style];
      if (o == null) continue;
      out.writeln(
        '${'$taps'.padRight(6)}${name.padRight(24)}${style.padRight(10)}'
        '${percent(o.reduce((a, b) => a + b), o.length).padLeft(12)}'
        '${percent(caught[style]!, unwanted[style]!).padLeft(17)}'
        '${percent(wrong[style]!, wanted[style]!).padLeft(16)}'
        '${percent(caught[style]!, caught[style]! + wrong[style]!).padLeft(14)}',
      );
    }
  }
  return '$out';
}

Future<void> main(List<String> args) async {
  final isLast = args.contains('--last');
  stdout.writeln(
    '${'taps'.padRight(6)}${'way'.padRight(24)}${'style'.padRight(10)}'
    '${'order right'.padLeft(12)}${'unwanted caught'.padLeft(17)}'
    '${'wanted flagged'.padLeft(16)}${'labels right'.padLeft(14)}',
  );
  final tables = await Future.wait([
    for (final taps in [10, 20, 40, 80])
      Isolate.run(() => compare(taps, isLast: isLast)),
  ]);
  stdout.writeln(tables.join('\n'));
}
