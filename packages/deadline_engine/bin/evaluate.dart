/// Counts how right the engine is about one chat export, against hand labels.
///
/// Prints counts only: exports hold other people's private messages.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:deadline_engine/deadline_engine.dart';

const _usage =
    'Usage: dart run bin/evaluate.dart <export.txt|export.zip> <labels.json> '
    '[--day-first|--month-first]';

Future<void> main(List<String> args) async {
  exitCode = await _run(args);
}

/// The exit code: 0, 1 when a date is later than labelled, 2 when nothing
/// could be counted.
Future<int> _run(List<String> args) async {
  final paths = <String>[];
  final orders = <bool>{};
  for (final arg in args) {
    if (arg == '--day-first') {
      orders.add(true);
    } else if (arg == '--month-first') {
      orders.add(false);
    } else if (arg.startsWith('--')) {
      return _stop(_usage);
    } else {
      paths.add(arg);
    }
  }
  if (paths.length != 2 || orders.length > 1) return _stop(_usage);
  final [exportPath, labelsPath] = paths;

  // Found through the package, so that the current folder does not matter.
  final lexiconUri = await Isolate.resolvePackageUri(
    Uri.parse('package:deadline_engine/lexicon.json'),
  );

  var reading = labelsPath;
  try {
    final labels = parseLabels(File(labelsPath).readAsStringSync());
    reading = exportPath;
    final export = parseExport(
      readExportText(File(exportPath).readAsBytesSync(), exportPath),
      groupId: 'export',
      dayFirst: orders.singleOrNull,
    );
    if (export.dayOrderUnclear) {
      return _stop(
        'The export does not show whether the day or the month comes first, '
        'so run it again with --day-first or --month-first.',
      );
    }
    reading = 'lexicon.json';
    final lexicon = Lexicon.fromJson(
      File.fromUri(lexiconUri!).readAsStringSync(),
    );
    final score = evaluate(
      replay(
        messages: mergeMessages(const [], export.messages),
        edits: const [],
        subjects: labels.subjects,
        lexicon: lexicon,
      ),
      labels.deadlines,
    );
    stdout.writeln(score);
    return score.wrongLaterDates == 0 ? 0 : 1;
  } on FileSystemException {
    return _stop('Could not read $reading.');
  } on ExportFormatException catch (e) {
    return _stop(e.message);
  } on FormatException catch (e) {
    return _stop('Could not read $reading: ${e.message}.');
  }
}

int _stop(String sentence) {
  stderr.writeln(sentence);
  return 2;
}
