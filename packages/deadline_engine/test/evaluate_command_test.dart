/// Runs bin/evaluate.dart as a process on invented chats.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// A day above 12 shows that the day comes first.
const _clear = '15/01/27, 9:00 am - Arun: DBMS assignment 2 due 20 Jan\n';

/// 4 January or 1 April: nothing in the file says which.
const _unclear = '04/01/27, 9:00 am - Arun: DBMS assignment 2 due Friday\n';

const _notice =
    '04/01/2027, 6:00 pm - Messages and calls are end-to-end encrypted.\n';

/// Read month first, the second line is no header and there is no message.
const _proven =
    '$_notice'
    '15/01/2027, 6:42 pm - Someone: DBMS assignment 2 submit by 20/01/2027\n';

String _labels(String due) => jsonEncode({
  'subjects': [
    {'name': 'DBMS', 'aliases': <String>[]},
  ],
  'deadlines': [
    {'subject': 'DBMS', 'kind': 'assignment', 'number': 2, 'due': due},
  ],
});

String _counts({int correct = 0, int wrong = 0, int later = 0}) =>
    'correct: $correct\n'
    'missed: 0\n'
    'false deadlines: 0\n'
    'wrong dates: $wrong\n'
    'wrong dates that are later: $later\n'
    'questions: 0\n';

void main() {
  late Directory folder;
  final runs = <String, ProcessResult>{};

  // Every process is started once, side by side, because each takes a while.
  setUpAll(() async {
    final script = File('bin/evaluate.dart').absolute.path;
    folder = Directory.systemTemp.createTempSync('evaluate');
    for (final MapEntry(:key, :value) in {
      'clear.txt': _clear,
      'unclear.txt': _unclear,
      'proven.txt': _proven,
      'notice.txt': _notice,
      'clear.json': _labels('2027-01-20'),
      'day.json': _labels('2027-01-07'),
      'month.json': _labels('2027-04-02'),
    }.entries) {
      File('${folder.path}/$key').writeAsStringSync(value);
    }
    // The temporary folder is the current one, so each run also shows that
    // the command works outside the package.
    await Future.wait([
      for (final MapEntry(:key, :value) in {
        'perfect': ['clear.txt', 'clear.json'],
        'later': ['unclear.txt', 'day.json', '--day-first'],
        'month first': ['--month-first', 'unclear.txt', 'month.json'],
        'unclear': ['unclear.txt', 'day.json'],
        'agreeing': ['clear.txt', 'clear.json', '--day-first'],
        'contradicting': ['proven.txt', 'day.json', '--month-first'],
        'no messages': ['notice.txt', 'clear.json'],
        'missing': ['nothing.txt', 'clear.json'],
        'usage': ['clear.txt'],
      }.entries)
        Process.run(
          Platform.resolvedExecutable,
          [script, ...value],
          workingDirectory: folder.path,
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ).then((result) => runs[key] = result),
    ]);
  });

  tearDownAll(() => folder.deleteSync(recursive: true));

  String text(Object? output) => (output as String).replaceAll('\r\n', '\n');

  void counted(String run, int exitCode, String output) {
    expect(text(runs[run]!.stderr), '');
    expect(text(runs[run]!.stdout), output);
    expect(runs[run]!.exitCode, exitCode);
  }

  /// Nothing on stdout and one line on stderr, so no stack trace.
  void refused(String run, Object sentence) {
    expect(text(runs[run]!.stdout), '');
    expect(text(runs[run]!.stderr).trimRight().split('\n'), [sentence]);
    expect(runs[run]!.exitCode, 2);
  }

  test('a perfect chat prints the counts and exits 0', () {
    counted('perfect', 0, _counts(correct: 1));
  });

  test('a date later than the labelled one exits 1', () {
    counted('later', 1, _counts(wrong: 1, later: 1));
  });

  test('--month-first reads the month first', () {
    counted('month first', 0, _counts(correct: 1));
  });

  test('an unclear day order asks for an option', () {
    refused(
      'unclear',
      allOf(contains('--day-first'), contains('--month-first')),
    );
  });

  test('an option that agrees with the file is accepted', () {
    counted('agreeing', 0, _counts(correct: 1));
  });

  test('an option that the dates contradict is refused', () {
    refused('contradicting', "The export's dates contradict --month-first.");
  });

  test('an export without chat messages is refused', () {
    refused('no messages', 'The export has no chat messages in it.');
  });

  test('a missing file is named', () {
    refused('missing', contains('nothing.txt'));
  });

  test('wrong usage shows how to run it', () {
    refused('usage', startsWith('Usage: '));
  });

  test('no sender name or message text is printed', () {
    for (final run in runs.values) {
      final output = '${run.stdout}${run.stderr}';
      expect(output, isNot(contains('Arun')));
      expect(output, isNot(contains('due ')));
      expect(output, isNot(contains('Someone')));
      expect(output, isNot(contains('submit')));
    }
  });
}
