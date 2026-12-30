/// Finds what matters beside class work: fees, forms, interviews, events,
/// bills, days off and news, in chats and in mails.
library;

import 'announcement.dart';
import 'date_reader.dart';
import 'general_words.dart';
import 'learner.dart';
import 'lexicon.dart';
import 'mail_sorter.dart';
import 'model.dart';
import 'replay.dart';
import 'summary.dart';

final _lineOrSentence = RegExp(r'\n+|(?<=[.!?])\s+(?=[^\d\s])');
final _abbreviation = RegExp(
  r'(?:\b(?:rs|no|mr|mrs|ms|dr|prof|st|vs|a\.m|p\.m)|\b\p{L})\.$',
  unicode: true,
  caseSensitive: false,
);
final _word = RegExp(r"[\p{L}\p{N}&'’.+-]+", unicode: true);
final _reply = RegExp(
  r'^(?:\s*(?:re|fw|fwd|reminder|gentle reminder|final reminder|urgent|'
  r'important|updated?|updated invitation|invitation|notice)\s*[:\-]\s*'
  r'|\s*\[[^\]]*\]\s*)+',
  caseSensitive: false,
);
final _by = words(
  r'by|before|till|until|due|due on|due date|last date|closes?|'
  r'closing|ends?|expires?|deadline',
);
const _dayName =
    r'(?:mon|tues?|wed(?:nes)?|thu(?:rs?)?|fri|sat(?:ur)?|sun)(?:day)?';
const _monthName =
    r'(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
    r'aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';

/// The words of a date and of the time beside it, with what links them.
final _dateText = words(
  r'(?:(?:on|by|before|from|at|till|until|this|next|coming)\s+)*'
  '(?:today|tomorrow|tmrw?|tonight|$_dayName|'
  '\\d{1,2}(?:st|nd|rd|th)?\\s+$_monthName(?:\\s+\\d{4})?|'
  '$_monthName\\s+\\d{1,2}(?:st|nd|rd|th)?(?:,?\\s+\\d{4})?|'
  r'\d{1,2}[/.-]\d{1,2}(?:[/.-]\d{2,4})?|'
  r'\d{1,2}(?:[:.]\d{2})?\s*(?:am|pm|a\.m\.?|p\.m\.?))',
);

typedef _Day = ({DueDate due, bool isLast, bool isNew});

/// Goes on about what an earlier sentence named.
final _itIs = words(r'(?:it|this|which|that) (?:is|will be|takes place)');

/// Stands before the new date of what was moved.
final _to = RegExp(
  r'(?:\bto|\btill|\buntil|\bnow(?: on)?|\bnew date(?: is)?)[\s:]+'
  r'(?:the\s+)?(?:[a-z]+day,?\s+)?$',
);

/// "from 20 Jan to 26 Jan" is one thing that begins on the first day.
final _range = RegExp(
  r'\bfrom\b.*(?:\bto\b|\btill\b|\buntil\b|-)',
  caseSensitive: false,
);

final _early = RegExp(r'(?<![\d:.])(0[1-9]):([0-5]\d)(?!\d| ?(?:am|pm)\b)');

/// Money asked for without a word such as "fee".
final _payFor = RegExp(
  r'^\W*(?:please |kindly |everyone )?pay (?:rs\.? ?|inr ?|₹ ?)?\d+',
  caseSensitive: false,
);

final _asOtherDay = RegExp(r'time ?table|day order', caseSensitive: false);

/// Links that lead nowhere once the date is gone.
final _loose = RegExp(
  r'(?:[\s,;:-]+(?:to|from|at|on|by|for|before|and|in|till|until|is|are|due|'
  r'last date|last day|on or before|or|sharp|da|di|pa|machi|guys))+$',
  caseSensitive: false,
);

/// A clock time that stands apart from its day.
final _clock = RegExp(
  r'(?<![\d:.])(1[0-2]|0?[1-9])(?:[:.]([0-5]\d))? ?(am|pm)\b',
);

