import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

void main() {
  final lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());
  const subjects = [
    Subject(name: 'DBMS', aliases: []),
    Subject(name: 'OS', aliases: []),
    Subject(name: 'Maths', aliases: []),
  ];
  ChatMessage say(int day, String text) => ChatMessage(
    id: 'm$day${text.hashCode}',
    groupId: 'cse',
    sender: 'Arun',
    text: text,
    sentAt: DateTime(2027, 1, day, 9),
    source: MessageSource.notification,
    edited: false,
    deleted: false,
  );

  Map<String, String> after(String? text) {
    final r = replay(
      messages: [
        say(2, 'DBMS assignment 2 due 8 Jan'),
        say(2, 'OS quiz on 7 Jan'),
        if (text != null) say(4, text),
      ],
      edits: const [],
      subjects: subjects,
      lexicon: lexicon,
    );
    return {
      for (final d in r.deadlines)
        d.topic.subject ?? '-': d.status == DeadlineStatus.cancelled
            ? 'off'
            : d.flags.contains(DeadlineFlag.postponedNoDate)
            ? '?'
            : '${d.due.day.day}',
    };
  }

  /// The lines of [file] that were read wrong, and how many there are.
  (List<String>, int) misses(String file) {
    final wrong = <String>[];
    var all = 0;
    for (final line in File('test/$file').readAsLinesSync()) {
      if (line.startsWith('#') || line.trim().isEmpty) continue;
      all++;
      final [text, expected] = line.split(' => ');
      final want = after(null);
      if (expected != 'same') {
        final [subject, day] = expected.split(' ');
        want[subject] = day;
      }
      final got = after(text);
      if ('$got' != '${{for (final k in got.keys) k: want[k]}}' ||
          got.length != want.length) {
        wrong.add('$line   GOT $got');
      }
    }
    return (wrong, all);
  }

  for (final file in ['tanglish_known.txt', 'tanglish_unseen.txt']) {
    test('Tanglish as it is written: $file', () {
      final (wrong, all) = misses(file);
      printOnFailure('${wrong.length} of $all are wrong');
      if (Platform.environment['SHOW'] == file) {
        printOnFailure(wrong.join('\n'));
      }
      expect(wrong, isEmpty);
    });
  }

  test('words that only look alike stay as they are', () {
    for (final text in [
      'enakku record venum',
      'unakku puriyala',
      'nalla iruku',
      'naalu per',
      'velli came late',
      'sani is absent',
      'this thing is on china',
      'maths by mathan',
      'kalai and kala',
      'mani said so',
      'panna maatom',
      'unlike the manual',
      'maathitangala',
      'maathiyacha',
    ]) {
      expect(lexicon.normalise(text), text);
    }
  });
}
