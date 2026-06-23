import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:provider/provider.dart';
import 'package:system_theme/system_theme.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/android_background.dart';
import 'services/android_clipboard_service.dart';
import 'services/clipboard_port.dart';
import 'services/crypto_service.dart';
import 'services/discovery_service.dart';
import 'services/settings_store.dart';
import 'services/sync_engine.dart';
import 'services/transport_service.dart';
import 'services/windows_clipboard_service.dart';

bool get _isDesktop =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_isDesktop) {
    await windowManager.ensureInitialized();
  }

  // Follow the Windows / Material You accent color.
  SystemTheme.fallbackColor = const Color(0xFF2D6CDF);
  Color accent = const Color(0xFF2D6CDF);
  try {
    await SystemTheme.accentColor.load();
    accent = SystemTheme.accentColor.accent;
  } catch (_) {}

  final store = SettingsStore();
  await store.init();

  final ClipboardPort clipboard =
      Platform.isAndroid ? AndroidClipboardService() : WindowsClipboardService();

  final engine = SyncEngine(
    store: store,
    clipboard: clipboard,
    transport: TransportService(),
    discovery: DiscoveryService(),
    crypto: CryptoService(),
  );
  await engine.init();

  if (_isDesktop) {
    await _startDesktopShell(engine, args);
  } else if (Platform.isAndroid) {
    await _startAndroidShell(engine);
  }

  runApp(
    ChangeNotifierProvider<SyncEngine>.value(
      value: engine,
      child: ClipSyncApp(accentColor: accent),
    ),
  );
}

Future<void> _startDesktopShell(SyncEngine engine, List<String> args) async {
  final startMinimized = args.contains('--minimized');

  // Enable real desktop toast notifications (Telegram-style).
  await localNotifier.setup(
    appName: 'ClipSync',
    shortcutPolicy: ShortcutPolicy.requireCreate,
  );

  launchAtStartup.setup(
    appName: 'ClipSync',
    appPath: Platform.resolvedExecutable,
    args: engine.settings.startMinimized ? const ['--minimized'] : const [],
  );

  const windowOptions = WindowOptions(
    size: Size(960, 680),
    minimumSize: Size(720, 560),
    center: true,
    title: 'ClipSync',
    titleBarStyle: TitleBarStyle.hidden,
  );
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    if (startMinimized) {
      await windowManager.hide();
    } else {
      await windowManager.show();
      await windowManager.focus();
    }
  });
}

Future<void> _startAndroidShell(SyncEngine engine) async {
  AndroidBackground.init();
  await AndroidBackground.requestPermissions();
  if (engine.settings.runInBackground) {
    await AndroidBackground.startService();
  }
  await _wireShareIntake(engine);
}

/// Receives text shared via the Android share sheet ("Share -> ClipSync")
/// over a native method channel and sends it to peers.
Future<void> _wireShareIntake(SyncEngine engine) async {
  const channel = MethodChannel('clip_sync/share');
  channel.setMethodCallHandler((call) async {
    if (call.method == 'sharedText' && call.arguments is String) {
      await engine.sendText(call.arguments as String);
    }
  });
  try {
    final initial = await channel.invokeMethod<String>('getSharedText');
    if (initial != null && initial.isNotEmpty) {
      await engine.sendText(initial);
    }
  } catch (_) {}
}