class _Item {
  final ChatMessage message;
  final GeneralKind? kind;
  final String title;
  final DueDate? due;

  /// Every day it could be about, in order. All of them are reminded for.
  final List<DueDate> days;

  /// Told as it is, not named after a kind of thing.
  final bool isNews;
  final bool isUnclear, isMoved, isCancelled;

  /// Whether the class reader asks about this message. It then counts only
  /// for something that is known already, and the question goes.
  bool isAsked = false;

  _Item(
    this.message, {
    required this.kind,
    required this.title,
    required this.due,
    this.days = const [],
    this.isNews = false,
    this.isUnclear = false,
    this.isMoved = false,
    this.isCancelled = false,
  });
}

class _Known {
  final GeneralKind? kind;
  Deadline deadline;

  _Known(this.kind, this.deadline);
}

/// Everything in [messages]: class work as [replay] finds it, and beside it
/// what is of general use. Mails are read only for the latter.
ReplayResult replayAll({
  required List<ChatMessage> messages,
  required List<StudentEdit> edits,
  required List<Subject> subjects,
  required Lexicon lexicon,
  Map<String, SenderRule> senders = const {},
  Learned learned = Learned.nothing,
}) {
  final (mails, chats) = (<ChatMessage>[], <ChatMessage>[]);
  for (final m in messages) {
    (isMailGroup(m.groupId) ? mails : chats).add(m);
  }
  final work = replay(
    messages: chats,
    edits: edits,
    subjects: subjects,
    lexicon: lexicon,
  );
  final reader = _GeneralReader(lexicon, edits, senders, learned);
  mails.forEach(reader.addMail);
  final titled = reader.addChats(chats, work);
  return _renamed(reader.result(titled, work.questions), edits);
}

/// [result] with the names that the student gave.
ReplayResult _renamed(ReplayResult result, List<StudentEdit> edits) {
  final names = <String, String>{
    for (final e
        in edits.whereType<Rename>().toList()
          ..sort((a, b) => a.madeAt.compareTo(b.madeAt)))
      e.id: e.title,
  };
  if (names.isEmpty) return result;
  final known = {for (final d in result.deadlines) d.id};
  // An older message can have given a deadline another id.
  final moved = {
    for (final MapEntry(key: id, value: name) in names.entries)
      if (!known.contains(id) && id.contains('#'))
        id.substring(0, id.lastIndexOf('#')): name,
  };
  List<Finding> found(List<Finding> all) => [
    for (final f in all)
      if (names[f.id] case final name?) f.named(name) else f,
  ];
  return ReplayResult(
    deadlines: [
      for (final d in result.deadlines)
        if (names[d.id] ??
                d.messageIds.map((m) => moved[m]).nonNulls.firstOrNull
            case final name?)
          d.copyWith(title: name)
        else
          d,
    ],
    questions: result.questions,
    notices: found(result.notices),
    unsure: found(result.unsure),
    leftOut: found(result.leftOut),
  );
}

/// Sorts mails as they come in, before anything of them is stored.
class MailSorter {
  final _GeneralReader _reader;

  MailSorter(Lexicon lexicon)
    : _reader = _GeneralReader(lexicon, [], {}, Learned.nothing);

