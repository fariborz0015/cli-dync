import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Platform-agnostic clipboard interface used by the sync engine.
///
/// Implementations watch the local clipboard, surface user-initiated changes,
/// and apply remote content while suppressing the echo their own writes would
/// otherwise produce.
abstract class ClipboardPort {
  /// Emits when the user (not us) changes the clipboard text.
  Stream<String> get onLocalText;

  /// Emits raw image bytes when the user copies an image. (Windows: CF_DIB.)
  Stream<Uint8List> get onLocalImage;

  /// Begins watching for clipboard changes.
  void start();

  /// Stops watching.
  Future<void> stop();

  /// Reads the current clipboard text, or null if none.
  Future<String?> readText();

  /// Writes [text] to the clipboard without re-emitting it on [onLocalText].
  void applyRemoteText(String text);

  /// Writes image [bytes] to the clipboard without re-emitting on
  /// [onLocalImage]. Implementations that do not support images may no-op.
  void applyRemoteImage(Uint8List bytes);

  void dispose();
}

/// Stable content hash used for loop-prevention and de-duplication across
/// platforms.
String clipHashBytes(List<int> bytes) => sha256.convert(bytes).toString();

String clipHashText(String text) => clipHashBytes(utf8.encode(text));
