/// Controls which direction clipboard content flows for this device.
enum SyncDirection {
  /// Send and receive (default).
  both,

  /// Only send local clips to peers; ignore incoming clips.
  sendOnly,

  /// Only apply incoming clips; never send local clips.
  receiveOnly,
}

SyncDirection syncDirectionFromString(String? value) {
  switch (value) {
    case 'send':
      return SyncDirection.sendOnly;
    case 'receive':
      return SyncDirection.receiveOnly;
    default:
      return SyncDirection.both;
  }
}

String syncDirectionToStringValue(SyncDirection direction) {
  switch (direction) {
    case SyncDirection.sendOnly:
      return 'send';
    case SyncDirection.receiveOnly:
      return 'receive';
    case SyncDirection.both:
      return 'both';
  }
}

/// Persisted application settings and this-device identity.
class AppSettings {
  /// Stable identifier for this device, generated once on first run.
  final String deviceId;

  /// Human-friendly name shown to peers (defaults to the Windows host name).
  String deviceName;

  /// Master switch: when false, no clipboard content is sent or applied.
  bool syncEnabled;

  /// Whether the app registers itself to launch on Windows login.
  bool startOnLogin;

  /// When true (and [startOnLogin] is on), the login launch starts hidden in
  /// the tray (silent autostart). Defaults to off.
  bool startMinimized;

  /// Android: keep a foreground service running so sync continues in the
  /// background. Defaults to on.
  bool runInBackground;

  /// Whether to show a notification when a clip is received from a peer.
  /// Off by default.
  bool showNotifications;

  /// Whether to play a sound when a clip is received from a peer.
  /// Off by default.
  bool playSound;

  /// Direction of clipboard sync. Defaults to [SyncDirection.both] ("off").
  SyncDirection syncDirection;

  /// Theme mode: 'system' (default), 'light' or 'dark'.
  String themeMode;

  /// TCP port used for the sync/pairing server and advertised over mDNS.
  int port;

  AppSettings({
    required this.deviceId,
    required this.deviceName,
    this.syncEnabled = true,
    this.startOnLogin = false,
    this.startMinimized = false,
    this.runInBackground = true,
    this.showNotifications = false,
    this.playSound = false,
    this.syncDirection = SyncDirection.both,
    this.themeMode = 'system',
    this.port = 47621,
  });

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'deviceName': deviceName,
        'syncEnabled': syncEnabled,
        'startOnLogin': startOnLogin,
        'startMinimized': startMinimized,
        'runInBackground': runInBackground,
        'showNotifications': showNotifications,
        'playSound': playSound,
        'syncDirection': syncDirectionToStringValue(syncDirection),
        'themeMode': themeMode,
        'port': port,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        deviceId: json['deviceId'] as String,
        deviceName: json['deviceName'] as String,
        syncEnabled: json['syncEnabled'] as bool? ?? true,
        startOnLogin: json['startOnLogin'] as bool? ?? false,
        startMinimized: json['startMinimized'] as bool? ?? false,
        runInBackground: json['runInBackground'] as bool? ?? true,
        showNotifications: json['showNotifications'] as bool? ?? false,
        playSound: json['playSound'] as bool? ?? false,
        syncDirection:
            syncDirectionFromString(json['syncDirection'] as String?),
        themeMode: json['themeMode'] as String? ?? 'system',
        port: json['port'] as int? ?? 47621,
      );
}
