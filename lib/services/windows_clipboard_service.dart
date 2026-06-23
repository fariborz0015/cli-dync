import 'dart:async';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32_clipboard/win32_clipboard.dart' as win;

import 'clipboard_port.dart';
import 'clipboard_watcher.dart';

/// Windows clipboard implementation of [ClipboardPort].
///
/// A single [watchClipboard] listener feeds both text and image handling, so we
/// never register two listener windows (which would collide on the window-class
/// name and silently break one of them).
///
/// Images are handled as raw `CF_DIB` bytes. Both ends are Windows, so the DIB
/// is transported as-is and written straight back to the clipboard - no image
/// re-encoding needed.
class WindowsClipboardService implements ClipboardPort {
  /// CF_DIB clipboard format id.
  static const win.ClipboardFormat _dibFormat =
      win.ClipboardFormat(8, 'CF_DIB');

  final StreamController<String> _textController =
      StreamController<String>.broadcast();
  final StreamController<Uint8List> _imageController =
      StreamController<Uint8List>.broadcast();

  StreamSubscription<void>? _sub;
  final Set<String> _suppress = <String>{};

  @override
  Stream<String> get onLocalText => _textController.stream;

  @override
  Stream<Uint8List> get onLocalImage => _imageController.stream;

  @override
  void start() {
    _sub ??= watchClipboard().listen((_) => _onClipboardChanged());
  }

  void _onClipboardChanged() {
    // Prefer text; only treat as image when no text is present.
    if (win.Clipboard.hasText) {
      final text = win.Clipboard.getText();
      if (text != null && text.isNotEmpty) {
        final h = clipHashText(text);
        if (_suppress.remove(h)) return;
        _textController.add(text);
        return;
      }
    }

    if (win.Clipboard.hasFormat(_dibFormat)) {
      final data = win.Clipboard.getData(_dibFormat);
      if (data is win.PointerData) {
        final bytes = _copyAndFree(data);
        if (bytes != null && bytes.isNotEmpty) {
          final h = clipHashBytes(bytes);
          if (_suppress.remove(h)) return;
          _imageController.add(bytes);
        }
      }
    }
  }

  Uint8List? _copyAndFree(win.PointerData data) {
    try {
      return Uint8List.fromList(
        data.pointer.asTypedList(data.lengthInBytes),
      );
    } catch (_) {
      return null;
    } finally {
      malloc.free(data.pointer);
    }
  }

  @override
  Future<String?> readText() async =>
      win.Clipboard.hasText ? win.Clipboard.getText() : null;

  @override
  void applyRemoteText(String text) {
    _suppress.add(clipHashText(text));
    win.Clipboard.setText(text);
  }

  @override
  void applyRemoteImage(Uint8List bytes) {
    _suppress.add(clipHashBytes(bytes));
    final ptr = malloc<Uint8>(bytes.length);
    try {
      ptr.asTypedList(bytes.length).setAll(0, bytes);
      win.Clipboard.setData(win.PointerData(ptr, bytes.length, _dibFormat));
    } finally {
      malloc.free(ptr);
    }
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _textController.close();
    _imageController.close();
  }
}
