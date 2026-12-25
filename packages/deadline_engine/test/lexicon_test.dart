import 'dart:convert';
import 'dart:io';

import 'package:deadline_engine/deadline_engine.dart';
import 'package:test/test.dart';

void main() {
  final source = File('lib/lexicon.json').readAsStringSync();
  final data = jsonDecode(source) as Map<String, dynamic>;
  final lexicon = Lexicon.fromJson(source);
  String norm(String text) => lexicon.normalise(text);

  group('normalise', () {
    test('lower-cases, collapses long runs and replaces variants', () {
      expect(norm('Submitttt by TMRW'), 'submit by tomorrow');
      expect(norm('pannunga'), 'pannunga');
      expect(norm('nalaiku'), 'naalaiku');
    });

    test('maps the listed spellings', () {
      const expected = {
        'tmw': 'tomorrow',
        'tomo': 'tomorrow',
        'naalaiki': 'naalaiku',
        'nalaikku': 'naalaiku',
        'innikku': 'innaiku',
        'inniku': 'innaiku',
        'assgn': 'assignment',
        'assgnmt': 'assignment',
        'asgmt': 'assignment',
        'mathitanga': 'maathitanga',
        'maathitaanga': 'maathitanga',
        'canceled': 'cancelled',
      };
      expected.forEach((from, to) => expect(norm(from), to, reason: from));
    });

    test('keeps punctuation, digits and line breaks', () {
      const text = '9/1 17:00 09-01-2027 1000 1111 !!! ??? ...\n  ok?';
      expect(norm(text), text);
      expect(norm('A2'), 'a2');
    });

    test('drops WhatsApp marks around words but not inside them', () {
      const expected = {
        'Last date is *10th*': 'last date is 10th',
        '*Friday*, _8 Jan_': 'friday, 8 january',
        '*Deadline:* ~9/1~ *_12/1_*.': 'deadline: 9/1 12/1.',
        '*tmrw*': 'tomorrow',
        '_os_record.pdf_': 'os_record.pdf',
      };
      expected.forEach((from, to) => expect(norm(from), to, reason: from));
      for (final text in [
        'os_record.pdf',
        'os_record_.pdf',
        'unit_1 2*3',
        'x.in/_a_/b',
        '* dbms record',
      ]) {
        expect(norm(text), text);
      }
    });

    test('collapses runs of three or more letters only', () {
      expect(norm('soooon'), 'son');
      expect(norm('class'), 'class');
      expect(norm('innaiku naalaiku'), 'innaiku naalaiku');
    });

    test('matches whole words only', () {
      expect(
        norm('tomorrows atomo monitor friend'),
        'tomorrows atomo monitor friend',
      );
      expect(norm('tmrw,tmrw.'), 'tomorrow,tomorrow.');
    });

    test('prefers the longest variant and does not rewrite a result', () {
      final custom = Lexicon.fromJson(
        jsonEncode({
          'variants': {'a': 'x', 'a b': 'c', 'c': 'd'},
          'kinds': <String, String>{},
          'categories': <String, List<String>>{},
        }),
      );
      expect(custom.normalise('a  b, a'), 'c, x');
    });

    test('maps short weekdays', () {
      expect(
        norm('mon tue tues wed weds thu thur thurs fri'),
        'monday tuesday tuesday wednesday wednesday '
        'thursday thursday thursday friday',
      );
    });

    test('maps sat and sun only with a day cue', () {
      expect(norm('i sat there'), 'i sat there');
      expect(norm('the sun is hot'), 'the sun is hot');
      expect(norm('by sat'), 'by saturday');
      expect(norm('on sun'), 'on sunday');
      expect(norm('This Sat'), 'this saturday');
      expect(norm('next sun'), 'next sunday');
      expect(norm('sat ku kudukanum'), 'saturday ku kudukanum');
      expect(norm('sun ku'), 'sunday ku');
      expect(norm('standby sat'), 'standby sat');
      expect(norm('by\nsat'), 'by\nsat');
      expect(norm('sat kulla'), 'saturday kulla');
    });

    test('splits a ku joined to a weekday', () {
      const expected = {
        'fridayku': 'friday ku',
        'frikku': 'friday ku',
        'satku': 'saturday ku',
        'sunku': 'sunday ku',
        'MondayKKU!': 'monday ku!',
        'tuesku': 'tuesday ku',
        'wedku': 'wednesday ku',
        'thurskku': 'thursday ku',
        'saturdayku': 'saturday ku',
      };
      expected.forEach((from, to) => expect(norm(from), to, reason: from));
      for (final text in ['naalaiku', 'innaiku', 'friku2', 'standbysatku']) {
        expect(norm(text), text);
      }
    });

    test('splits a kulla joined to a day', () {
      const expected = {
        'fridaykulla': 'friday kulla',
        'satkulla': 'saturday kulla',
        'naalaikulla': 'naalaiku kulla',
        'nalaikulla': 'naalaiku kulla',
        'nalaikkulla': 'naalaiku kulla',
        'innaikulla': 'innaiku kulla',
        'tmrwkulla': 'tomorrow kulla',
      };
      expected.forEach((from, to) {
        expect(norm(from), to, reason: from);
        expect(norm(to), to, reason: to);
      });
    });

    test('maps a short month before a joined ku', () {
      expect(norm('jan 9kulla'), 'january 9kulla');
      expect(norm('jan 9thku'), 'january 9thku');
    });

    test('keeps a standalone roman iii', () {
      expect(norm('Assignment III.'), 'assignment iii.');
      expect(norm('unit iii\nok'), 'unit iii\nok');
      expect(norm('hiii'), 'hi');
      expect(norm('iiii'), 'i');
    });

    test('keeps a standalone long a as the question marker', () {
      expect(norm('friday aaa?'), 'friday aa?');
      expect(norm('AAAAA'), 'aa');
      expect(norm('daaa aaama'), 'da ama');
      expect(lexicon.has('question', norm('friday aaa?')), isTrue);
    });

    test('maps short months only next to a number', () {
      const expected = {
        '9 mar': '9 march',
        'mar 9': 'march 9',
        '9th mar': '9th march',
        'dec 1st': 'december 1st',
        '9mar': '9march',
        '09-jan-2027': '09-january-2027',
        'feb 2, apr 3, jun 4, jul 5': 'february 2, april 3, june 4, july 5',
        'aug 6 sep 7 sept 8': 'august 6 september 7 september 8',
        '10 oct & 11 nov': '10 october & 11 november',
      };
      expected.forEach((from, to) => expect(norm(from), to, reason: from));
      for (final text in [
        'mar',
        'dec and jan',
        'a2 mar',
        'mar a2',
        '9\nmar',
        '9 market',
      ]) {
        expect(norm(text), text);
      }
    });

    test('is idempotent', () {
      for (final text in [
        'Submitttt by TMRW!!!',
        'Assgn 2 due 9th Mar, sat ku illa by sun',
        'DBMS A2 - Fri\nOS record - 09-Jan-2027 17:00?',
        'nalaikku thalli vechitanga ahhh',
        'May be moved to weds 🙏',
        'frikku satku unit III aaaa?',
      ]) {
        final once = norm(text);
        expect(norm(once), once, reason: text);
      }
    });
  });

  group('has', () {
    bool has(String category, String text) => lexicon.has(category, norm(text));

    test('has every category from the brief', () {
      const samples = {
        'today': 'innaiku',
        'tomorrow': 'naalaiku',
        'dayAfter': 'naalanniku',
        'submit': 'submit pannunga',
        'change': 'preponed',
        'postponed': 'thalli vechutanga',
        'cancel': 'cancel aagiduchu',
        'hearsay': 'solranga',
        'question': 'eppo',
        'noExtension': 'extension illa',
      };
      samples.forEach(
        (category, text) =>
            expect(has(category, text), isTrue, reason: category),
      );
    });

    test('matches whole words and phrases only', () {
      expect(has('hearsay', 'mayor'), isFalse);
      expect(has('submit', 'overdue'), isFalse);
      expect(has('submit', 'last  date is near'), isTrue);
      expect(has('submit', 'last\ndate'), isFalse);
      expect(has('cancel', 'class called off!'), isTrue);
      expect(has('unknown', 'today'), isFalse);
    });

    test('does not treat a bare "may" as hearsay', () {
      expect(has('hearsay', '9 may'), isFalse);
      for (final text in [
        'may be friday',
        'they may',
        'may postpone',
        'may get',
        'may move',
        'may change',
        'may extend',
      ]) {
        expect(has('hearsay', text), isTrue, reason: text);
      }
    });

    test('does not treat a bare "now" as a change', () {
      expect(has('change', 'submit now'), isFalse);
      expect(has('change', 'exam is now friday'), isTrue);
      expect(has('change', 'now on monday'), isTrue);
    });

    test('counts ah and aa only as the final word', () {
      expect(has('question', 'friday ah'), isTrue);
      expect(has('question', 'friday aa??'), isTrue);
      expect(has('question', 'friday ahhh ❤️'), isTrue);
      expect(has('question', 'ah sari friday'), isFalse);
      expect(has('question', 'aa 2'), isFalse);
      expect(has('question', 'is it friday'), isTrue);
    });
  });

  group('kindOf', () {
    test('maps words, plurals and phrases to kinds', () {
      const expected = {
        TaskKind.assignment: ['assignment', 'assignments', 'homework'],
        TaskKind.record: ['record', 'records', 'observation', 'observations'],
        TaskKind.quiz: ['quiz', 'quizzes', 'test', 'tests', 'slip test'],
        TaskKind.exam: [
          'exam',
          'exams',
          'internal',
          'internals',
          'cia',
          'model exam',
          'practical exam',
          'cat',
        ],
        TaskKind.viva: ['viva', 'vivas'],
        TaskKind.practical: ['practical', 'practicals'],
        TaskKind.presentation: ['presentation', 'presentations'],
        TaskKind.retest: ['retest', 'retests'],
        TaskKind.project: ['project', 'projects', 'review', 'reviews'],
        TaskKind.fee: ['fee', 'fees'],
        TaskKind.form: ['form', 'forms', 'registration'],
      };
      expected.forEach((kind, words) {
        for (final word in words) {
          expect(lexicon.kindOf(word), kind, reason: word);
        }
      });
    });

    test('returns null for unknown words', () {
      expect(lexicon.kindOf('lab'), isNull);
      expect(lexicon.kindOf('banana'), isNull);
    });
  });

  group('shipped data', () {
    final variants = (data['variants'] as Map).cast<String, String>();
    final categories = data['categories'] as Map<String, dynamic>;

    test('every canonical word is already normalised', () {
      for (final text in [
        ...variants.values,
        ...(data['kinds'] as Map).keys.cast<String>(),
        for (final list in categories.values) ...(list as List).cast<String>(),
      ]) {
        expect(norm(text), text);
      }
    });

    test('every variant spelling is reachable', () {
      for (final spelling in variants.keys) {
        expect(spelling, spelling.toLowerCase());
        expect(spelling, isNot(matches(RegExp(r'([a-z])\1\1'))));
      }
    });
  });

  group('fromJson', () {
    Matcher throwsFormat(String part) => throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'message',
        contains(part),
      ),
    );

    String withSection(String name, Object? value) =>
        jsonEncode({...data, name: value});

    test('rejects malformed JSON', () {
      expect(() => Lexicon.fromJson('{'), throwsFormat('not valid JSON'));
      expect(() => Lexicon.fromJson('[]'), throwsFormat('object'));
    });

    test('rejects a missing section', () {
      for (final name in ['variants', 'kinds', 'categories']) {
        final json = jsonEncode({...data}..remove(name));
        expect(() => Lexicon.fromJson(json), throwsFormat(name));
      }
    });

    test('rejects wrong types and unknown kinds', () {
      expect(
        () => Lexicon.fromJson(withSection('variants', [])),
        throwsFormat('variants'),
      );
      expect(
        () => Lexicon.fromJson(withSection('variants', {'a': 1})),
        throwsFormat('variants'),
      );
      expect(
        () => Lexicon.fromJson(withSection('categories', {'x': 'y'})),
        throwsFormat('x'),
      );
      expect(
        () => Lexicon.fromJson(
          withSection('categories', {
            'x': [''],
          }),
        ),
        throwsFormat('x'),
      );
      expect(
        () => Lexicon.fromJson(withSection('kinds', {'a': 'chore'})),
        throwsFormat('chore'),
      );
    });
  });
}
