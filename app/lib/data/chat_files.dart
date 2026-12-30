import 'package:flutter/services.dart';

/// Of a photo, the [bytes] are the text that was read in it.
typedef RawFile = ({String name, Uint8List bytes, bool isPhoto});

/// Files the student picks here or shares from WhatsApp. The Android side
/// hands over only the chat text, never the media in a zip.
class ChatFiles {
  static const _channel = MethodChannel('radar/files');

  /// Called when a file is shared while the app is open.
  void onShared(void Function() listener) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'shared') listener();
      });

  /// Null when the student picked nothing.
  Future<RawFile?> pick() => _get('pick');

  /// The file the app was opened with, once.
  Future<RawFile?> shared() => _get('takeShared');

  /// Asks for a place and writes a file there. False when none was chosen.
  Future<bool> save(String name, Uint8List bytes) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': name,
        'bytes': bytes,
      }) ??
      false;

  /// Any file the student picks, or null.
  Future<Uint8List?> open() => _channel.invokeMethod<Uint8List>('open');

  Future<RawFile?> _get(String method) async {
    final file = await _channel.invokeMapMethod<String, Object?>(method);
    if (file == null) return null;
    return (
      name: file['name']! as String,
      bytes: file['bytes']! as Uint8List,
      isPhoto: file['isPhoto'] == true,
    );
  }
}
