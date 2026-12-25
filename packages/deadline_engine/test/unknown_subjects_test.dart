import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

/// Chats of a student who has not entered any subjects.
void main() {
  final lexicon = Lexicon.fromJson(File('lib/lexicon.json').readAsStringSync());

  ReplayResult read(List<String> texts) {
    var hour = 8;
    return replay(
      messages: [
        for (final text in texts)
          ChatMessage(
            id: 'm$hour',
            groupId: 'g',
            sender: 'Arun',
            text: text,
            sentAt: DateTime(2027, 1, 4, hour++),
            source: MessageSource.export,
            edited: false,
            deleted: false,
          ),
      ],
      edits: const [],
      subjects: const [],
      lexicon: lexicon,
    );
  }

  List<String> list(List<String> texts) => [
    for (final d in read(texts).deadlines)
      '${d.title}, ${d.due.day.day}, ${d.status.name}',
  ];

  test('a subject the app does not know stays in the title', () {
    for (final (text, title) in [
      ('Maths assignment due 13 Jan', 'Maths assignment'),
      ('math quiz on 13 Jan', 'math quiz'),
      (
        'Submit data structures assignment by 13 Jan',
        'data structures assignment',
      ),
      ('Kindly upload Physics lab record by 13 Jan', 'Physics record'),
      ('chemistry surprise test on 13 Jan', 'chemistry quiz'),
      ('Assignment 2 for physics due 13 Jan', 'physics assignment 2'),
      (
        'record of Engineering Graphics due 13 Jan',
        'Engineering Graphics record',
      ),
    ]) {
      expect(list([text]), ['$title, 13, open'], reason: text);
    }
  });

  test('a subject of two small letters stays in the title', () {
    expect(list(['os test is scheduled tomorrow']), ['os quiz, 5, open']);
    expect(list(['Os quiz on 13 Jan']), ['Os quiz, 13, open']);
    final result = read(['os quiz on 13 Jan', 'cn quiz cancelled']);
    expect(result.deadlines.single.status, DeadlineStatus.open);
    for (final word in ['da', 'so', 'hi', 'ya', 'it', 'my', 'no', 'pls']) {
      expect(
        list(['$word quiz on 13 Jan']),
        everyElement('quiz, 13, open'),
        reason: word,
      );
    }
  });

  test('an everyday word is not taken for a subject', () {
    for (final text in [
      'Submit the assignment by 13 Jan',
      'Good morning all, next assignment due 13 Jan',
      'pending assignment due 13 Jan',
      'Guys assignment due 13 Jan',
      "sir's assignment due 13 Jan",
      'Upload your assignment by 13 Jan',
      'assignment for evaluation due 13 Jan',
    ]) {
      expect(list([text]), ['assignment, 13, open'], reason: text);
    }
  });

  test('two unknown subjects are never mixed up', () {
    const maths = 'Maths assignment due 13 Jan';
    expect(list([maths, 'Physics assignment due 15 Jan']), [
      'Maths assignment, 13, open',
      'Physics assignment, 15, open',
    ]);
    for (final other in [
      'Physics assignment cancelled',
      'Physics - assignment cancelled',
      'Assignment for physics cancelled',
      'Physics assignment moved to 20 Jan',
      'physics assignment extended to 20 Jan',
    ]) {
      final result = read([maths, other]);
      final d = result.deadlines.first;
      expect(
        (d.title, d.due.day.day, d.status),
        ('Maths assignment', 13, DeadlineStatus.open),
        reason: other,
      );
      expect(result.questions, isNotEmpty, reason: other);
    }
  });

  test('a change without a subject still finds the only one', () {
    for (final change in [
      'assignment moved to 14 Jan',
      'Pending assignment moved to 14 Jan',
      'maths assignment moved to 14 Jan',
    ]) {
      expect(list(['Maths assignment due 13 Jan', change]), [
        'Maths assignment, 14, open',
      ], reason: change);
    }
  });
}
