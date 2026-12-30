/// Reads WhatsApp class group exports and finds deadlines.
library;

export 'src/evaluation.dart';
export 'src/export_parser.dart' hide isDeletedPlaceholder;
export 'src/general_reader.dart';
export 'src/general_words.dart' show GeneralKind, generalKindOf;
export 'src/ics_writer.dart';
export 'src/learner.dart';
export 'src/lexicon.dart';
export 'src/mail_sorter.dart';
export 'src/merge.dart';
export 'src/model.dart';
export 'src/replay.dart';
export 'src/day_words.dart';
export 'src/summary.dart' show MailSummary, sentenceKey, sentencesOf;
