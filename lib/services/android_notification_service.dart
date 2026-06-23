import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Shows a minimal Android status-bar notification when a clip is received.
///
/// The notification is silent (no sound/vibration) because the optional pop
/// sound is controlled separately by the "Play sound" setting. A fixed id is
/// reused so a new clip replaces the previous notification instead of stacking.
class AndroidNotificationService {
  static const String _channelId = 'clip_received';
  static const String _channelName = 'Clipboard received';
  static const int _notificationId = 1001;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      settings: const InitializationSettings(android: android),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    _ready = true;
  }

  Future<void> show(String body) async {
    if (!_ready) await init();
    const details = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Notifies when a clip is received from a peer',
      importance: Importance.high,
      priority: Priority.high,
      playSound: false,
      enableVibration: false,
      onlyAlertOnce: true,
    );
    await _plugin.show(
      id: _notificationId,
      title: 'ClipSync',
      body: body,
      notificationDetails: const NotificationDetails(android: details),
    );
  }
}