  Set<String> _usual(ChatMessage mail, Iterable<ChatMessage> others) {
    final counts = <String, int>{};
    for (final o in others) {
      // The same mail, shown again with more or less of its text.
      if (o.text.startsWith(mail.text) || mail.text.startsWith(o.text)) {
        continue;
      }
      for (final key in sentenceKeys(o.text)) {
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    return {
      for (final MapEntry(:key, :value) in counts.entries)
        if (value > 1) key,
    };
  }

  /// What [mail] wants, in a line or two. What at least two of the [others] of
  /// its sender say too is what the sender always says.
  MailSummary summary(
    ChatMessage mail, {
    Iterable<ChatMessage> others = const [],
    Iterable<PickSummary> picks = const [],
  }) => summarise(
    mail.text,
    usual: _usual(mail, others),
    picks: [
      for (final p in picks)
        if (p.sender == mail.sender) p,
    ],
    own: ([
      for (final p in picks)
        if (p.messageId == mail.id) p,
    ]..sort((a, b) => a.madeAt.compareTo(b.madeAt))).lastOrNull,
    daysIn: (s) => [for (final d in _reader._days(s, mail.sentAt)) d.due],
  );

  MailSort sort(
    ChatMessage mail, {
    SenderRule? rule,
    Learned learned = Learned.nothing,
  }) {
    final sort = sortMail(
      mail.text,
      hasDate: _reader
          ._sentences(mail.text)
          .any((s) => _reader._days(s, mail.sentAt).isNotEmpty),
      rule: rule,
    );
    return rule == null ? learned.sortMail(mail, sort) : sort;
  }
}

class _GeneralReader {
  final Lexicon lexicon;
  final DateReader dates;
  final Map<String, SenderRule> senders;
  final Learned learned;
  final Map<String, List<StudentEdit>> _edits = {};
  final _undone = <(String, String)>{};
  final _seen = <(String, String)>{};
  final _known = <String, List<_Known>>{};
  final _notices = <Finding>[], _unsure = <Finding>[], _leftOut = <Finding>[];
  final _items = <_Item>[];
  final _answered = <(String, DateTime?)>{};

  _GeneralReader(
    this.lexicon,
    List<StudentEdit> edits,
    this.senders,
    this.learned,
  ) : dates = DateReader(lexicon) {
    for (final edit in edits) {
      final id = switch (edit) {
        Tick(:final deadlineId) ||
        SetDate(:final deadlineId) ||
        Dismiss(:final deadlineId) => deadlineId,
        AnswerDeadline(:final questionId) => questionId,
        _ => null,
      };
      if (id != null) (_edits[id] ??= []).add(edit);
      if (edit is UndoChange) _undone.add((edit.deadlineId, edit.messageId));
    }
    for (final list in _edits.values) {
      list.sort((a, b) => a.madeAt.compareTo(b.madeAt));
    }
  }

  String _idOf(ChatMessage m, [int n = 0]) =>
      n == 0 ? 'general:${m.id}' : 'general:${m.id}:$n';

  List<String> _sentences(String text) {
    final all = <String>[];
    for (final part in text.split(_lineOrSentence)) {
      if (part.trim().isEmpty) continue;
      if (all.isNotEmpty && _abbreviation.hasMatch(all.last)) {
        all.last = '${all.last} ${part.trim()}';
      } else {
        all.add(part.trim());
      }
    }
    return all;
  }

  /// The days named in [text] that were not over when it was sent.
  List<_Day> _days(String text, DateTime sentAt) {
    final plain = lexicon
        .normalise(text)
        .replaceAll(RegExp(r'\btonight\b'), 'today');
    final clocks = {
      for (final c in _clock.allMatches(plain))
        int.parse(c[1]!) % 12 * 60 +
            int.parse(c[2] ?? '0') +
            (c[3] == 'pm' ? 720 : 0),
    };
    final clock = clocks.length == 1 ? clocks.single : null;
    // "06:10" is written like that in the morning only.
    final early = _early.allMatches(plain).toList();
    final morning = early.length == 1
        ? int.parse(early[0][1]!) * 60 + int.parse(early[0][2]!)
        : null;
    return [
      for (final d in dates.read(plain, sentAt))
        if (!d.due.day.isBefore(
          DateTime(sentAt.year, sentAt.month, sentAt.day),
        ))
          (
            due: DueDate(
              day: d.due.day,
              minuteOfDay:
                  morning != null &&
                      (d.due.minuteOfDay == null ||
                          d.due.minuteOfDay! % 720 == morning % 720)
                  ? morning
                  : d.due.minuteOfDay ?? clock,
            ),
            isLast: _by.hasMatch(_before(plain, d.start)),
            isNew: _to.hasMatch(_before(plain, d.start)),
          ),
    ];
  }

  String _before(String text, int at) =>
      text.substring(at < 24 ? 0 : at - 24, at);

  /// The date that [sentence] moves something to: "from 5 Jan to 8 Jan".
  DueDate? _newDay(String sentence, List<_Day> days) {
    if (days.isEmpty || !movedWords.hasMatch(sentence)) return null;
    return (days.where((d) => d.isNew).firstOrNull ?? days.last).due;
  }

  /// Whether [sentence] says that something is off. "Pay by Friday, otherwise
  /// it will be cancelled" only warns.
  bool _cancels(String sentence, String text) =>
      cancelWords.hasMatch(sentence) &&
      !warningWords.hasMatch(sentence) &&
      !(mayBeCancelled.hasMatch(sentence) && askWords.hasMatch(text));

  GeneralKind? _kindIn(String text) => kindWords.entries
      .where((e) => e.value.hasMatch(text))
      .map((e) => e.key)
      .firstOrNull;

  // Mails.

  void addMail(ChatMessage mail) {
    if (mail.deleted || !_seen.add((mail.groupId, mail.id))) return;
    final (:subject, :preview) = mailParts(mail.text);
    final sentences = _sentences('$subject\n$preview');
    final days = [
      for (final s in sentences)
        for (final d in _days(s, mail.sentAt))
          (
            due: d.due,
            isLast: d.isLast,
            isNew: d.isNew,
            counts:
                _kindIn(s) != null ||
                actionWords.hasMatch(s) ||
                askWords.hasMatch(s) ||
                _itIs.hasMatch(s),
          ),
    ];
    final id = _idOf(mail);
    final rule = senders[mail.sender];
    // The student's own choice, then the rule for the sender, then what was
    // learned, then the words.
    var sort = _isPicked(id)
        ? MailSort.important
        : sortMail(mail.text, hasDate: days.isNotEmpty, rule: rule);
    if (!_isPicked(id) && rule == null) sort = learned.sortMail(mail, sort);
    final title = _mailTitle(subject, sentences);
    if (sort == MailSort.promotion) {
      if (rule == null && !_isDismissed(id)) {
        _leftOut.add(_finding(mail, id, title));
      }
      return;
    }
    if (sort == MailSort.unsure) {
      if (!_isDismissed(id)) _keep(_unsure, _finding(mail, id, title));
      return;
    }
    // The day to act by comes before others, such as when an exam begins.
    var counted = days.where((d) => d.counts).toList();
    if (counted.isEmpty) counted = days;
    counted.sort((a, b) => a.due.compareTo(b.due));
    final moved = [
      for (final s in sentences) ?_newDay(s, _days(s, mail.sentAt)),
    ].firstOrNull;
    final all = [for (final d in counted) d.due];
    _items.add(
      _Item(
        mail,
        kind: _kindIn(mail.text),
        title: title,
        due:
            moved ??
            counted.where((d) => d.isLast).firstOrNull?.due ??
            all.firstOrNull,
        days: moved == null ? all : [moved],
        isUnclear: moved == null && {for (final d in all) d.day}.length > 1,
        isMoved: movedWords.hasMatch(mail.text),
        isCancelled: sentences.any((s) => _cancels(s, mail.text)),
      ),
    );
  }

  String _mailTitle(String subject, List<String> sentences) {
    var title = subject.replaceFirst(_reply, '').trim();
    if (title.isEmpty) title = subject.trim();
    if (title.isEmpty) title = sentences.firstOrNull ?? 'Mail without subject';
    return _short(title);
  }

  // Chats.

  /// Reads what [work] did not, and gives its deadlines better names, such as
  /// "Exam fee" for "fee".
  List<Deadline> addChats(List<ChatMessage> chats, ReplayResult work) {
    final taken = <(String, String), List<Deadline>>{};
    for (final d in work.deadlines) {
      for (final id in d.messageIds) {
        (taken[(d.groupId, id)] ??= []).add(d);
      }
    }
    final asked = {
      for (final q in work.questions) (q.messageId, q.proposed?.day),
    };
    final names = <Deadline, String>{};
    for (final m in chats) {
      if (m.deleted || !_seen.add((m.groupId, m.id))) continue;
      final held = taken[(m.groupId, m.id)] ?? const [];
      for (final item in _read(m)) {
        final same = held.where((d) => d.due.day == item.due?.day);
        if (same.isEmpty) {
          _items.add(item..isAsked = asked.contains((m.id, item.due?.day)));
          continue;
        }
        for (final d in same) {
          final Topic(:subject, :unknownSubject, :kind) = d.topic;
          final isNamed =
              unknownSubject == null ||
              item.title.toLowerCase().contains(unknownSubject.toLowerCase());
          if (subject == null &&
              isNamed &&
              (item.isNews ||
                  const {
                    null,
                    TaskKind.fee,
                    TaskKind.form,
                    TaskKind.other,
                  }.contains(kind))) {
            names[d] ??= item.title;
          }
        }
      }
    }
    return [
      for (final d in work.deadlines)
        names.containsKey(d) ? d.copyWith(title: names[d]) : d,
    ];
  }

  Iterable<_Item> _read(ChatMessage m) sync* {
    for (final sentence in _sentences(m.text)) {
      final plain = lexicon.normalise(sentence);
      if (sentence.length > 300 ||
          sentence.contains('?') ||
          asking.hasMatch(sentence) ||
          notNews.hasMatch(plain) ||
          advertWords.hasMatch(sentence) ||
          lexicon.has('question', plain) ||
          lexicon.has('hearsay', plain)) {
        continue;
      }
      final days = _days(sentence, m.sentAt);
      final moved = _newDay(sentence, days);
      // The day to act by counts, and the day of the event is reminded for.
      final last = days.where((d) => d.isLast).firstOrNull;
      final day = moved ?? (last ?? days.firstOrNull)?.due;
      final isRange = last == null && _range.hasMatch(sentence);
      final all = moved != null || isRange
          ? [?day]
          : ([for (final d in days) d.due]..sort((a, b) => a.compareTo(b)));
      final kind = _kindIn(sentence);
      _Item news() => _Item(
        m,
        kind: null,
        title: _withoutDate(sentence),
        due: day,
        days: dayOff.hasMatch(plain) ? all : [?day],
        isNews: true,
      );
      if (dayOff.hasMatch(plain) && day != null ||
          chatNews.hasMatch(sentence)) {
        yield news();
        continue;
      }
      if (day != null && _payFor.hasMatch(sentence)) {
        yield _Item(
          m,
          kind: GeneralKind.payment,
          title: _withoutDate(sentence),
          due: day,
          days: all,
        );
        continue;
      }
      if (kind == null || kind == GeneralKind.study) {
        if (day != null && datedNews.hasMatch(sentence)) yield news();
        continue;
      }
      final isMoved = movedWords.hasMatch(sentence);
      final isCancelled = _cancels(sentence, m.text);
      if (day == null && !isMoved && !isCancelled) continue;
      final isTold = actionWords.hasMatch(sentence);
      if (kind == GeneralKind.travel && !isTold) continue;
      yield _Item(
        m,
        kind: kind,
        title: _name(sentence, kind),
        due: day,
        days: all,
        isUnclear: last == null && {for (final d in all) d.day}.length > 1,
        isMoved: isMoved,
        isCancelled: isCancelled,
      );
    }
  }

  /// "TCS interview" or "Workshop on robotics".
  String _name(String sentence, GeneralKind kind) {
    final text = sentence.replaceAll(_dateText, ' | ');
    final found = kindWords[kind]!.firstMatch(text);
    if (found == null) return _withoutDate(sentence);
    bool fits(String w) =>
        !notName.hasMatch(w) && !RegExp(r'^[\d.]+$').hasMatch(w);
    final before = <String>[];
    var gapEnd = found.start;
    for (final w
        in _word.allMatches(text.substring(0, found.start)).toList().reversed) {
      final gap = text.substring(w.end, gapEnd);
      if (gap.trim().isNotEmpty || !fits(w[0]!) || before.length == 3) break;
      before.insert(0, w[0]!);
      gapEnd = w.start;
    }
    final about = RegExp(
      r'^\s+(?:on|for|with|about|at|by|to)\s+((?:[\p{L}&-]+\s*){1,4})',
      unicode: true,
    ).firstMatch(text.substring(found.end));
    final after = <String>[];
    for (final w in _word.allMatches(about?[1] ?? '')) {
      if (!fits(w[0]!) || actionWords.hasMatch(w[0]!)) break;
      after.add(w[0]!);
    }
    final link = about == null || after.isEmpty
        ? ''
        : ' ${_word.firstMatch(about[0]!)![0]} ${after.join(' ')}';
    final name = found[0]!.trim().replaceFirst(
      RegExp(r'^(?:your|the|all|my|this|an?) ', caseSensitive: false),
      '',
    );
    return _short([...before, name].join(' ') + link);
  }

  String _withoutDate(String sentence) {
    // "Tomorrow is a working day, follow Monday timetable" needs its Monday.
    final undated = _asOtherDay.hasMatch(sentence)
        ? sentence.replaceFirst(_dateText, ' ')
        : sentence.replaceAll(_dateText, ' ');
    final cut = undated
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s,.:;!-]+|[\s,.:;!-]+$'), '')
        .replaceFirst(_loose, '')
        .replaceFirst(
          RegExp(r'^(?:is|are|will be)\s+(?:an?\s+)?', caseSensitive: false),
          '',
        );
    return _short(cut.isEmpty ? sentence.trim() : cut);
  }

  // Both.

  String _short(String title) {
    final line = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.length <= 80) return line;
    final cut = line.lastIndexOf(' ', 78);
    return '${line.substring(0, cut < 40 ? 78 : cut)}…';
  }

