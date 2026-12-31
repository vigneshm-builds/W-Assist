/// Finds, announces, loads and installs a new version of this app.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/alerts.dart';
import '../data/phone.dart';
import '../data/radar_store.dart';
import '../data/releases.dart';
import 'notices.dart';
import 'reminders.dart';

class Updates extends ChangeNotifier {
  final RadarStore _store;
  final Phone _phone;
  final Releases _releases;
  final DateTime Function() _clock;

  Updates({
    required this._store,
    required this._phone,
    Releases? releases,
    this._clock = DateTime.now,
  }) : _releases = releases ?? Releases();

  /// A little less than the pause between two looks in the background.
  static const _pause = Duration(minutes: 25);

  /// So that coming back from another page of the phone does not ask again.
  static const _shortPause = Duration(minutes: 1);

  /// This version of the app.
  String get name => _own?.name ?? '';
  AppVersion? _own;

  /// The newer version, or null.
  NewVersion? get found => _found;
  NewVersion? _found;

  /// Whether the student wants the app to look by itself.
  bool get isOn => _isOn;
  bool _isOn = true;

  bool get isPutOff => _putOff == _found?.code;
  int? _putOff;

  /// From 0 to 1 while a version is being loaded.
  double? get part => _part;
  double? _part;

  /// Whether [found] is on the phone and can be installed.
  bool get isLoaded => _isLoaded;
  bool _isLoaded = false;

  bool get isLooking => _isLooking;
  bool _isLooking = false;

  File get _file => File('${_own!.folder}/DeadlineRadar.apk');

  Future<void>? _started;

  Future<void> _start() => _started ??= () async {
    _own = await _phone.version();
    _isOn = await _store.setting('updates-off') != true;
    _putOff = await _store.setting('update-later') as int?;
    if (await _store.setting('update') case final known?) {
      await _take(NewVersion.fromJson(known));
    }
    if (_found == null && _file.existsSync()) await _file.delete();
    notifyListeners();
  }();

  Future<void> _take(NewVersion? version) async {
    _found = version != null && version.code > _own!.code ? version : null;
    _isLoaded = _found != null && await Releases.isWhole(_found!, _file);
  }

  /// Looks each time the student [isOpened] the app, and from time to time
  /// while it is closed.
  Future<void> open({bool isOpened = false}) async {
    try {
      await _start();
      if (!_isOn) return;
      // "Later" may have been pressed on the notification.
      _putOff = await _store.setting('update-later') as int?;
      final last = await _store.setting('update-asked') as int? ?? 0;
      final since = _clock().millisecondsSinceEpoch - last;
      final pause = isOpened ? _shortPause : _pause;
      if (since >= 0 && since < pause.inMilliseconds) return;
      await look();
    } catch (_) {
      // It tries again next time. Only who asks is told why.
    }
  }

  /// Looks for a new version and says so, while the app is not looked at. Gives
  /// up when [until] is done, for the student must not wait for the internet.
  Future<void> lookAndTell(Alerts alerts, {Future<void>? until}) async {
    var isOver = false;
    Future<void> work() async {
      try {
        await open();
        if (!isOver) await tell(alerts);
      } catch (_) {
        // Told the next time.
      }
    }

    await Future.any([work(), ?until]);
    isOver = true;
  }

  static final _noticeId = noticeId(NoticeKind.update, 'update');

  /// Says that a new version is there, once for each.
  Future<void> tell(Alerts alerts) async {
    await _start();
    final told = await _store.setting('update-told') as int?;
    final version = _found;
    if (version == null) {
      if (told == null) return;
      // It was installed. The notification may still be there.
      await alerts.cancel(_noticeId);
      return _store.setSetting('update-told', null);
    }
    if (!_isOn || isPutOff || told == version.code) return;
    if (!await alerts.isAllowed()) return;
    final news = version.notes.split('\n').first;
    await alerts.showNotice(
      Notice(
        id: _noticeId,
        kind: NoticeKind.update,
        title: 'Version ${version.name} of Deadline Radar is here',
        body: news.isEmpty ? 'Tap to see what is new.' : news,
        payload: {'open': 'update', 'update': version.code},
      ),
    );
    await _store.setSetting('update-told', version.code);
  }

  /// Looks now. Throws an [UpdateException] when it cannot.
  Future<void> look() async {
    await _start();
    if (_isLooking || _part != null) return;
    _isLooking = true;
    notifyListeners();
    try {
      final version = await _releases.latest();
      await _take(version);
      await _store.setSetting('update', _found?.toJson());
      await _store.setSetting('update-asked', _clock().millisecondsSinceEpoch);
    } finally {
      _isLooking = false;
      notifyListeners();
    }
  }

  Future<void> setOn(bool isOn) async {
    _isOn = isOn;
    notifyListeners();
    await _store.setSetting('updates-off', !isOn);
  }

  /// Says no more about [found], but still has it in the settings.
  Future<void> putOff() async {
    _putOff = _found?.code;
    notifyListeners();
    await _store.setSetting('update-later', _putOff);
  }

  /// Throws an [UpdateException] when it cannot.
  Future<void> load() async {
    final version = _found;
    if (version == null || _part != null) return;
    _part = 0;
    notifyListeners();
    try {
      await _releases.load(version, _file, (part) {
        // Not for each of thousands of parts.
        if (part < 1 && part - _part! < 0.01) return;
        _part = part;
        notifyListeners();
      });
      _isLoaded = true;
    } finally {
      _part = null;
      notifyListeners();
    }
  }

  /// Hands the loaded version to Android, which asks the student.
  Future<InstallStep> install() async {
    if (!await Releases.isWhole(_found!, _file)) {
      _isLoaded = false;
      notifyListeners();
      return InstallStep.refused;
    }
    return _phone.install(_file.path);
  }
}
