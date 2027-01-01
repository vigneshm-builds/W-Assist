/// Learns from what the student did with earlier messages.
///
/// Nothing is stored here: the lessons are worked out again from the messages
/// and the edits, so an edit that is taken back is forgotten by itself.
library;

import 'everyday_words.dart';
import 'general_words.dart';
import 'mail_sorter.dart';
import 'model.dart';
import 'tanglish.dart';
import 'word_model.dart';

/// One decision of the student about one message.
class Lesson {
  /// Who sent the mail, or the group when it was said in a chat.
  final String sender;

  /// The subject of the mail, or what was said.
  final String title;
  final bool isWanted;
  final DateTime at;

  /// Whether it was a mail, not something said in a chat.
  final bool isMail;

  /// Whether the student said that it matters, not only that it is done.
  final bool isPicked;

  const Lesson({
    required this.sender,
    required this.title,
    required this.isWanted,
    required this.at,
    this.isMail = true,
    this.isPicked = false,
  });
}

/// A [name] is what chats are about, such as a company or "treat".
enum RuleKind { sender, similar, word, name }

/// What the lessons add up to, for the student to read and to forget.
class LearnedRule {
  final RuleKind kind;
  final String sender;

  /// A title it was learned from, or the word.
  final String example;
  final bool isWanted;

  /// Tells it from the others when it is forgotten.
  final String key;

  const LearnedRule({
    required this.kind,
    required this.sender,
    required this.example,
    required this.isWanted,
    required this.key,
  });
}

String _senderOf(ChatMessage m) =>
    isMailGroup(m.groupId) ? m.sender : m.groupId;

String _titleOf(ChatMessage m) =>
    isMailGroup(m.groupId) ? mailParts(m.text).subject : m.text;

/// The last decision about each of [messages] that general reading listed.
List<Lesson> lessonsFrom(List<ChatMessage> messages, List<StudentEdit> edits) {
  const start = 'general:';
  final byId = {for (final m in messages) m.id: m};
  final lessons = <String, Lesson>{};
  for (final e in [...edits]..sort((a, b) => a.madeAt.compareTo(b.madeAt))) {
    final (id, isWanted) = switch (e) {
      Tick(:final deadlineId, :final ticked) => (
        deadlineId,
        ticked ? true : null,
      ),
      Dismiss(:final deadlineId) => (deadlineId, false),
      AnswerDeadline(:final questionId, isNew: true) => (questionId, true),
      _ => (null, null),
    };
    if (id == null || !id.startsWith(start)) continue;
    // A message that says several things has them numbered.
    var messageId = id.substring(start.length);
    if (!byId.containsKey(messageId)) {
      messageId = messageId.replaceFirst(RegExp(r':\d+$'), '');
    }
    final m = byId[messageId];
    if (m == null) continue;
    lessons.remove(messageId);
    if (isWanted == null) continue;
    lessons[messageId] = Lesson(
      sender: _senderOf(m),
      title: _titleOf(m),
      isWanted: isWanted,
      at: e.madeAt,
      isMail: isMailGroup(m.groupId),
      isPicked: e is AnswerDeadline,
    );
  }
  return lessons.values.toList();
}

final _word = RegExp(r'\p{L}{3,}', unicode: true);

/// Words that say nothing about what a mail is about.
final _empty = words(
  r'the|and|for|you|your|our|from|with|this|that|are|was|has|have|had|will|'
  r'not|now|new|about|here|all|fwd|dear|hello|please|today|tomorrow|tonight|'
  r'(?:mon|tues|wednes|thurs|fri|satur|sun)day|mon|tue|wed|thu|fri|sat|sun|'
  r'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
  r'aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?',
);

Set<String> _wordsOf(String title) => {
  for (final w in _word.allMatches(title.toLowerCase()))
    if (_isTelling[w[0]!] ??= !_empty.hasMatch(w[0]!) && !isTamilFiller(w[0]!))
      w[0]!,
};

/// Whether a word says what a message is about, for the words met so far.
final _isTelling = <String, bool>{};

/// Opens a chat message without saying what it is about.
final _greeting = RegExp(
  r'^\W*(?:dear|hi|hello|hey|good (?:morning|afternoon|evening)|greetings|'
  r'attention|everyone|students?|guys|friends)\b.{0,24}$',
  caseSensitive: false,
);

