/// Finds, loads and installs a new version of this app.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/phone.dart';
import '../data/radar_store.dart';
import '../data/releases.dart';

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

  static const _pause = Duration(hours: 20);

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

  /// Called when the app is opened. Looks at most once a day.
  Future<void> open() async {
    try {
      await _start();
      if (!_isOn) return;
      final last = await _store.setting('update-asked') as int? ?? 0;
      final since = _clock().millisecondsSinceEpoch - last;
      if (since >= 0 && since < _pause.inMilliseconds) return;
      await look();
    } catch (_) {
      // Tomorrow is another day. Only who asks is told why.
    }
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
