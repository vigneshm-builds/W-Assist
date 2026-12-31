/// The notifications of all apps, kept by the phone once the student turned
/// that on (History.kt). No deadline is looked for in them.
library;

import 'package:flutter/foundation.dart';

import '../data/phone.dart';

/// What became of a notification. In the order of Past.kt.
enum PastState {
  waiting('Still waiting'),
  opened('Opened'),
  swept('Swept away, not opened'),
  takenBack('Removed by its app'),
  unknown('Gone while the app was off');

  final String label;
  const PastState(this.label);
}

/// Stands for a one-time code, which is never kept. As in MailNotice.kt.
const codeText = '\u0000code';

/// One message in a notification.
class Past {
  final int id;

  /// The same for all messages of one notification.
  final String tag;
  final String app;
  final String appName;
  final String title;
  final String text;
  final DateTime at;
  final PastState state;

  const Past({
    required this.id,
    required this.tag,
    required this.app,
    required this.appName,
    required this.title,
    required this.text,
    required this.at,
    required this.state,
  });

  factory Past.fromMap(Map<Object?, Object?> map) => Past(
    id: map['id']! as int,
    tag: map['tag']! as String,
    app: map['app']! as String,
    appName: map['label']! as String,
    title: map['title']! as String,
    text: map['text']! as String,
    at: DateTime.fromMillisecondsSinceEpoch(map['at']! as int),
    state: PastState.values[map['state']! as int],
  );

  bool get isCode => text == codeText;
  bool get isMissed => state == PastState.swept;

  String get words => isCode ? 'A one-time code, not kept' : text;
}

/// Messages that came in one notification in the same hour, the newest first.
class PastLine {
  final List<Past> all;

  const PastLine(this.all);

  Past get last => all.first;
}

/// [past], the newest first, as the lines of a list.
List<PastLine> linesOf(List<Past> past) {
  final lines = <PastLine>[];
  final open = <String, PastLine>{};
  for (final p in past) {
    final key = '${p.at.day} ${p.at.hour} ${p.state.index} ${p.title} ${p.tag}';
    final line = open[key];
    if (line != null) {
      line.all.add(p);
    } else {
      lines.add(open[key] = PastLine([p]));
    }
  }
  return lines;
}

/// The apps in [past], the one with the most first.
List<({String app, String name, List<Past> all})> appsOf(List<Past> past) {
  final apps = <String, List<Past>>{};
  for (final p in past) {
    (apps[p.app] ??= []).add(p);
  }
  return [
    for (final all in apps.values)
      (app: all.first.app, name: all.first.appName, all: all),
  ]..sort((a, b) => b.all.length.compareTo(a.all.length));
}

/// What the student chose. [first] is when the oldest came that is still kept.
typedef PastChoice = ({bool isOn, int days, Set<String> off, DateTime? first});

class PastBook extends ChangeNotifier {
  final Phone? _phone;
  final DateTime Function() _clock;

  PastBook(this._phone, this._clock);

  static const nothing = (
    isOn: false,
    days: 7,
    off: <String>{},
    first: null as DateTime?,
  );

  PastChoice get choice => _choice;
  PastChoice _choice = nothing;

  bool get isOn => _choice.isOn;

  /// The last day that was read, from its start.
  DateTime? get day => _day;
  DateTime? _day;

  /// Of [day], the newest first.
  List<Past> get all => _all;
  List<Past> _all = const [];

  bool _isGone = false;

  @override
  void dispose() {
    _isGone = true;
    super.dispose();
  }

  void _tell() {
    if (!_isGone) notifyListeners();
  }

  Future<void> load() async {
    _choice = await _phone?.pastChoice() ?? nothing;
    _tell();
  }

  var _asked = 0;

  /// Reads [day], or today.
  Future<void> show([DateTime? day]) async {
    final asked = ++_asked;
    await load();
    final from = _start(day ?? _clock());
    final all = isOn
        ? await _phone!.past(
            from,
            DateTime(from.year, from.month, from.day + 1),
          )
        : const <Past>[];
    // Another day was asked for since.
    if (asked != _asked) return;
    _day = from;
    _all = all;
    _tell();
  }

  static DateTime _start(DateTime at) => DateTime(at.year, at.month, at.day);

  /// Those of the last day that were swept away unopened after [since].
  Future<List<Past>> missed(DateTime? since) async {
    await load();
    if (!isOn) return const [];
    final now = _clock();
    final dayAgo = now.subtract(const Duration(days: 1));
    final from = since != null && since.isAfter(dayAgo) ? since : dayAgo;
    return [
      for (final p in await _phone!.past(
        from,
        now.add(const Duration(days: 1)),
      ))
        if (p.isMissed) p,
    ];
  }

  Future<List<Past>> find(String words) async =>
      await _phone?.findPast(words) ?? const [];

  Future<void> choose({bool? isOn, int? days, Set<String>? off}) async {
    await _phone?.setPastChoice(
      isOn: isOn ?? _choice.isOn,
      days: days ?? _choice.days,
      off: off ?? _choice.off,
    );
    await show(_day);
  }

  Future<void> delete(PastLine line) async {
    await _phone?.deletePast([for (final p in line.all) p.id]);
    await show(_day);
  }
}