/// Never what a message is about.
final _noName = words(
  r'see|meet|come|comes|going|give|take|need|needs|have|having|there|here|'
  r'some|someone|people|room|hall|block|campus|venue|time|timings?|reporting|'
  r'report|updates?|updated|details?|info|information|schedule|list|link|'
  r'links|message|group|batch|years?|months?|weeks?|days?|hours?|minutes?|'
  r'office|sale|think|know|tell|said|says|send|sent|share|check|everybody|'
  r'morning|evening|afternoon|night|noon|visiting|visit|company|companies|'
  r'interested|eligible|round|drive|event|shortlist|good|great|best|happy|'
  r'thanks|thank|okay|sorry|sir|mam|madam|bro|machi|mani|can|could|should|'
  r'would|must|may|might|who|what|when|where|why|how|which|its|also|then|'
  r'than|them|they|she|him|her|his|out|off|over|under|into|more|most|very|'
  r'everyone|anyone|anybody|nobody|'
  r'just|only|still|yet|too|let|lets|get|got|going|been|being|did|does|done',
);

/// The first line of what was said in a chat that says something.
String _headOf(String text) => text
    .split(RegExp(r'\n+'))
    .firstWhere(
      (l) => !_greeting.hasMatch(l) && _wordsOf(l).isNotEmpty,
      orElse: () => '',
    );

/// The names in what was said in a chat: "Nimbus Controls update" is about
/// Nimbus and Controls, "Treat on Friday" about a treat. An interview or a
/// fee is a sort of thing and no name.
Set<String> _namesOf(String text) => {
  for (final w in _wordsOf(_headOf(text)))
    if (_isName[w] ??= _canBeName(w)) w,
};

/// The answers of [_canBeName], for the same words come again and again.
final _isName = <String, bool>{};

bool _canBeName(String w) =>
    !_noName.hasMatch(w) &&
    !notName.hasMatch(w) &&
    !describingWords.contains(w) &&
    !actionWords.hasMatch(w) &&
    !movedWords.hasMatch(w) &&
    !cancelWords.hasMatch(w) &&
    !classWork.hasMatch(w) &&
    !kindWords.values.any((k) => k.hasMatch(w));

/// Whether two titles share most of their words.
bool _isAlike(Set<String> a, Set<String> b) {
  if (a.isEmpty || b.isEmpty) return false;
  final both = a.intersection(b).length;
  return both / (a.length + b.length - both) >= 0.6;
}

/// Applies the lessons to messages that came after them.
class Learned {
  /// How many mails of a sender must have been decided alike.
  static const _senderCount = 3;

  /// How many mails with a word, and from how many senders.
  static const _wordCount = 4, _wordSenders = 2;

  /// The latest first.
  final List<({Lesson lesson, Set<String> words})> _lessons;
  final Map<String, DateTime> _forgottenWords, _forgottenNames;

  /// The names each chat lesson is about.
  final List<({Lesson lesson, Set<String> names})> _named;

  /// How many choices about chats the model needs, and how many of the latest
  /// it learns from.
  static const _modelCount = 20, _modelLatest = 200;

  /// Below this chance a message is probably not for the student.
  static const _unlikely = 0.2;

  /// What its words alone must stay below for that.
  static const _unlikelyWords = 0.35;

  /// Guesses where no rule speaks. Null when there is too little to learn.
  final WordModel? _model;

  const Learned._(
    this._lessons,
    this._forgottenWords,
    this._forgottenNames,
    this._named,
    this._model,
  );

  static const nothing = Learned._([], {}, {}, [], null);

  /// [forgotten] holds the keys of rules the student took away, and when.
  factory Learned(
    List<Lesson> lessons, {
    Map<String, DateTime> forgotten = const {},
  }) {
    final gone = [
      for (final MapEntry(:key, value: at) in forgotten.entries)
        (parts: key.split('\n'), at: at),
    ];
    final kept = [
      for (final l in lessons)
        if ((lesson: l, words: _wordsOf(l.title)) case final it
            when !gone.any(
              (g) =>
                  !l.at.isAfter(g.at) &&
                  g.parts[1] == l.sender &&
                  (g.parts[0] == RuleKind.sender.name ||
                      g.parts[0] == RuleKind.similar.name &&
                          _isAlike(_wordsOf(g.parts[2]), it.words)),
            ))
          it,
    ]..sort((a, b) => b.lesson.at.compareTo(a.lesson.at));
    final forgottenNames = {
      for (final g in gone)
        if (g.parts[0] == RuleKind.name.name) g.parts[2]: g.at,
    };
    return Learned._(
      kept,
      {
        for (final g in gone)
          if (g.parts[0] == RuleKind.word.name) g.parts[2]: g.at,
      },
      forgottenNames,
      [
        for (final (:lesson, words: _) in kept)
          if (!lesson.isMail) (lesson: lesson, names: _namesOf(lesson.title)),
      ],
      _modelOf([
        for (final (:lesson, words: _) in kept)
          if (!lesson.isMail) lesson,
      ], forgottenNames),
    );
  }

