import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

import 'replay_helpers.dart';

/// Exports give no seconds. Every case runs with the ids both ways round, so
/// that neither order of reading is the lucky one.
void main() {
  void bothWays(
    List<ChatMessage> earlier,
    String one,
    String other,
    void Function(ReplayResult result) check,
  ) {
    for (final (a, b) in [('a', 'b'), ('b', 'a')]) {
      check(
        run([...earlier, say(one, at(5), id: a), say(other, at(5), id: b)]),
      );
    }
  }

  test('cancelled and announced in one minute leaves the new one', () {
    bothWays(
      [say('DBMS quiz on 7 Jan', at(4))],
      'DBMS quiz cancelled',
      'DBMS quiz on 12 Jan',
      (result) =>
          expect(listed(result), ['DBMS quiz: 7 cancelled', 'DBMS quiz: 12']),
    );
  });

  test('postponed and announced in one minute has the new date', () {
    bothWays(
      [say('DBMS assignment 2 due 6 Jan', at(4))],
      'DBMS assignment 2 postponed',
      'DBMS assignment 2 due 12 Jan',
      (result) {
        expect(listed(result), ['DBMS assignment 2: 12']);
        expect(result.deadlines.single.flags, isEmpty);
      },
    );
  });

  test('two dates announced in one minute keep the earlier and ask', () {
    bothWays(
      const [],
      'DBMS assignment 2 due 8 Jan',
      'sorry, DBMS assignment 2 due 7 Jan',
      (result) {
        expect(listed(result), ['DBMS assignment 2: 7']);
        expect(result.deadlines.single.reminderDates, [jan(7), jan(8)]);
        final q = result.questions.single;
        expect(q.kind, QuestionKind.whichDate);
        expect((q.proposed, q.alternative), (jan(7), jan(8)));
      },
    );
  });

  test('without a number the later one may be other work', () {
    for (final work in ['DBMS assignment', 'assignment']) {
      bothWays(const [], '$work due 8 Jan', '$work due 7 Jan', (result) {
        expect(listed(result), ['$work: 7']);
        expect(result.deadlines.single.reminderDates, [jan(7), jan(8)]);
        expect(kinds(result), [QuestionKind.newOrChange]);
      });
    }
  });

  test('a move denied in its own minute asks', () {
    for (final denial in [
      'No, DBMS assignment 2 is not moved, Wednesday only',
      'DBMS assignment 2 is not moved',
    ]) {
      for (final (moveId, denialId) in [('a', 'b'), ('b', 'a')]) {
        final result = run([
          say('DBMS assignment 2 due 6 Jan', at(4)),
          say('DBMS assignment 2 moved to 8 Jan', at(5), id: moveId),
          say(denial, at(5), by: 'Bala', id: denialId),
        ]);
        expect(listed(result), ['DBMS assignment 2: 8']);
        expect(result.deadlines.single.reminderDates, [jan(6), jan(8)]);
        expect(kinds(result), [QuestionKind.conflict]);
      }
    }
  });

  test('a cancellation denied in its own minute asks', () {
    bothWays(
      [say('DBMS quiz on 7 Jan', at(4))],
      'DBMS quiz cancelled',
      'DBMS quiz is not cancelled',
      (result) => expect(kinds(result), [QuestionKind.conflict]),
    );
  });

  group('three dates in one minute', () {
    test('are one question that loses none', () {
      for (final days in [
        [7, 8, 9],
        [8, 7, 9],
        [9, 8, 7],
        [8, 9, 7],
      ]) {
        final result = run([
          for (final (i, day) in days.indexed)
            say('DBMS assignment 2 due $day Jan', at(5), id: '$i'),
        ]);
        expect(listed(result), ['DBMS assignment 2: 7']);
        expect(result.deadlines.single.reminderDates, [jan(7), jan(8), jan(9)]);
        final q = result.questions.single;
        expect(q.kind, QuestionKind.whichDate);
        expect((q.proposed, q.alternative), (jan(7), jan(9)));
      }
    });

    test('are settled by a clear date the next day', () {
      final result = run([
        for (final day in [8, 9, 7])
          say('DBMS assignment 2 due $day Jan', at(5), id: '$day'),
        say('DBMS assignment 2 due 8 Jan', at(6)),
      ]);
      expect(listed(result), ['DBMS assignment 2: 8']);
      expect(result.questions, isEmpty);
    });
  });
}
