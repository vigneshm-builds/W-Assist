import 'dart:convert';

import 'package:deadline_engine/src/ics_writer.dart';
import 'package:deadline_engine/src/model.dart';
import 'package:test/test.dart';

DueDate on(int year, int month, int day, [int? minuteOfDay]) =>
    DueDate(day: DateTime(year, month, day), minuteOfDay: minuteOfDay);

Deadline deadline({
  String id = 'd1',
  String title = 'DBMS assignment',
  DueDate? due,
  DeadlineStatus status = DeadlineStatus.open,
  bool ticked = false,
  Set<DeadlineFlag> flags = const {},
  List<HistoryEntry> history = const [],
  Set<String> messageIds = const {},
  int revision = 0,
}) => Deadline(
  id: id,
  groupId: 'g',
  topic: const Topic(
    subject: null,
    kind: null,
    number: null,
    unknownSubject: null,
  ),
  title: title,
  due: due ?? on(2027, 1, 8),
  status: status,
  ticked: ticked,
  flags: flags,
  reminderDates: [due ?? on(2027, 1, 8)],
  history: history,
  messageIds: messageIds,
  revision: revision,
);

final generated = DateTime.utc(2026, 12, 24, 9, 5, 7);

String write(List<Deadline> deadlines) =>
    writeIcs(deadlines, generatedAt: generated);

/// Content lines with folding undone.
List<String> lines(String ics) =>
    ics.replaceAll('\r\n ', '').split('\r\n')..removeLast();

String line(String ics, String name) =>
    lines(ics).singleWhere((l) => l.startsWith('$name:'));

/// Checks every physical line is at most 75 bytes. Decoding each one fails on
/// a character split between two lines.
void expectFolded(String ics) {
  final bytes = utf8.encode(ics);
  var start = 0;
  for (var i = 1; i < bytes.length; i++) {
    if (bytes[i - 1] == 13 && bytes[i] == 10) {
      final physical = bytes.sublist(start, i - 1);
      expect(physical.length, lessThanOrEqualTo(75));
      utf8.decode(physical);
      start = i + 1;
    }
  }
  expect(start, bytes.length);
}