  /// Learns from [lessons], the latest first. A name that was forgotten
  /// teaches nothing any more.
  static WordModel? _modelOf(
    List<Lesson> lessons,
    Map<String, DateTime> forgotten,
  ) {
    final latest = lessons.take(_modelLatest).toList();
    if (latest.length < _modelCount ||
        {for (final l in latest) l.isWanted}.length < 2) {
      return null;
    }
    return WordModel.train([
      for (final l in latest.reversed)
        (
          text: l.title.replaceAllMapped(_word, (w) {
            final gone = forgotten[w[0]!.toLowerCase()];
            return gone != null && !l.at.isAfter(gone) ? '' : w[0]!;
          }),
          isWanted: l.isWanted,
        ),
    ]);
  }

  /// The place of [mail] after what was learned, when its words alone gave
  /// [sort]. What can be lost for good is never left out for this.
  MailSort sortMail(ChatMessage mail, MailSort sort) {
    final before = _before(mail);
    if (before.isEmpty) return sort;
    final isDear = isDearMail(mail.text);
    final similar = _similar(before, mail);
    if (similar ?? _ofSender(before, mail.sender) case final isWanted?) {
      if (isWanted) return MailSort.important;
      if (sort == MailSort.promotion) return sort;
      final isKept =
          isDear || similar == null && strongWords.hasMatch(mail.text);
      return isKept ? MailSort.unsure : MailSort.promotion;
    }
    final votes = {
      for (final w in _wordsOf(_titleOf(mail))) ?_ofWord(before, w),
    };
    return switch ((votes.length == 1 ? votes.single : null, sort)) {
      (true, MailSort.unsure) => MailSort.important,
      (true, MailSort.promotion) => MailSort.unsure,
      (false, MailSort.important) when !isDear => MailSort.unsure,
      _ => sort,
    };
  }

  /// Whether something general said in a chat is of a sort the student
  /// removed before.
  bool isUnwanted(ChatMessage said) {
    if (chatNews.hasMatch(said.text)) return false;
    if (isWanted(said)) return false;
    final similar = _similar(_before(said), said);
    if (similar == true) return false;
    return _isUnwantedName(said) || similar == false && !isDearMail(said.text);
  }

  /// Whether [said] is probably not for the student, as far as the model can
  /// tell. It is only marked for this, never left out: the model guesses.
  bool isUnlikely(ChatMessage said) {
    final model = _model;
    return model != null &&
        !isNeverUnlikely(said) &&
        model.chance(said.text) < _unlikely &&
        model.chanceOfWords(said.text) < _unlikelyWords;
  }

  /// Whether [said] must not be marked whatever the model says: what can be
  /// lost for good, and what the student chose. The mark is a hint about what
  /// is listed already, so a choice made after the message counts too.
  bool isNeverUnlikely(ChatMessage said) =>
      isMailGroup(said.groupId) ||
      _isKeptAlways(said.text) ||
      chatNews.hasMatch(said.text) ||
      isDearMail(said.text) ||
      _wordsOf(said.text).any((w) => _ofName(w) == true) ||
      _similar(_lessons, said) == true;

  Set<GeneralKind> _kindsOf(String text) => {
    for (final MapEntry(key: kind, value: names) in kindWords.entries)
      if (names.hasMatch(text)) kind,
  };

  /// A fee, a form, class work or a day off.
  bool _isKeptAlways(String text) =>
      dayOff.hasMatch(text) ||
      classWork.hasMatch(text) ||
      _kindsOf(text).any(
        const {
          GeneralKind.payment,
          GeneralKind.form,
          GeneralKind.study,
        }.contains,
      );

  /// Whether the student removed what [said] is named after. A fee, a form or
  /// class work stays whatever it is named after, and an interview or an event
  /// goes only when nothing else is named with it.
  bool _isUnwantedName(ChatMessage said) {
    final kinds = _kindsOf(said.text);
    if (dayOff.hasMatch(said.text) ||
        kinds.contains(GeneralKind.payment) ||
        kinds.contains(GeneralKind.form) ||
        kinds.contains(GeneralKind.study)) {
      return false;
    }
    final votes = [
      for (final name in _namesOf(said.text))
        _ofName(name, before: said.sentAt),
    ];
    return kinds.isEmpty
        ? votes.contains(false)
        : votes.isNotEmpty && votes.every((v) => v == false);
  }