  Finding _finding(ChatMessage m, String id, String title) {
    _texts[id] = m.text;
    return Finding(
      id: id,
      groupId: m.groupId,
      messageId: m.id,
      title: title,
      sender: m.sender,
      at: m.sentAt,
      ticked:
          (_edits[id] ?? const []).whereType<Tick>().lastOrNull?.ticked ??
          false,
    );
  }

  /// The text each finding comes from.
  final _texts = <String, String>{};

  bool _isRepeat(String a, String b) {
    String plain(String id) =>
        (_texts[id] ?? '').replaceAll(RegExp(r'[\s.\u2026]+$'), '');
    final (one, two) = (plain(a), plain(b));
    return one.startsWith(two) || two.startsWith(one);
  }

  /// A mail shown again, now with more of its text, counts once.
  void _keep(List<Finding> list, Finding found) {
    if (isMailGroup(found.groupId)) {
      list.removeWhere(
        (f) =>
            f.groupId == found.groupId &&
            f.sender == found.sender &&
            f.title == found.title &&
            f.ticked == found.ticked &&
            _isRepeat(f.id, found.id) &&
            found.at.difference(f.at).abs() < const Duration(days: 1),
      );
    }
    list.add(found);
  }

  /// The student said that it matters.
  bool _isPicked(String id) =>
      (_edits[id] ?? const []).any((e) => e is AnswerDeadline && e.isNew);

