/// What the screens show, and everything the student can do.
library;

import 'dart:async';
import 'dart:isolate';

import 'package:deadline_engine/deadline_engine.dart';

import 'alarms.dart';
import 'wake.dart';
import 'apps.dart';
import 'category.dart';

import 'package:flutter/foundation.dart' hide Category;

import '../data/backup.dart';
import '../data/phone.dart';
import '../data/radar_store.dart';
import 'changes.dart';
import 'choices.dart';
import 'home_list.dart';
import 'last_look.dart';
import 'mail.dart';
import 'notices.dart';
import 'past.dart';
import 'reminders.dart';
import 'style.dart';
import 'update_service.dart';
import 'wording.dart';

/// Runs work that takes long off the thread that draws the screen.
typedef Runner = Future<T> Function<T>(T Function() work);

Future<T> _inIsolate<T>(T Function() work) => Isolate.run(work);

/// An export that was read but not imported yet.
class ChatFile {
  /// The group it came from, by its file name.
  final String? groupName;
  final String text;
  final int messages;
  final DateTime first;
  final DateTime last;

  /// Whether 03/04 can be 3 April as well as 4 March, and when the chat would
  /// start in each case.
  final bool dayOrderUnclear;
  final DateTime firstDayFirst;
  final DateTime firstMonthFirst;

  const ChatFile({
    required this.groupName,
    required this.text,
    required this.messages,
    required this.first,
    required this.last,
    required this.dayOrderUnclear,
    required this.firstDayFirst,
    required this.firstMonthFirst,
  });
}

/// An older message that was not known when the student set a date, and that
/// gives another one.
typedef MissedDate = ({Deadline deadline, DueDate said, String sender});

typedef Imported = ({int added, List<Change> changes, List<MissedDate> missed});

String? groupNameOf(String fileName) => RegExp(
  r'^WhatsApp Chat (?:with|-) (.+?)(?: ?\(\d+\))?\.(?:txt|zip)$',
  caseSensitive: false,
).firstMatch(fileName)?.group(1)?.trim();

ParsedExport _parse(String text, String groupId, bool? dayFirst) =>
    parseExport(text, groupId: groupId, dayFirst: dayFirst);