  /// Whether something said in a chat names what the student cares about.
  /// It counts whichever group the name was learned in.
  bool isWanted(ChatMessage said) =>
      _named.isNotEmpty &&
      _wordsOf(said.text).any((w) => _ofName(w, before: said.sentAt) == true);

  /// One word of the student that a name matters is enough, or two that are
  /// done. Two that were removed say that it does not. The latest count.
  bool? _ofName(String name, {DateTime? before}) {
    final gone = _forgottenNames[name];
    final all = [
      for (final (:lesson, :names) in _named)
        if (names.contains(name) &&
            (before == null || lesson.at.isBefore(before)) &&
            (gone == null || lesson.at.isAfter(gone)))
          lesson,
    ];
    if (all.isEmpty) return null;
    final isWanted = all.first.isWanted;
    if (isWanted && all.first.isPicked) return true;
    return all.length > 1 && all[1].isWanted == isWanted ? isWanted : null;
  }

  /// The rules in force now.
  List<LearnedRule> get rules {
    final rules = <LearnedRule>[];
    final senders = {for (final l in _lessons) l.lesson.sender};
    for (final sender in senders) {
      final own = [
        for (final l in _lessons)
          if (l.lesson.sender == sender) l,
      ];
      final all = _ofSender(_lessons, sender);
      if (all != null) {
        rules.add(
          LearnedRule(
            kind: RuleKind.sender,
            sender: sender,
            example: '',
            isWanted: all,
            key: [RuleKind.sender.name, sender, ''].join('\n'),
          ),
        );
        continue;
      }
      final told = <Set<String>>[];
      for (final (:lesson, :words) in own) {
        if (words.isEmpty || told.any((t) => _isAlike(t, words))) continue;
        told.add(words);
        rules.add(
          LearnedRule(
            kind: RuleKind.similar,
            sender: sender,
            example: lesson.title,
            isWanted: lesson.isWanted,
            key: [RuleKind.similar.name, sender, words.join(' ')].join('\n'),
          ),
        );
      }
    }
    for (final word in {for (final l in _lessons) ...l.words}) {
      final isWanted = _ofWord(_lessons, word);
      if (isWanted == null) continue;
      rules.add(
        LearnedRule(
          kind: RuleKind.word,
          sender: '',
          example: word,
          isWanted: isWanted,
          key: [RuleKind.word.name, '', word].join('\n'),
        ),
      );
    }
    for (final name in {for (final l in _named) ...l.names}) {
      final isWanted = _ofName(name);
      if (isWanted == null) continue;
      rules.add(
        LearnedRule(
          kind: RuleKind.name,
          sender: '',
          example: name,
          isWanted: isWanted,
          key: [RuleKind.name.name, '', name].join('\n'),
        ),
      );
    }
    return rules;
  }

  List<({Lesson lesson, Set<String> words})> _before(ChatMessage m) => [
    for (final l in _lessons)
      if (l.lesson.at.isBefore(m.sentAt)) l,
  ];

  /// The latest decision about something alike from the same sender.
  bool? _similar(
    List<({Lesson lesson, Set<String> words})> lessons,
    ChatMessage m,
  ) {
    final (sender, words) = (_senderOf(m), _wordsOf(_titleOf(m)));
    for (final l in lessons) {
      if (l.lesson.sender == sender && _isAlike(l.words, words)) {
        return l.lesson.isWanted;
      }
    }
    return null;
  }

  /// What was decided for every mail of [sender], when there are enough.
  bool? _ofSender(
    List<({Lesson lesson, Set<String> words})> lessons,
    String sender,
  ) {
    final all = [
      for (final l in lessons)
        if (l.lesson.isMail && l.lesson.sender == sender) l.lesson.isWanted,
    ];
    return all.length >= _senderCount && all.toSet().length == 1
        ? all.first
        : null;
  }

  bool? _ofWord(
    List<({Lesson lesson, Set<String> words})> lessons,
    String word,
  ) {
    final gone = _forgottenWords[word];
    final all = [
      for (final l in lessons)
        if (l.words.contains(word) &&
            l.lesson.isMail &&
            (gone == null || l.lesson.at.isAfter(gone)))
          l.lesson,
    ];
    if (all.length < _wordCount ||
        {for (final l in all) l.sender}.length < _wordSenders) {
      return null;
    }
    final wanted = all.where((l) => l.isWanted).length / all.length;
    return wanted >= 0.8
        ? true
        : wanted <= 0.2
        ? false
        : null;
  }
}
