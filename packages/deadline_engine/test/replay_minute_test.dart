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

  test('a third date in the minute is not lost', () {
    final result = run([
      say('DBMS assignment 2 due 8 Jan', at(5), id: 'a'),
      say('DBMS assignment 2 due 7 Jan', at(5), id: 'b'),
      say('DBMS assignment 2 due 9 Jan', at(5), id: 'c'),
    ]);
    expect(listed(result), ['DBMS assignment 2: 7']);
    expect(result.deadlines.single.reminderDates, [jan(7), jan(8), jan(9)]);
  });
}