/// Whether an export named [file] can be of the group called [name]: a file
/// name has "_" where the group has a sign that files cannot have.
bool isSameGroup(String? file, String name) {
  String plain(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  if (file == null) return false;
  return file == name || plain(file).isNotEmpty && plain(file) == plain(name);
}

class Radar extends ChangeNotifier {
  final RadarStore store;
  final UpdateService service;
  final DateTime Function() clock;
  final Runner run;

  /// Null where there is no phone, as in most tests.
  final Phone? phone;
  final Notices? notices;

  /// Whether the student is looking at the app.
  final bool Function() isVisible;

  /// How long the listener may take to start before it counts as stopped.
  final Duration patience;

  Radar({
    required this.store,
    required this.service,
    this.clock = DateTime.now,
    this.run = _inIsolate,
    this.phone,
    this.notices,
    this.isVisible = _always,
    this.patience = const Duration(seconds: 20),
  });

  static bool _always() => true;

  /// The notifications of all apps, when the student wants them kept.
  late final past = PastBook(phone, clock);

  /// Those swept away unopened since the student last looked at them.
  Future<List<Past>> missedPast() async {
    final looked = await store.setting('past-looked') as int?;
    return past.missed(
      looked == null ? null : DateTime.fromMillisecondsSinceEpoch(looked),
    );
  }

  Future<void> sawPast() =>
      store.setSetting('past-looked', now.millisecondsSinceEpoch);

  /// How the app looks and feels.
  final style = ValueNotifier(const Style());

  Future<void> readStyle() async {
    final kept = await store.setting('style') as Map?;
    style.value = kept == null ? const Style() : Style.fromJson(kept.cast());
  }

  Future<void> setStyle(Style chosen) async {
    style.value = chosen;
    await store.setSetting('style', chosen.toJson());
  }

  List<Group> _groups = const [];
  List<Subject> _subjects = const [];
  final _updates = <String, Update>{};
  final _messages = <String, Map<String, ChatMessage>>{};
  final _editCounts = <String, int>{};
  Set<String> _notRead = const {};
  ReminderTimes _times = const ReminderTimes();
  Overrides _overrides = const {};
  AlarmChoices _alarms = const {};
  List<Wake> _wakes = const [];
  bool _isReady = false;
  Future<void> _last = Future.value();
  Future<void> _synced = Future.value();

  /// False until the list was worked out for the first time.
  bool get isReady => _isReady;

  DateTime get now => clock();

  DateTime _lastEdit = DateTime(0);

  /// The time of a new edit: later than the last one, whose place in the
  /// order it would otherwise share.
  DateTime _editTime() {
    final time = now;
    return _lastEdit = time.isAfter(_lastEdit)
        ? time
        : _lastEdit.add(const Duration(microseconds: 1));
  }

  /// The WhatsApp groups, without the one for what the student added.
  List<Group> get chats => [
    for (final g in _groups)
      if (g.id != ownGroup.id && !isMailGroup(g.id)) g,
  ];

  // Mail.

  Set<String> _mailApps = const {}, _mailOff = const {};
  Map<String, SenderRule> _senders = const {};
  Map<String, MailSeen> _mailSeen = const {};

  /// The mail apps that are read.
  Set<String> get mailApps => _mailApps;

  var _isWhatsAppOff = false;

  /// All the apps that are read.
  Set<String> get readApps => {if (!_isWhatsAppOff) ...whatsApps, ..._mailApps};

  /// Whether the app that [group] is in is read at all.
  bool isAppRead(Group group) =>
      isAppChat(group.id) ? _mailApps.contains(appOf(group)) : !_isWhatsAppOff;

  Future<void> setApp(PhoneApp app, bool isRead) async {
    if (isWhatsApp(app.id)) {
      _isWhatsAppOff = !isRead;
      await store.setSetting('whatsapp-off', _isWhatsAppOff);
      await _tellMail();
      await _tellGroups();
      notifyListeners();
      return;
    }
    if (isRead && !appNames.containsKey(app.id)) {
      appNames = {...appNames, app.id: app.name};
      await store.setSetting('app-names', appNames);
    }
    await setMailApp(app.id, isRead);
    await _tellGroups();
  }

  /// Starts to read a chat of another app than WhatsApp.
  Future<void> addAppChat(String id) async {
    await store.addGroup(Group(id: id, name: appChat(id).name));
    _groups = await store.groups();
    await setRead(_groups.firstWhere((g) => g.id == id), true);
    await _update(id);
  }

  Map<String, SenderRule> get senders => _senders;

  /// The accounts that had a mail since their app is read.
  List<Group> get mailAccounts => [
    for (final g in _groups)
      if (isMailGroup(g.id) && _mailApps.contains(mailAccount(g.id).app)) g,
  ];

  bool isMailRead(Group account) => !_mailOff.contains(account.id);

  MailSeen? mailSeen(Group account) => _mailSeen[account.id];

  Future<void> _readMailSettings() async {
    Future<Set<String>> names(String name) async => {
      ...(await store.setting(name) as List? ?? const []).cast<String>(),
    };
    _mailApps = await names('mail-apps');
    _isWhatsAppOff = await store.setting('whatsapp-off') == true;
    appNames = {
      ...(await store.setting('app-names') as Map? ?? const {}).cast(),
    };
    _mailOff = await names('mail-off');
    _senders = await store.senders();
    _mailSeen = {
      for (final MapEntry(:key, :value)
          in (await store.setting('mail-seen') as Map? ?? const {}).entries)
        key as String: MailSeen.fromJson((value as Map).cast()),
    };
  }

  Future<void> setMailApp(String app, bool isRead) async {
    _mailApps = isRead ? {..._mailApps, app} : _mailApps.difference({app});
    await store.setSetting('mail-apps', [..._mailApps]);
    await _tellMail();
    notifyListeners();
  }

  Future<void> setMailRead(Group account, bool isRead) async {
    _mailOff = isRead
        ? _mailOff.difference({account.id})
        : {..._mailOff, account.id};
    await store.setSetting('mail-off', [..._mailOff]);
    await _tellMail();
    notifyListeners();
  }

  /// Decides about all mails of [sender], or with null forgets it.
  Future<void> setSender(String sender, SenderRule? rule) => _inTurn(() async {
    _senders = {..._senders}..remove(sender);
    if (rule != null) _senders[sender] = rule;
    await store.setSetting('senders', {
      for (final e in _senders.entries) e.key: e.value.name,
    });
    for (final group in _groups) {
      if (isMailGroup(group.id)) await _update(group.id);
    }
    notifyListeners();
    _syncReminders();
  });

  Future<void> _tellMail() async => phone?.setMail(
    apps: _mailApps,
    off: {..._mailOff, if (_isWhatsAppOff) whatsApp},
  );

  /// Counts what becomes of a mail. True when it is kept, if only for the days
  /// it can be brought back. A code never is.
  Future<bool> _sortMail(Heard h) async {
    final id = h.groupId;
    if (!_mailApps.contains(mailAccount(id).app) || _mailOff.contains(id)) {
      return false;
    }
    await store.addGroup(Group(id: id, name: mailGroupName(id)));
    final fate = h.text == codeMark
        ? MailFate.code
        : MailFate.of(
            service.sorter.sort(
              _messageOf(h),
              rule: _senders[h.sender],
              learned: await service.learned(),
            ),
          );
    final seen = _mailSeen[id];
    _mailSeen = {
      ..._mailSeen,
      id: seen?.and(h.sentAt, fate) ?? MailSeen.first(h.sentAt, fate),
    };
    return fate != MailFate.code && _senders[h.sender] != SenderRule.never;
  }

  ChatMessage _messageOf(Heard h) => ChatMessage(
    id: messageId(h.groupId, h.sentAt, h.text),
    groupId: h.groupId,
    sender: h.sender,
    text: h.text,
    sentAt: h.sentAt,
    source: MessageSource.notification,
    edited: false,
    deleted: false,
  );

  // What has no date.

  List<Finding> _findings(List<Finding> Function(ReplayResult) of) => [
    for (final u in _updates.values)
      for (final f in of(u.result))
        if (now.difference(f.at) < const Duration(days: keptFindingDays)) f,
  ]..sort((a, b) => b.at.compareTo(a.at));

  /// What matters without a date, the latest first.
  List<Finding> get important => [
    for (final f in _findings((r) => r.notices))
      if (!f.ticked) f,
  ];

  /// Mails the student has to look at.
  List<Finding> get unsure => _findings((r) => r.unsure);

  /// What was not shown in the last days, so that it can be brought back.
  List<Finding> get leftOut => [
    for (final f in _findings((r) => r.leftOut))
      if (now.difference(f.at) < const Duration(days: keptLeftOutDays)) f,
  ];

  /// What the app learned from the student, the latest first.
  Future<List<LearnedRule>> learnedRules() async =>
      (await service.learned()).rules;

  Future<void> forget(LearnedRule rule) => _inTurn(() async {
    await store.setSetting('forgotten', {
      for (final e in (await store.forgotten()).entries)
        e.key: e.value.microsecondsSinceEpoch,
      rule.key: _editTime().microsecondsSinceEpoch,
    });
    for (final group in _groups) {
      await _update(group.id);
    }
    notifyListeners();
    _syncReminders();
  });

  Finding? finding(String id) => [
    ..._findings((r) => r.notices),
    ...unsure,
    ...leftOut,
  ].where((f) => f.id == id).firstOrNull;

  Future<void> tickFinding(Finding f) => _edit(
    f.groupId,
    Tick(madeAt: _editTime(), deadlineId: f.id, ticked: true),
  );

  Future<void> dismissFinding(Finding f) =>
      _edit(f.groupId, Dismiss(madeAt: _editTime(), deadlineId: f.id));

  /// Moves a mail out of Not sure.
  Future<void> keepFinding(Finding f) => _edit(
    f.groupId,
    AnswerDeadline(
      madeAt: _editTime(),
      questionId: f.id,
      deadlineId: null,
      isNew: true,
    ),
  );

  /// Says that [d], which looked like nothing for the student, matters.
  Future<void> keep(Deadline d) => _edit(
    d.groupId,
    AnswerDeadline(
      madeAt: _editTime(),
      questionId: d.id,
      deadlineId: null,
      isNew: true,
    ),
  );

  /// The name of the group or account that [groupId] stands for.
  String sourceName(String groupId) =>
      _groups.where((g) => g.id == groupId).firstOrNull?.name ?? '';

  Category categoryOfDeadline(Deadline d) => categoryOf(
    d,
    d.messageIds.isEmpty
        ? ''
        : message(d.groupId, d.messageIds.first)?.text ?? '',
  );

  Category categoryOfNews(Finding f) =>
      categoryOfFinding(f, message(f.groupId, f.messageId)?.text ?? '');

  /// Whether there is more than one place that things come from.
  bool get hasSources => _groups.length > 2;

  List<Subject> get subjects => _subjects;

  /// Words in the chats that may be subjects the student has not entered.
  List<String> get foundSubjects {
    final names = <String, String>{};
    for (final d in deadlines) {
      final word = d.topic.unknownSubject;
      if (word != null && d.status != DeadlineStatus.dismissed) {
        names.putIfAbsent(word.toLowerCase(), () => titleInWords(word));
      }
    }
    return names.values.toList()..sort();
  }

  Future<void> setSubjects(List<Subject> subjects) async {
    await store.setSubjects(subjects);
    _subjects = await store.subjects();
    for (final group in _groups) {
      await _update(group.id);
    }
    if (_isReady) notifyListeners();
    _syncReminders();
  }

  List<Deadline> get deadlines => [
    for (final u in _updates.values) ...u.result.deadlines,
  ];

  Deadline? deadline(String id) {
    for (final d in deadlines) {
      if (d.id == id) return d;
    }
    // An older message can give it another id.
    for (final d in deadlines) {
      if (d.messageIds.any((m) => id.startsWith(m))) return d;
    }
    return null;
  }

  ChatMessage? message(String groupId, String id) => _messages[groupId]?[id];

  final _summaries = <(String, String), MailSummary>{};

  /// What a mail wants, in a line or two. Worked out once.
  MailSummary summaryOf(ChatMessage mail) =>
      _summaries[(mail.groupId, mail.id)] ??= service.sorter.summary(
        mail,
        others: [
          for (final m in _messages[mail.groupId]?.values ?? <ChatMessage>[])
            if (m.sender == mail.sender && m.id != mail.id) m,
        ],
        picks: _picks.values.expand((all) => all),
      );

  // What the student corrected.

  /// The summaries the student picked, by mail account.
  final _picks = <String, List<PickSummary>>{};
  Map<String, String> _words = const {};

  /// Words of the groups that the student explained.
  Map<String, String> get words => _words;

  /// The senders whose summaries follow what the student picked.
  Set<String> get pickedSenders => {
    for (final all in _picks.values)
      for (final p in all) p.sender,
  };

  Future<void> _readPicks(String groupId) async {
    if (!isMailGroup(groupId)) return;
    final picks = (await store.edits(groupId)).whereType<PickSummary>();
    if (listEquals(_picks[groupId] ?? const [], [...picks])) return;
    _picks[groupId] = [...picks];
    _summaries.clear();
  }

  /// Gives a deadline or a [Finding] another name.
  Future<void> rename(String groupId, String id, String title) =>
      _edit(groupId, Rename(madeAt: _editTime(), id: id, title: title));

  /// Names [d] and, when its [subject] was a word nobody knew, remembers what
  /// that word means. Gives the way back.
  Future<Future<void> Function()> correctName(
    Deadline d,
    String title, {
    Subject? subject,
  }) async {
    final before = _subjects;
    final word = d.topic.unknownSubject;
    final isTaught = subject != null && word != null && d.topic.subject == null;
    if (isTaught) {
      await setSubjects([
        for (final s in before)
          s.name == subject.name
              ? Subject(name: s.name, aliases: [...s.aliases, word])
              : s,
      ]);
    }
    final now = deadline(d.id);
    final isNamed =
        now != null &&
        titleInWords(now.title).toLowerCase() == title.toLowerCase();
    if (!isNamed) await rename(d.groupId, now?.id ?? d.id, title);
    return () async {
      if (!isNamed) await takeBack(d.groupId);
      if (isTaught) await setSubjects(before);
    };
  }

  /// Makes the sentences with the keys [wanted] the summary of [mail], and
  /// prefers such sentences in the next mails of its sender.
  Future<void> pickSummary(ChatMessage mail, Set<String> wanted) => _edit(
    mail.groupId,
    PickSummary(
      madeAt: _editTime(),
      messageId: mail.id,
      sender: mail.sender,
      wanted: [...wanted],
      unwanted: [
        for (final key in summaryOf(mail).keys)
          if (!wanted.contains(key)) key,
      ],
    ),
  );

  Future<void> forgetPicks(String sender) => _inTurn(() async {
    await store.removePicks(sender);
    for (final account in _groups.where((g) => isMailGroup(g.id))) {
      await _update(account.id);
    }
    notifyListeners();
  });

  /// Explains [word] with one that the app knows, or with null forgets it.
  Future<void> teachWord(String word, String? meaning) => _inTurn(() async {
    _words = {..._words}..remove(word);
    if (meaning != null) _words[word] = meaning;
    await store.setSetting('words', _words);
    await service.readWords();
    _summaries.clear();
    for (final group in _groups) {
      await _update(group.id);
    }
    notifyListeners();
    _syncReminders();
  });

  /// The words of the message that gave [d] its date which may stand for
  /// [day], and what they would mean.
  ({List<String> words, List<String> meanings}) wordsFor(
    Deadline d,
    DateTime day,
  ) {
    final said = d.history.reversed
        .map((h) => message(d.groupId, h.messageId))
        .nonNulls
        .firstOrNull;
    if (said == null) return (words: const [], meanings: const []);
    return (
      words: dayWords(
        said,
        day,
        (more) => service.lexiconWith({..._words, ...more}),
        _subjects,
      ),
      meanings: namesOfDay(day, said.sentAt),
    );
  }

  /// Empty for what was said in a chat: its title says it.
  String summaryOfFinding(Finding f) {
    final said = message(f.groupId, f.messageId);
    return said == null || !isMailGroup(f.groupId) ? '' : summaryOf(said).text;
  }

  /// The questions that still matter, about the nearest dates first.
  List<Asked> get questions {
    final asked = [
      for (final MapEntry(key: groupId, value: update) in _updates.entries)
        for (final q in update.result.questions)
          Asked(
            groupId: groupId,
            question: q,
            message: message(groupId, q.messageId),
            about: [
              for (final id in q.deadlineIds)
                ...update.result.deadlines.where((d) => d.id == id),
            ],
          ),
    ].where((a) => !isLongPast(a, now)).toList();
    final far = DueDate(day: DateTime(9999), minuteOfDay: null);
    DueDate first(Asked a) =>
        datesOf(a).firstOrNull ?? a.about.firstOrNull?.due ?? far;
    return asked..sort((a, b) => first(a).compareTo(first(b)));
  }

  /// Reads what came in and works out the list of every group.
  Future<void> load() => _inTurn(() async {
    await _readStore();
    await _takeHeard();
    final isSeen = isVisible();
    for (final group in _groups) {
      await _tryUpdate(group.id, isSeen: isSeen);
    }
    _isReady = true;
    notifyListeners();
    _syncReminders();
  });

  /// Reads what came in since, and what a button of a reminder did.
  Future<void> refresh() => _inTurn(() async {
    if (!_isReady) return;
    _groups = await store.groups();
    await _takeHeard();
    final isSeen = isVisible();
    for (final group in _groups) {
      if ((await store.queued(group.id)).isNotEmpty ||
          await store.editCount(group.id) != _editCounts[group.id]) {
        await _tryUpdate(group.id, isSeen: isSeen);
      }
    }
    _syncReminders();
  });

  LastLook? _look;

  /// When the student last looked, for [missed].
  DateTime? get lookedAt => _look?.at;

  /// What others changed since then, the most important first.
  List<Change> get missed => [
    if (_look case final look?)
      for (final MapEntry(key: groupId, value: update) in _updates.entries)
        ...look.changes(groupId, update.result.deadlines, now),
  ]..sort((a, b) => a.kind.index.compareTo(b.kind.index));

  /// The student leaves the app. What they have not put away stays to be told.
  Future<void> leave() async {
    if (_isReady && missed.isEmpty) await seeAll();
  }

  /// The student has seen what changed.
  Future<void> seeAll() async {
    await _keepLook(
      LastLook(now, {
        for (final MapEntry(key: groupId, value: update) in _updates.entries)
          groupId: [for (final d in update.result.deadlines) Shown.of(d)],
      }),
    );
    notifyListeners();
  }

  Future<void> _keepLook(LastLook look) {
    _look = look;
    return store.setSetting('last-look', look.toJson());
  }

  /// One group that cannot be worked out must not hide the others.
  Future<void> _tryUpdate(String groupId, {required bool isSeen}) async {
    try {
      await _update(groupId, isSeen: isSeen, isOwn: false);
    } catch (_) {
      _failed.add(groupId);
      if (_isReady) notifyListeners();
    }
  }

  final _failed = <String>{};

  /// The groups whose list could not be brought up to date.
  List<Group> get failed => [
    for (final group in _groups)
      if (_failed.contains(group.id)) group,
  ];

  Future<void> _inTurn(Future<void> Function() work) {
    final next = _last.then((_) => work());
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _readStore() async {
    _groups = await store.groups();
    _subjects = await store.subjects();
    _notRead = {
      ...(await store.setting('not-read') as List? ?? const []).cast<String>(),
    };
    await _readMailSettings();
    await readStyle();
    _words = await store.words();
    final look = await store.setting('last-look') as Map?;
    _look = look == null ? null : LastLook.fromJson(look.cast());
    await service.readWords();
    _isReadingWanted = await store.setting('reading') == true;
    _isSetupPutOff = await store.setting('setup-later') == true;
    _wakes = [
      for (final w in await store.setting('wakes') as List? ?? const [])
        Wake.fromJson((w as Map).cast()),
    ];
    if (notices case final notices?) {
      _times = await notices.times();
      _overrides = await notices.overrides();
      _alarms = await notices.alarms();
    }
  }

  /// Moves the messages the listener kept into the store.
  Future<void> _takeHeard() async {
    final phone = this.phone;
    if (phone == null) return;
    await _tellGroups();
    await _tellMail();
    await _tellWakes();
    final heard = await phone.heard();
    if (heard.isEmpty) return;
    final known = {for (final group in chats) group.id};
    for (final h in heard) {
      final isKept = isMailGroup(h.groupId)
          ? await _sortMail(h)
          : known.contains(h.groupId);
      if (isKept) await store.enqueue(_messageOf(h));
    }
    if (heard.any((h) => isMailGroup(h.groupId))) {
      _groups = await store.groups();
      await store.setSetting('mail-seen', {
        for (final e in _mailSeen.entries) e.key: e.value.toJson(),
      });
    }
    await phone.taken(heard.last.seq);
  }

  // The groups that are read.

  bool isRead(Group group) => !_notRead.contains(group.id);

  Future<void> _tellGroups() async => phone?.setGroups({
    for (final group in chats)
      if (isRead(group) && isAppRead(group)) group.id: group.name,
  });

  Future<void> setRead(Group group, bool isRead) async {
    _notRead = isRead
        ? _notRead.difference({group.id})
        : {..._notRead, group.id};
    await store.setSetting('not-read', _notRead.toList());
    await _tellGroups();
    notifyListeners();
  }

  /// Starts to read the group called [name].
  Future<void> addGroup(String name) async {
    final id = await chooseGroup(name);
    _groups = await store.groups();
    await setRead(_groups.firstWhere((g) => g.id == id), true);
    await _update(id);
  }

  /// Deletes a group with all its deadlines.
  Future<void> removeGroup(Group group) async {
    await store.removeGroup(group.id);
    _updates.remove(group.id);
    if (_picks.remove(group.id) != null) _summaries.clear();
    _messages.remove(group.id);
    _editCounts.remove(group.id);
    _failed.remove(group.id);
    _groups = await store.groups();
    await _tellGroups();
    notifyListeners();
    _syncReminders();
  }

  /// Deletes everything the app knows.
  Future<void> deleteAll() => _inTurn(() async {
    await phone?.forget();
    await past.show();
    await _synced;
    await store.deleteAll();
    await notices?.forget();
    _forgetList();
    await _readStore();
    _showNext();
    notifyListeners();
  });

  Future<Backup> backup() async {
    late final Backup backup;
    await _inTurn(() async => backup = await store.backup(now));
    return backup;
  }

  /// Puts [backup] in the place of everything in the app.
  Future<void> restore(Backup backup) async {
    await _inTurn(() async {
      await _synced;
      await store.restore(backup);
      await notices?.forget();
      _forgetList();
    });
    await load();
    // Whether the phone lets the app read is not in the file.
    await check();
  }

  void _forgetList() {
    _updates.clear();
    _picks.clear();
    _summaries.clear();
    _messages.clear();
    _editCounts.clear();
    _failed.clear();
    _lastSeq.clear();
  }

  // Reminders.

  ReminderTimes get times => _times;

  Future<void> setTimes(ReminderTimes times) async {
    _times = times;
    notifyListeners();
    await notices?.setTimes(times);
    _syncReminders();
  }

  /// The reminders that are still to come for [d].
  List<Reminder> remindersAhead(Deadline d) => [
    for (final r in remindersFor(
      d,
      _times,
      off: offFor(d, _overrides),
      isAsked: _askedAbout.contains(d.id),
    ))
      if (r.at.isAfter(now)) r,
  ];

  Set<ReminderKind> offForThis(Deadline d) => offFor(d, _overrides);

  Future<void> setOff(Deadline d, Set<ReminderKind> off) async {
    final notices = this.notices;
    if (notices == null) return;
    await notices.setOff(d, off);
    _overrides = await notices.overrides();
    notifyListeners();
    _syncReminders();
  }

  /// How the student wants to be called for [d], if not by notifications only.
  AlarmChoice? alarmFor(Deadline d) => alarmOf(d, _alarms);

  Future<void> setAlarm(Deadline d, AlarmChoice? choice) async {
    final notices = this.notices;
    if (notices == null) return;
    await notices.setAlarm(d, choice);
    _alarms = await notices.alarms();
    notifyListeners();
    _syncReminders();
  }

  /// Whose messages call the student like an alarm.
  List<Wake> get wakes => _wakes;

  Future<void> setWake(Wake wake) => _storeWakes([
    for (final w in _wakes) w.id == wake.id ? wake : w,
    if (!_wakes.any((w) => w.id == wake.id)) wake,
  ]);

  Future<void> removeWake(String id) => _storeWakes([
    for (final w in _wakes)
      if (w.id != id) w,
  ]);

  Future<void> _storeWakes(List<Wake> wakes) async {
    _wakes = wakes;
    notifyListeners();
    await store.setSetting('wakes', [for (final w in wakes) w.toJson()]);
    await _tellWakes();
  }

  Future<void> _tellWakes() async => phone?.setWakes([
    for (final w in _wakes)
      if (w.isOn) w,
  ]);

  Future<void> tryWake(Wake wake) async =>
      notices?.alerts.tryAlarm(wake.call(now));

  Future<void> tryAlarm(Deadline d, AlarmChoice choice) async =>
      notices?.alerts.tryAlarm(AlarmCall.of(d, choice, at: now));

  /// Asks for the permission. False when the student said no.
  Future<bool> allowReminders() async {
    await notices?.alerts.ask();
    await check();
    return canRemind;
  }

  List<Question> get _allQuestions => [
    for (final u in _updates.values) ...u.result.questions,
  ];

  Set<String> get _askedAbout => {
    for (final q in _allQuestions) ...q.deadlineIds,
  };

  /// Done when the reminders fit the list again.
  Future<void> get synced async {
    while (true) {
      final (last, sync) = (_last, _synced);
      await last;
      await sync;
      if (identical(last, _last) && identical(sync, _synced)) return;
    }
  }

  String? _next;

  /// Tells the widget what is due next, when that changed.
  void _showNext() {
    final json = nextJson(deadlines, now);
    if (json == _next) return;
    _next = json;
    phone?.showNext(json).ignore();
  }

  void _syncReminders() {
    _showNext();
    final notices = this.notices;
    if (notices == null) return;
    // A reminder that could not be set is tried again at the next update.
    _synced = notices
        .sync(
          deadlines,
          _allQuestions,
          mails: [for (final f in unsure) f.at],
          failed: {..._failed},
        )
        .then((_) => _lookForEdits())
        .then((_) {}, onError: (_) {});
  }

  /// A button of a reminder can have been pressed while they were set.
  Future<void> _lookForEdits() async {
    for (final MapEntry(key: id, value: count) in {..._editCounts}.entries) {
      if (!_failed.contains(id) && await store.editCount(id) != count) {
        unawaited(refresh());
        return;
      }
    }
  }

  // Whether the phone lets the app work.

  PhoneState? _phoneState;
  bool _isReadingWanted = false;
  bool _isSetupPutOff = false;
  bool _isStopped = false;
  bool _canRemind = true;

  PhoneState? get phoneState => _phoneState;

  /// Whether the student set up reading new messages.
  bool get isReadingWanted => _isReadingWanted;
  bool get isSetupPutOff => _isSetupPutOff;
  bool get canRemind => _canRemind;

  /// Whether new messages come in as far as the app can tell.
  bool get isReading =>
      _isReadingWanted && (_phoneState?.canRead ?? false) && !_isStopped;

  /// Whether reading was set up and has stopped.
  bool get hasStopped =>
      _isReadingWanted &&
      _phoneState != null &&
      (!_phoneState!.canRead || _isStopped);

  Future<void> setReadingWanted() async {
    _isReadingWanted = true;
    await store.setSetting('reading', true);
    notifyListeners();
  }

  Future<void> putOffSetup() async {
    _isSetupPutOff = true;
    await store.setSetting('setup-later', true);
    notifyListeners();
  }

  final _hurried = Completer<void>();

  /// Ends the wait for the listener: the app itself will look.
  void hurry() {
    if (!_hurried.isCompleted) _hurried.complete();
  }

  /// Asks the phone how things stand.
  Future<void> check() async {
    final phone = this.phone;
    if (phone == null) return;
    var state = await phone.state();
    _canRemind = await notices?.alerts.isAllowed() ?? true;
    _phoneState = state;
    if (state.isListening || !state.canRead) _isStopped = false;
    // Whoever gave access wants the messages read, and to hear when it stops.
    if (state.canRead && !_isReadingWanted) await setReadingWanted();
    notifyListeners();
    if (!state.canRead || state.isListening) return;
    // It takes a while to start after the app was updated or stopped.
    await phone.restartListener();
    await Future.any([Future<void>.delayed(patience), _hurried.future]);
    if (_hurried.isCompleted) return;
    state = await phone.state();
    _phoneState = state;
    _isStopped = state.canRead && !state.isListening;
    notifyListeners();
  }

  /// Tells the student when reading has stopped, once each time.
  Future<void> warnIfStopped() async {
    await check();
    final wasTold = await store.setting('stopped-told') == true;
    if (hasStopped && !wasTold) {
      await notices?.alerts.showNotice(
        Notice(
          id: noticeId(NoticeKind.health, 'stopped'),
          kind: NoticeKind.health,
          title: 'New messages are not being read',
          body:
              'Changed deadlines can be missed until this is fixed. '
              'Tap to see how.',
          payload: const {'open': 'settings'},
        ),
      );
    }
    if (hasStopped != wasTold) {
      await store.setSetting('stopped-told', hasStopped);
    }
  }

  /// With [isSeen] false the student is told what changed. With [isOwn] they
  /// changed it.
  Future<Update> _update(
    String groupId, {
    List<ChatMessage>? imported,
    bool isSeen = true,
    bool isOwn = true,
  }) async {
    final edits = await store.editCount(groupId);
    final update = await service.update(groupId, imported: imported);
    _editCounts[groupId] = edits;
    _failed.remove(groupId);
    _updates[groupId] = update;
    _messages[groupId] = {for (final m in update.messages) m.id: m};
    _groups = await store.groups();
    await _readPicks(groupId);
    if (_look case final look? when isOwn && update.changes.isNotEmpty) {
      await _keepLook(
        look.knowing(groupId, update.changes, update.result.deadlines),
      );
    }
    if (_isReady) notifyListeners();
    await notices?.tell(
      group: _groups.firstWhere((g) => g.id == groupId),
      changes: update.changes,
      questions: [
        for (final asked in questions)
          if (asked.groupId == groupId) asked,
      ],
      deadlines: update.result.deadlines,
      isSeen: isSeen,
      found: update.found,
      summaryOf: summaryOfFinding,
    );
    return update;
  }

  /// The last edit made here, not with a button of a reminder.
  final _lastSeq = <String, int>{};

  Future<void> _edit(String groupId, StudentEdit edit) async {
    _lastSeq[groupId] = await store.addEdit(groupId, edit);
    await _update(groupId);
    _syncReminders();
  }

  /// Takes back the last thing the student did in [groupId].
  Future<void> takeBack(String groupId) async {
    final seq = _lastSeq.remove(groupId);
    if (seq == null) return;
    await store.removeEdit(seq);
    await _update(groupId);
    _syncReminders();
  }

  Future<void> tick(Deadline d, bool ticked) {
    // At once: a long chat takes a moment to work out again.
    final update = _updates[d.groupId]!;
    _updates[d.groupId] = Update(
      result: ReplayResult(
        deadlines: [
          for (final other in update.result.deadlines)
            other.id == d.id ? other.copyWith(ticked: ticked) : other,
        ],
        questions: update.result.questions,
        notices: update.result.notices,
        unsure: update.result.unsure,
        leftOut: update.result.leftOut,
      ),
      messages: update.messages,
      changes: update.changes,
      found: const [],
      added: update.added,
    );
    notifyListeners();
    return _edit(
      d.groupId,
      Tick(madeAt: _editTime(), deadlineId: d.id, ticked: ticked),
    );
  }

  Future<void> setDate(Deadline d, DueDate due) => _edit(
    d.groupId,
    SetDate(madeAt: _editTime(), deadlineId: d.id, due: due),
  );

  Future<void> dismiss(Deadline d) =>
      _edit(d.groupId, Dismiss(madeAt: _editTime(), deadlineId: d.id));

  Future<void> undo(Deadline d, HistoryEntry change) => _edit(
    d.groupId,
    UndoChange(
      madeAt: _editTime(),
      deadlineId: d.id,
      messageId: change.messageId,
    ),
  );

  Future<void> add(String groupId, String title, DueDate due) {
    final at = _editTime();
    return _edit(
      groupId,
      AddByHand(
        madeAt: at,
        id: 'own-${at.microsecondsSinceEpoch}',
        groupId: groupId,
        title: title,
        due: due,
      ),
    );
  }

  /// Reads [text] of a photo as said now in the group. Gives how many things it
  /// brought.
  Future<int> addPhoto(String groupId, String text) async {
    final asked = {for (final q in _allQuestions) q.id};
    var found = 0;
    await _inTurn(() async {
      await store.enqueue(
        _messageOf((
          seq: 0,
          groupId: groupId,
          sender: 'You',
          text: text.trim(),
          sentAt: _editTime(),
        )),
      );
      final update = await _update(groupId);
      found = update.changes.length + update.found.length;
      _syncReminders();
    });
    return found + _allQuestions.where((q) => !asked.contains(q.id)).length;
  }

  /// Carries out [choice]. False when the engine could not: then nothing is
  /// kept, so the question stays as it was.
  Future<bool> answer(Asked asked, Choice choice) async {
    if (choice.newSubject case final word?) {
      await setSubjects([..._subjects, Subject(name: word, aliases: const [])]);
      return true;
    }
    _lastSeq[asked.groupId] = await store.addEdit(
      asked.groupId,
      choice.edit!(_editTime()),
    );
    final update = await _update(asked.groupId);
    if (!update.result.questions.contains(asked.question)) return true;
    await takeBack(asked.groupId);
    return false;
  }

  // Importing.

  /// Reads an export without storing any of it. Throws an
  /// [ExportFormatException] when it is not one.
  Future<ChatFile> read(String fileName, List<int> bytes) async {
    final runner = run;
    final (text, parsed, starts) = await runner(
      () => _readFile(bytes, fileName),
    );
    final times = [for (final m in parsed.messages) m.sentAt]..sort();
    return ChatFile(
      groupName: groupNameOf(fileName),
      text: text,
      messages: times.length,
      first: times.first,
      last: times.last,
      dayOrderUnclear: parsed.dayOrderUnclear,
      firstDayFirst: starts.$1,
      firstMonthFirst: starts.$2,
    );
  }

  static (String, ParsedExport, (DateTime, DateTime)) _readFile(
    List<int> bytes,
    String fileName,
  ) {
    final text = readExportText(bytes, fileName);
    final parsed = _parse(text, '', null);
    DateTime start(bool dayFirst) => parsed.dayOrderUnclear
        ? _parse(text, '', dayFirst).messages.first.sentAt
        : parsed.messages.first.sentAt;
    if (parsed.messages.isEmpty) {
      throw const ExportFormatException('This chat has no messages in it.');
    }
    return (text, parsed, (start(true), start(false)));
  }

  /// The id of the chosen group called [name], made when there is none yet.
  Future<String> chooseGroup(String name) async {
    for (final group in chats) {
      if (group.name == name && !isAppChat(group.id)) return group.id;
    }
    final id = 'chat-${now.microsecondsSinceEpoch}';
    await store.addGroup(Group(id: id, name: name));
    return id;
  }

  Future<Imported> import(
    ChatFile file,
    String groupId, {
    bool? dayFirst,
  }) async {
    final runner = run;
    final messages = await _parseIn(runner, file.text, groupId, dayFirst);
    final before = _messages[groupId]?.keys.toSet() ?? {};
    final edits = await store.edits(groupId);
    final update = await _update(groupId, imported: messages);
    await _tellGroups();
    _syncReminders();
    return (
      added: update.added,
      changes: update.changes,
      missed: _missed(update, before, edits),
    );
  }

  static Future<List<ChatMessage>> _parseIn(
    Runner run,
    String text,
    String groupId,
    bool? dayFirst,
  ) => run(() => _parse(text, groupId, dayFirst).messages);

  /// An edit does not say what the student had read when making it. So a date
  /// in a message that is new here, but was sent before the student set one,
  /// is shown to them.
  static List<MissedDate> _missed(
    Update update,
    Set<String> before,
    List<StudentEdit> edits,
  ) {
    final missed = <MissedDate>[];
    for (final d in update.result.deadlines) {
      if (d.status != DeadlineStatus.open) continue;
      final own = d.history.lastIndexWhere(
        (h) => h.messageId.isEmpty && h.to == d.due,
      );
      if (own < 0 || !edits.any((e) => e is SetDate && e.due == d.due)) {
        continue;
      }
      for (final h in d.history) {
        final said = h.to;
        if (h.messageId.isEmpty ||
            before.contains(h.messageId) ||
            said == null ||
            said == d.due ||
            h.at.isAfter(d.history[own].at)) {
          continue;
        }
        missed.add((deadline: d, said: said, sender: h.sender));
      }
    }
    return missed;
  }
}
