/// Learns from what the student did with earlier messages.
///
/// Nothing is stored here: the lessons are worked out again from the messages
/// and the edits, so an edit that is taken back is forgotten by itself.
library;

import 'general_words.dart';
import 'mail_sorter.dart';
import 'model.dart';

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

  const Lesson({
    required this.sender,
    required this.title,
    required this.isWanted,
    required this.at,
    this.isMail = true,
  });
}

enum RuleKind { sender, similar, word }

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
    if (!_empty.hasMatch(w[0]!)) w[0]!,
};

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
  final Map<String, DateTime> _forgottenWords;

  const Learned._(this._lessons, this._forgottenWords);

  static const nothing = Learned._([], {});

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
                          _isAlike(g.parts[2].split(' ').toSet(), it.words)),
            ))
          it,
    ]..sort((a, b) => b.lesson.at.compareTo(a.lesson.at));
    return Learned._(kept, {
      for (final g in gone)
        if (g.parts[0] == RuleKind.word.name) g.parts[2]: g.at,
    });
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
  bool isUnwanted(ChatMessage said) =>
      !isDearMail(said.text) &&
      !chatNews.hasMatch(said.text) &&
      _similar(_before(said), said) == false;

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
