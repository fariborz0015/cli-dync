import 'dart:async';

import 'package:flutter/services.dart';

import 'clipboard_port.dart';

/// Android clipboard implementation of [ClipboardPort].
///
/// Reads/writes text through Flutter's [Clipboard]. Change detection uses a
/// native `OnPrimaryClipChangedListener` exposed over an [EventChannel]; that
/// listener only fires while the app is in the foreground (Android 10+ blocks
/// background clipboard reads), which matches the "auto-send while open" design.
///
/// Images are not supported in v1 ([applyRemoteImage] / [onLocalImage] no-op).
class AndroidClipboardService implements ClipboardPort {
  static const EventChannel _events =
      EventChannel('clip_sync/clipboard_events');

  final StreamController<String> _textController =
      StreamController<String>.broadcast();
  final StreamController<Uint8List> _imageController =
      StreamController<Uint8List>.broadcast();

  StreamSubscription<dynamic>? _sub;
  final Set<String> _suppress = <String>{};
  String? _lastText;

  @override
  Stream<String> get onLocalText => _textController.stream;

  @override
  Stream<Uint8List> get onLocalImage => _imageController.stream;

  @override
  void start() {
    _sub ??= _events.receiveBroadcastStream().listen((_) async {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text == null || text.isEmpty) return;
      final h = clipHashText(text);
      if (_suppress.remove(h)) return;
      if (text == _lastText) return;
      _lastText = text;
      _textController.add(text);
    }, onError: (_) {});
  }

  @override
  Future<String?> readText() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    return (text == null || text.isEmpty) ? null : text;
  }

  @override
  void applyRemoteText(String text) {
    _suppress.add(clipHashText(text));
    _lastText = text;
    Clipboard.setData(ClipboardData(text: text));
  }

  @override
  void applyRemoteImage(Uint8List bytes) {
    // Image sync is not supported on Android in v1.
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