  bool _isDismissed(String id) =>
      (_edits[id] ?? const []).any((e) => e is Dismiss);

  /// What the thing is called. "Assignment 1" is not "Assignment 2".
  Set<String> _names(String title) => {
    for (final w in _word.allMatches(
      title.toLowerCase().replaceAll(_reply, '').replaceAll(_dateText, ' '),
    ))
      if (!notName.hasMatch(w[0]!) &&
          !movedWords.hasMatch(w[0]!) &&
          !cancelWords.hasMatch(w[0]!))
        w[0]!.replaceAll(RegExp(r'[.]+$|s$'), ''),
  };

  /// Whether [d] can still be what [item] is about. The bill of the next month
  /// is not the one that was paid, and another date is another thing unless
  /// the message says that it was moved.
  bool _isOpenFor(Deadline d, _Item item) {
    final at = item.message.sentAt;
    final due = item.due;
    final isChange = item.isMoved || item.isCancelled;
    if (due != null && !isChange && due.day != d.due.day) return false;
    final daysOver = DateTime(
      at.year,
      at.month,
      at.day,
    ).difference(d.due.day).inHours;
    if (daysOver > (isChange ? 48 : 0) + 2) return false;
    final isClosed = (_edits[d.id] ?? const <StudentEdit>[])
        .where((e) => e.madeAt.isBefore(at))
        .fold(
          false,
          (closed, e) => switch (e) {
            Tick(:final ticked) => ticked,
            Dismiss() => true,
            _ => closed,
          },
        );
    return !isClosed || due == null || due.day == d.due.day;
  }

