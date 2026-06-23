import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Thin wrapper around [FlutterForegroundTask] used to keep the (main-isolate)
/// sync engine alive while the app is in the background.
///
/// No Dart task callback is used: the service exists purely to raise the
/// process priority and hold wake/wifi locks while showing the required
/// persistent notification.
class AndroidBackground {
  static bool _initialized = false;

  static void init() {
    if (_initialized) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'clip_sync_sync',
        channelName: 'Clipboard Sync',
        channelDescription:
            'Keeps ClipSync syncing with your devices in the background.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
        allowAutoRestart: true,
      ),
    );
    _initialized = true;
  }

  static Future<void> requestPermissions() async {
    final permission = await FlutterForegroundTask.checkNotificationPermission();
    if (permission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
  }

  static Future<void> startService() async {
    if (await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.startService(
      serviceId: 4471,
      serviceTypes: const [ForegroundServiceTypes.dataSync],
      notificationTitle: 'ClipSync',
      notificationText: 'Syncing clipboard on your network',
    );
  }

  static Future<void> stopService() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }

  static Future<void> openBatterySettings() =>
      FlutterForegroundTask.openIgnoreBatteryOptimizationSettings();
}
