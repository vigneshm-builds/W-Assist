import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

ParsedExport parse(String raw, {bool? dayFirst}) =>
    parseExport(raw, groupId: 'g', dayFirst: dayFirst);

ChatMessage only(String raw) => parse(raw).messages.single;

List<int> zip(Map<String, String> files) {
  final archive = Archive();
  files.forEach((name, content) {
    archive.addFile(ArchiveFile.bytes(name, utf8.encode(content)));
  });
  return ZipEncoder().encodeBytes(archive);
}

const header = '04/01/2027, 6:42 pm - Priya: ';

void main() {
  group('header formats', () {
    test('android 12h with U+202F', () {
      final m = only('04/01/2027, 6:42\u202fpm - Priya: Hi');
      expect(m.sender, 'Priya');
      expect(m.sentAt, DateTime(2027, 1, 4, 18, 42));
      expect(m.text, 'Hi');
      expect(m.groupId, 'g');
      expect(m.source, MessageSource.export);
      expect(m.edited, isFalse);
      expect(m.deleted, isFalse);
    });

    test('android 24h, 2-digit year', () {
      final m = only('04/01/27, 18:42 - Priya: Hi');
      expect(m.sentAt, DateTime(2027, 1, 4, 18, 42));
    });

    test('ios brackets with seconds', () {
      final m = only('[04/01/27, 6:42:05 PM] Priya: Hi');
      expect(m.sender, 'Priya');
      expect(m.sentAt, DateTime(2027, 1, 4, 18, 42, 5));
      expect(m.text, 'Hi');
    });

    test('dot and dash date separators', () {
      for (final raw in [
        '04.01.27, 18:42 - Priya: Hi',
        '04-01-2027, 18:42 - Priya: Hi',
        '[04.01.27, 18:42:00] Priya: Hi',
      ]) {
        expect(only(raw).sentAt, DateTime(2027, 1, 4, 18, 42), reason: raw);
      }
    });

    test('one date uses one separator', () {
      expect(
        () => parse('04.01-2027, 18:42 - Priya: Hi'),
        throwsA(isA<ExportFormatException>()),
      );
    });

    test('12 am is midnight and 12 pm is noon', () {
      expect(
        only('04/01/2027, 12:05 am - Priya: Hi').sentAt,
        DateTime(2027, 1, 4, 0, 5),
      );
      expect(
        only('04/01/2027, 12:05 pm - Priya: Hi').sentAt,
        DateTime(2027, 1, 4, 12, 5),
      );
    });

    test('invisible marks at line starts are tolerated', () {
      final result = parse(
        '\ufeff${header}one\n'
        '\u200e[04/01/27, 6:43:00 PM] \u202aRavi\u202c: two',
      );
      expect(result.messages.map((m) => m.sender), ['Priya', 'Ravi']);
      expect(result.messages.map((m) => m.text), ['one', 'two']);
    });

    test('CRLF line ends and a final newline', () {
      final result = parse('${header}Hi\r\nline two\r\n${header}Bye\r\n');
      expect(result.messages.map((m) => m.text), ['Hi\nline two', 'Bye']);
    });
  });

  group('message body', () {
    test('unicode line separators stay inside their message', () {
      final result = parse('${header}one\n${header}two\u2028three\u2029four');
      expect(result.messages.map((m) => m.text), [
        'one',
        'two\u2028three\u2029four',
      ]);
    });

    test('multi-line', () {
      expect(only('${header}Hi\nline two').text, 'Hi\nline two');
    });

    test('blank lines inside a message are kept', () {
      expect(only('${header}Hi\n\nline three').text, 'Hi\n\nline three');
    });

    test('colon in text', () {
      final m = only('${header}Due: Friday');
      expect(m.sender, 'Priya');
      expect(m.text, 'Due: Friday');
    });

    test('system line', () {
      expect(parse('04/01/2027, 6:42 pm - Priya added Ravi').messages, isEmpty);
    });

    test('system line ends the message before it', () {
      final result = parse(
        '${header}one\n'
        '04/01/2027, 6:43 pm - Priya added Ravi\n'
        '${header}two',
      );
      expect(result.messages.map((m) => m.text), ['one', 'two']);
    });

    test('lines before the first header are ignored', () {
      expect(only('stray line\n${header}Hi').text, 'Hi');
    });

    test('media', () {
      expect(parse('$header<Media omitted>').messages, isEmpty);
    });

    test('text that only mentions the media marker is kept', () {
      expect(
        only('$header<Media omitted> due Friday').text,
        '<Media omitted> due Friday',
      );
    });

    test('edited', () {
      final m = only('${header}Due Friday <This message was edited>');
      expect(m.text, 'Due Friday');
      expect(m.edited, isTrue);
    });

    test('edited marker on the last line of a long message', () {
      final m = only('${header}one\ntwo \u200e<This message was edited>');
      expect(m.text, 'one\ntwo');
      expect(m.edited, isTrue);
    });

    test('deleted', () {
      for (final body in [
        'This message was deleted',
        'You deleted this message',
        '\u200eThis message was deleted.',
      ]) {
        final m = only('$header$body');
        expect(m.deleted, isTrue, reason: body);
        expect(m.text, body);
      }
    });

    test('text that only quotes the deleted marker is not deleted', () {
      final m = only('${header}why does it say This message was deleted');
      expect(m.deleted, isFalse);
    });
  });

  group('day order', () {
    test('month first found', () {
      final result = parse(
        '04/01/2027, 18:00 - Priya: early\n'
        '01/13/2027, 18:00 - Priya: later',
      );
      expect(result.dayOrderUnclear, isFalse);
      expect(result.messages.map((m) => m.sentAt), [
        DateTime(2027, 4, 1, 18),
        DateTime(2027, 1, 13, 18),
      ]);
    });

    test('order unclear', () {
      final result = parse('04/01/2027, 18:00 - Priya: Hi');
      expect(result.dayOrderUnclear, isTrue);
      expect(result.messages.single.sentAt, DateTime(2027, 1, 4, 18));
    });

    test('a first number above 12 means day first', () {
      final result = parse(
        '04/01/2027, 18:00 - Priya: a\n'
        '13/01/2027, 18:00 - Priya: b',
      );
      expect(result.dayOrderUnclear, isFalse);
      expect(result.messages.first.sentAt, DateTime(2027, 1, 4, 18));
    });

    test('a system line date settles the order', () {
      final result = parse(
        '01/13/2027, 18:00 - Priya added Ravi\n'
        '04/01/2027, 18:00 - Priya: Hi',
      );
      expect(result.dayOrderUnclear, isFalse);
      expect(result.messages.single.sentAt, DateTime(2027, 4, 1, 18));
    });

    test('conflicting evidence: mostly month first', () {
      final result = parse(
        '01/13/2027, 18:00 - Priya: a\n'
        '02/03/2027, 18:00 - Priya: b\n'
        '25/12/2026, 10:00 - Ravi: x\n'
        '01/14/2027, 18:00 - Priya: c',
      );
      expect(result.dayOrderUnclear, isTrue);
      expect(result.messages.map((m) => m.sentAt), [
        DateTime(2027, 1, 13, 18),
        DateTime(2027, 2, 3, 18),
        DateTime(2027, 1, 14, 18),
      ]);
    });

    test('conflicting evidence: mostly day first', () {
      final result = parse(
        '13/01/2027, 18:00 - Priya: a\n'
        '03/02/2027, 18:00 - Priya: b\n'
        '12/25/2026, 10:00 - Ravi: x\n'
        '14/01/2027, 18:00 - Priya: c',
      );
      expect(result.dayOrderUnclear, isTrue);
      expect(result.messages.map((m) => m.sentAt), [
        DateTime(2027, 1, 13, 18),
        DateTime(2027, 2, 3, 18),
        DateTime(2027, 1, 14, 18),
      ]);
    });

    test('conflicting evidence: a tie reads day first', () {
      final result = parse(
        '13/01/2027, 18:00 - Priya: a\n'
        '01/13/2027, 18:00 - Priya: b',
      );
      expect(result.dayOrderUnclear, isTrue);
      expect(result.messages.single.sentAt, DateTime(2027, 1, 13, 18));
    });

    test('caller decides the order', () {
      final result = parse('04/01/2027, 18:00 - Priya: Hi', dayFirst: false);
      expect(result.dayOrderUnclear, isFalse);
      expect(result.messages.single.sentAt, DateTime(2027, 4, 1, 18));
    });

    test('impossible dates and times are never rolled over', () {
      for (final line in [
        '31/02/2027, 18:00 - x: y',
        '29/02/2027, 18:00 - x: y',
        '45/13/2027, 6:42 pm - x: y',
        '04/01/2027, 24:00 - x: y',
        '04/01/2027, 10:60 - x: y',
        '04/01/2027, 13:00 pm - x: y',
        '[04/01/27, 6:42:61 PM] x: y',
      ]) {
        expect(only('${header}Hi\n$line').text, 'Hi\n$line', reason: line);
        expect(only('$line\n${header}Hi').text, 'Hi', reason: line);
        expect(
          () => parse(line),
          throwsA(isA<ExportFormatException>()),
          reason: line,
        );
      }
    });

    test('an impossible line does not settle the day order', () {
      for (final line in [
        '45/01/2027, 18:00 - x: y',
        '01/45/2027, 18:00 - x: y',
        '13/01/2027, 25:00 - x: y',
        '01/13/2027, 25:00 - x: y',
      ]) {
        final result = parse('04/01/2027, 18:00 - Priya: Hi\n$line');
        expect(result.dayOrderUnclear, isTrue, reason: line);
        expect(
          result.messages.single.sentAt,
          DateTime(2027, 1, 4, 18),
          reason: line,
        );
      }
    });

    test('a date that does not fit the order in use is ordinary text', () {
      const line = '01/13/2027, 18:00 - x: y';
      final result = parse(
        '04/01/2027, 18:00 - Priya: Hi\n$line',
        dayFirst: true,
      );
      expect(result.messages.single.text, 'Hi\n$line');
      expect(
        () => parse(line, dayFirst: true),
        throwsA(isA<ExportFormatException>()),
      );
    });
  });

  test('the error for a bad date holds no chat text', () {
    expect(
      () => parse('31/02/2027, 18:00 - Priya: secret'),
      throwsA(
        isA<ExportFormatException>().having(
          (e) => e.message,
          'message',
          allOf(isNot(contains('Priya')), isNot(contains('secret'))),
        ),
      ),
    );
  });

  test('not an export', () {
    expect(() => parse('hello world'), throwsA(isA<ExportFormatException>()));
  });

  group('message ids', () {
    test('epoch minutes and FNV-1a of group and text', () {
      final m = only('${header}Hi');
      final minutes = m.sentAt.millisecondsSinceEpoch ~/ 60000;
      // FNV-1a 32-bit of the UTF-8 bytes of "g|Hi", computed independently.
      expect(m.id, '$minutes-4f9d9b41');
      expect(messageId('g', m.sentAt, 'Hi'), m.id);
    });

    test('hashes UTF-8 bytes and pads to 8 digits', () {
      final at = DateTime(2027, 1, 4);
      expect(messageId('g', at, 'நாளை'), endsWith('-d4a6fe46'));
      expect(messageId('g', at, 'm204'), endsWith('-01f5dca5'));
    });

    test('identical messages in the same minute get suffixes', () {
      final result = parse(
        '${header}ok\n'
        '04/01/2027, 6:42 pm - Ravi: ok\n'
        '${header}ok\n'
        '04/01/2027, 6:43 pm - Priya: ok',
      );
      final ids = result.messages.map((m) => m.id).toList();
      expect(ids.sublist(1, 3), ['${ids[0]}-1', '${ids[0]}-2']);
      expect(ids[3], isNot(startsWith(ids[0])));
    });

    test('id uses the text without the edited marker', () {
      final m = only('${header}Hi <This message was edited>');
      expect(m.id, messageId('g', m.sentAt, 'Hi'));
    });
  });

  group('readExportText', () {
    test('txt is read as UTF-8', () {
      expect(readExportText(utf8.encode('நாளை'), 'chat.txt'), 'நாளை');
    });

    test('zip', () {
      final bytes = zip({'a.jpg': 'not text', 'chat.txt': 'the chat'});
      expect(readExportText(bytes, 'export.ZIP'), 'the chat');
    });

    test('zip without a txt file', () {
      expect(
        () => readExportText(zip({'a.jpg': 'x'}), 'export.zip'),
        throwsA(isA<ExportFormatException>()),
      );
    });

    test('broken zip', () {
      expect(
        () => readExportText(utf8.encode('garbage'), 'export.zip'),
        throwsA(isA<ExportFormatException>()),
      );
    });
  });

  group('model', () {
    final day = DateTime(2027, 1, 8);

    test('values with the same fields are equal', () {
      expect(only('${header}Hi'), only('${header}Hi'));
      expect(only('${header}Hi').hashCode, only('${header}Hi').hashCode);
      expect(only('${header}Hi'), isNot(only('${header}Ho')));
      expect(
        DueDate(day: day, minuteOfDay: 60),
        DueDate(day: DateTime(2027, 1, 8), minuteOfDay: 60),
      );
      final topic = Topic(
        subject: 'DBMS',
        kind: TaskKind.assignment,
        number: 2,
        unknownSubject: null,
      );
      final same = Topic(
        subject: 'DBMS',
        kind: TaskKind.assignment,
        number: 2,
        unknownSubject: null,
      );
      expect(topic, same);
      expect(topic.hashCode, same.hashCode);
    });

    test('due dates sort by day, then time, no time last in the day', () {
      final morning = DueDate(day: day, minuteOfDay: 540);
      final lastMinute = DueDate(day: day, minuteOfDay: 1439);
      final noTime = DueDate(day: day, minuteOfDay: null);
      final nextDay = DueDate(day: DateTime(2027, 1, 9), minuteOfDay: 0);
      final dates = [nextDay, noTime, morning, lastMinute]..sort();
      expect(dates, [morning, lastMinute, noTime, nextDay]);
    });
  });
}
