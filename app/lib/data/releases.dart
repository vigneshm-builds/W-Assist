/// The new versions of this app. Nothing else in the app uses the internet,
/// and nothing about the student is sent.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Why a new version could not be had, in words for the student.
class UpdateException implements Exception {
  final String message;

  const UpdateException(this.message);

  @override
  String toString() => message;
}

class NewVersion {
  /// Rises with every version.
  final int code;
  final String name;

  /// In bytes.
  final int size;
  final String sha256;

  /// What is new, one line each.
  final String notes;

  const NewVersion({
    required this.code,
    required this.name,
    required this.size,
    required this.sha256,
    required this.notes,
  });

  /// Throws when it is not what the release script writes.
  factory NewVersion.fromJson(Object? json) {
    if (json
        case {
          'code': final int code,
          'name': final String name,
          'size': final int size,
          'sha256': final String sha256,
          'notes': final String notes,
        }
        when _name.hasMatch(name) && _hash.hasMatch(sha256) && size > 0) {
      return NewVersion(
        code: code,
        name: name,
        size: size,
        sha256: sha256,
        notes: notes.trim(),
      );
    }
    throw const FormatException('not a version');
  }

  static final _name = RegExp(r'^\d+\.\d+\.\d+$');
  static final _hash = RegExp(r'^[0-9a-f]{64}$');

  Map<String, Object?> toJson() => {
    'code': code,
    'name': name,
    'size': size,
    'sha256': sha256,
    'notes': notes,
  };
}

class Releases {
  /// Where the releases of this app are, for everyone to see.
  static final home = Uri.parse(
    'https://github.com/Vignesh150606/W-Assist/releases/',
  );

  final Uri _home;

  /// How long to wait for an answer, and for the next part of a file.
  final Duration patience;

  Releases({Uri? home, this.patience = const Duration(seconds: 20)})
    : _home = home ?? Releases.home;

  static const _noAnswer = 'No answer from GitHub. Are you online?';

  static const _mostInfo = 64 * 1024;

  /// The newest version, or null when none was released yet.
  Future<NewVersion?> latest() =>
      _get('latest/download/update.json', (answer) async {
        final bytes = <int>[];
        await for (final part in answer.timeout(patience)) {
          bytes.addAll(part);
          if (bytes.length > _mostInfo) throw const FormatException('too long');
        }
        return NewVersion.fromJson(jsonDecode(utf8.decode(bytes)));
      });

  /// Loads [version] into [file], which is there only when it is whole.
  /// [onPart] is told how much is there, from 0 to 1.
  Future<void> load(
    NewVersion version,
    File file,
    void Function(double) onPart,
  ) async {
    final part = File('${file.path}.part');
    await file.parent.create(recursive: true);
    try {
      final isThere = await _get(
        'download/v${version.name}/DeadlineRadar.apk',
        (answer) async {
          final out = await part.open(mode: FileMode.write);
          var size = 0;
          try {
            await for (final bytes in answer.timeout(patience)) {
              size += bytes.length;
              if (size > version.size) throw const FormatException('too long');
              await out.writeFrom(bytes);
              onPart(size / version.size);
            }
          } finally {
            await out.close();
          }
          return true;
        },
      );
      if (isThere == null) {
        throw const UpdateException('This version is no longer there.');
      }
      if (!await isWhole(version, part)) {
        throw const UpdateException(
          'The download was damaged on its way. Try again.',
        );
      }
      await part.rename(file.path);
    } on FileSystemException {
      throw const UpdateException(
        'The download could not be stored. Is there enough space?',
      );
    } finally {
      if (part.existsSync()) await part.delete();
    }
  }

  static Future<bool> isWhole(NewVersion version, File file) async =>
      file.existsSync() &&
      file.lengthSync() == version.size &&
      '${await sha256.bind(file.openRead()).first}' == version.sha256;

  /// Null when there is nothing at [path].
  Future<T?> _get<T>(
    String path,
    Future<T> Function(HttpClientResponse) read,
  ) async {
    final client = HttpClient()..connectionTimeout = patience;
    try {
      final url = _home.resolve(path);
      final request = await client.getUrl(url).timeout(patience);
      final answer = await request.close().timeout(patience);
      final isSafe = answer.redirects.every(
        (r) => !r.location.hasScheme || r.location.scheme == url.scheme,
      );
      if (!isSafe) throw const FormatException('sent elsewhere');
      if (answer.statusCode == HttpStatus.notFound) return null;
      if (answer.statusCode != HttpStatus.ok) {
        throw UpdateException(
          'GitHub does not answer as it should (${answer.statusCode}). Try '
          'again later.',
        );
      }
      return await read(answer);
    } on FormatException {
      throw const UpdateException(
        'What came back is not a version of this app. Try again later.',
      );
    } on TimeoutException {
      throw const UpdateException(_noAnswer);
    } on IOException catch (e) {
      if (e is FileSystemException) rethrow;
      throw const UpdateException(_noAnswer);
    } finally {
      client.close(force: true);
    }
  }
}