void main() {
  test('writes the whole calendar for one all-day deadline', () {
    expect(
      write([deadline(revision: 3)]),
      'BEGIN:VCALENDAR\r\n'
      'VERSION:2.0\r\n'
      'PRODID:-//Deadline Radar//EN\r\n'
      'CALSCALE:GREGORIAN\r\n'
      'BEGIN:VEVENT\r\n'
      'UID:d1@deadline-radar\r\n'
      'DTSTAMP:20261224T090507Z\r\n'
      'SEQUENCE:3\r\n'
      'DTSTART;VALUE=DATE:20270108\r\n'
      'DTEND;VALUE=DATE:20270109\r\n'
      'SUMMARY:DBMS assignment\r\n'
      'END:VEVENT\r\n'
      'END:VCALENDAR\r\n',
    );
  });

  test('no deadlines gives an empty calendar', () {
    const empty =
        'BEGIN:VCALENDAR\r\n'
        'VERSION:2.0\r\n'
        'PRODID:-//Deadline Radar//EN\r\n'
        'CALSCALE:GREGORIAN\r\n'
        'END:VCALENDAR\r\n';
    expect(write([]), empty);
    expect(write([deadline(ticked: true)]), empty);
  });

  test('only open, unticked deadlines are written', () {
    final ics = write([
      deadline(id: 'open', flags: {DeadlineFlag.checkDate}),
      deadline(id: 'ticked', ticked: true),
      deadline(id: 'cancelled', status: DeadlineStatus.cancelled),
      deadline(id: 'dismissed', status: DeadlineStatus.dismissed),
    ]);
    expect(lines(ics).where((l) => l.startsWith('UID:')), [
      'UID:open@deadline-radar',
    ]);
  });

  test('events are ordered by due date, then id', () {
    final input = [
      deadline(id: 'e', due: on(2027, 1, 9)),
      deadline(id: 'd', due: on(2027, 1, 8)),
      deadline(id: 'c', due: on(2027, 1, 8, 1020)),
      deadline(id: 'b', due: on(2027, 1, 8)),
      deadline(id: 'a', due: on(2027, 1, 9)),
    ];
    final ids = [
      for (final l in lines(write(input)))
        if (l.startsWith('UID:')) l.substring(4, 5),
    ];
    expect(ids, ['c', 'b', 'd', 'a', 'e']);
    expect([for (final d in input) d.id], ['e', 'd', 'c', 'b', 'a']);
  });

  test('a timed deadline has a floating start and no end', () {
    final ics = write([deadline(due: on(2027, 1, 8, 17 * 60))]);
    expect(lines(ics), contains('DTSTART:20270108T170000'));
    expect(ics, isNot(contains('DTEND')));
    expect(ics, isNot(contains('TZID')));
  });

  test('times keep their minutes, and midnight is a time', () {
    expect(
      lines(write([deadline(due: on(2027, 1, 8, 0))])),
      contains('DTSTART:20270108T000000'),
    );
    expect(
      lines(write([deadline(due: on(2027, 1, 8, 1439))])),
      contains('DTSTART:20270108T235900'),
    );
  });

  test('an all-day event ends the next day across month and year ends', () {
    final ends = {
      on(2027, 1, 31): '20270201',
      on(2026, 12, 31): '20270101',
      on(2027, 2, 28): '20270301',
      on(2028, 2, 28): '20280229',
      on(2028, 2, 29): '20280301',
    };
    ends.forEach((due, end) {
      expect(
        lines(write([deadline(due: due)])),
        contains('DTEND;VALUE=DATE:$end'),
      );
    });
  });

  test('DTSTAMP is converted to UTC', () {
    final ics = writeIcs([
      deadline(),
    ], generatedAt: DateTime.utc(2026, 12, 31, 23, 59, 59).toLocal());
    expect(line(ics, 'DTSTAMP'), 'DTSTAMP:20261231T235959Z');
  });

  test('escapes commas, semicolons, backslashes and new lines', () {
    final ics = write([deadline(title: 'a,b;c\\d\\,e\\\nf\r\ng\rh\\n')]);
    expect(line(ics, 'SUMMARY'), r'SUMMARY:a\,b\;c\\d\\\,e\\\nf\ng\nh\\n');
    expect(ics.replaceAll('\r\n', ''), isNot(matches('[\r\n]')));
  });

  test('strips control characters from titles', () {
    final ics = write([deadline(title: 'a\u0000b\tc\u001bd\u007fe\u0085f')]);
    expect(line(ics, 'SUMMARY'), 'SUMMARY:abcdef');
  });

  test('escapes the UID like other text', () {
    final ics = write([deadline(id: 'a,b;c\\d\ne')]);
    expect(line(ics, 'UID'), r'UID:a\,b\;c\\d\ne@deadline-radar');
  });

  test('folds only past 75 bytes', () {
    // "SUMMARY:" is 8 bytes.
    final fits = write([deadline(title: 'x' * 67)]);
    expect(fits, contains('SUMMARY:${'x' * 67}\r\n'));
    final over = write([deadline(title: 'x' * 68)]);
    expect(over, contains('SUMMARY:${'x' * 67}\r\n x\r\n'));
  });

  test('continuation lines are at most 75 bytes with their space', () {
    final ics = write([deadline(title: 'x' * 200)]);
    expect(
      ics,
      contains('SUMMARY:${'x' * 67}\r\n ${'x' * 74}\r\n ${'x' * 59}\r\n'),
    );
  });

  test('folding never splits Tamil or emoji characters', () {
    for (final character in ['த', '📚', 'é']) {
      for (var offset = 0; offset < 4; offset++) {
        final title = 'x' * offset + character * 80;
        final ics = write([deadline(title: title)]);
        expectFolded(ics);
        expect(line(ics, 'SUMMARY'), 'SUMMARY:$title');
      }
    }
  });

  test('folds a long UID too', () {
    final id = 'i' * 100;
    final ics = write([deadline(id: id)]);
    expectFolded(ics);
    expect(line(ics, 'UID'), 'UID:$id@deadline-radar');
  });

  test('no source message text appears', () {
    final ics = write([
      deadline(
        messageIds: {'secret-message'},
        history: [
          HistoryEntry(
            messageId: 'secret-message',
            sender: 'secret-sender',
            at: DateTime(2026, 12, 20),
            from: null,
            to: on(2027, 1, 8),
            reasons: const ['secret-reason'],
          ),
        ],
      ),
    ]);
    expect(ics, isNot(contains('secret')));
    for (final name in ['DESCRIPTION', 'VALARM', 'METHOD']) {
      expect(ics, isNot(contains(name)));
    }
  });
}