  /// The open item that [item] tells more about.
  _Known? _match(_Item item) {
    final said = _names(item.title);
    final isMail = isMailGroup(item.message.groupId);
    final open = [
      for (final k in _known[item.message.groupId] ?? const <_Known>[])
        if (k.kind == item.kind &&
            _isOpenFor(k.deadline, item) &&
            (!isMail || k.deadline.history.first.sender == item.message.sender))
          k,
    ];
    final same = [
      for (final k in open)
        if (_isSame(said, _names(k.deadline.title), isMail)) k,
    ];
    if (same.isNotEmpty) return same.last;
    // "Your interview is rescheduled" beside the only one there is.
    final isChange = item.isMoved || item.isCancelled;
    if (!isChange || item.kind == null || open.length != 1) return null;
    return isMail || said.length <= 1 ? open.single : null;
  }

  bool _isSame(Set<String> a, Set<String> b, bool isMail) {
    if (a.isEmpty || b.isEmpty) return false;
    if (isMail) return a.length == b.length && a.containsAll(b);
    return a.containsAll(b) || b.containsAll(a);
  }

  void _apply(_Item item, int n) {
    final m = item.message;
    final known = _match(item);
    final id = _idOf(m, n);
    if (item.isAsked) {
      // Which fee or form it is only the student knows. An interview or a
      // workshop is no class work, so it is new.
      final isNew = switch (item.kind) {
        GeneralKind.interview ||
        GeneralKind.event ||
        GeneralKind.appointment ||
        GeneralKind.travel => true,
        _ => false,
      };
      if (known == null && !isNew) return;
      _answered.add((m.id, item.due?.day));
    }
    if (known == null &&
        !isMailGroup(m.groupId) &&
        !_isPicked(id) &&
        (_edits[id] ?? const []).isEmpty &&
        learned.isUnwanted(m)) {
      _leftOut.add(_finding(m, id, item.title));
      return;
    }
    if (known == null) {
      final due = item.due;
      if (due == null) {
        if (!_isDismissed(id)) _keep(_notices, _finding(m, id, item.title));
        return;
      }
      (_known[m.groupId] ??= []).add(
        _Known(
          item.kind,
          Deadline(
            id: id,
            groupId: m.groupId,
            topic: const Topic(
              subject: null,
              kind: TaskKind.other,
              number: null,
              unknownSubject: null,
            ),
            title: item.title,
            due: due,
            status: item.isCancelled
                ? DeadlineStatus.cancelled
                : DeadlineStatus.open,
            ticked: false,
            flags: {if (item.isUnclear) DeadlineFlag.checkDate},
            reminderDates: item.days.isEmpty ? [due] : item.days,
            history: [
              HistoryEntry(
                messageId: m.id,
                sender: m.sender,
                at: m.sentAt,
                from: null,
                to: due,
                reasons: const [],
              ),
            ],
            messageIds: {m.id},
            revision: 0,
          ),
        ),
      );
      return;
    }
    final d = known.deadline;
    if (_undone.contains((d.id, m.id))) return;
    final to = item.isCancelled
        ? null
        : item.due == null
        ? d.due
        : keepingTime(item.due!, d.due);
    final isChange = to != d.due || d.status == DeadlineStatus.cancelled;
    known.deadline = d.copyWith(
      due: to ?? d.due,
      status: to == null ? DeadlineStatus.cancelled : DeadlineStatus.open,
      flags: {
        if (item.isMoved && item.due == null) DeadlineFlag.postponedNoDate,
        if (item.isUnclear) DeadlineFlag.checkDate,
      },
      reminderDates: item.days.isEmpty || to == null
          ? [to ?? d.due]
          : item.days,
      history: [
        ...d.history,
        HistoryEntry(
          messageId: m.id,
          sender: m.sender,
          at: m.sentAt,
          from: d.due,
          to: to,
          reasons: [isMailGroup(m.groupId) ? 'same sender' : 'same name'],
        ),
      ],
      messageIds: {...d.messageIds, m.id},
      revision: isChange ? d.revision + 1 : d.revision,
    );
  }

  Deadline _edited(Deadline d) {
    var out = d;
    for (final edit in _edits[d.id] ?? const <StudentEdit>[]) {
      out = switch (edit) {
        Tick(:final ticked) => out.copyWith(ticked: ticked),
        Dismiss() => out.copyWith(status: DeadlineStatus.dismissed),
        // A message that came later knows better.
        SetDate(:final due, :final madeAt)
            when !d.history.any(
              (h) => h.from != null && h.from != h.to && h.at.isAfter(madeAt),
            ) =>
          out.copyWith(
            due: due,
            status: DeadlineStatus.open,
            flags: const {},
            reminderDates: [due],
            history: [
              ...out.history,
              HistoryEntry(
                messageId: '',
                sender: '',
                at: madeAt,
                from: out.due,
                to: due,
                reasons: const [],
              ),
            ],
          ),
        _ => out,
      };
    }
    return identical(out, d) ? d : out.copyWith(revision: d.revision + 1);
  }

  ReplayResult result(List<Deadline> work, List<Question> questions) {
    final order = _items.indexed.toList()
      ..sort((a, b) {
        final byTime = a.$2.message.sentAt.compareTo(b.$2.message.sentAt);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    final counts = <(String, String), int>{};
    for (final (_, item) in order) {
      final key = (item.message.groupId, item.message.id);
      final n = counts[key] ?? 0;
      counts[key] = n + 1;
      _apply(item, n);
    }
    int byTime(Finding a, Finding b) => a.at.compareTo(b.at);
    return ReplayResult(
      deadlines:
          [
            ...work,
            for (final list in _known.values)
              for (final k in list) _edited(k.deadline),
          ]..sort((a, b) {
            final byDue = a.due.compareTo(b.due);
            return byDue != 0 ? byDue : a.id.compareTo(b.id);
          }),
      questions: [
        for (final q in questions)
          if (!_answered.contains((q.messageId, q.proposed?.day))) q,
      ],
      notices: _notices..sort(byTime),
      unsure: _unsure..sort(byTime),
      leftOut: _leftOut..sort(byTime),
    );
  }
}
