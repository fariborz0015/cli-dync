import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';

import '../../services/android_notification_service.dart';
import '../../services/sound_service.dart';
import '../../services/sync_engine.dart';
import '../devices_page.dart';
import '../pairing_dialog.dart';
import '../settings_page.dart';

/// Mobile (Android) shell: bottom navigation, a "Send clipboard" action, and
/// back-to-minimize so closing the app keeps the background service running.
class HomeMobile extends StatefulWidget {
  const HomeMobile({super.key});

  @override
  State<HomeMobile> createState() => _HomeMobileState();
}

class _HomeMobileState extends State<HomeMobile> {
  int _index = 0;
  late SyncEngine _engine;
  StreamSubscription<dynamic>? _pairingSub;
  StreamSubscription<String>? _notifySub;
  StreamSubscription<SyncEvent>? _eventsSub;
  final SoundService _sound = SoundService();
  final AndroidNotificationService _notifier = AndroidNotificationService();

  @override
  void initState() {
    super.initState();
    _engine = context.read<SyncEngine>();
    _notifier.init();

    _pairingSub = _engine.incomingPairing.listen((session) {
      _sound.playPairRequest();
      if (!mounted) return;
      showPairingDialog(context, _engine, session);
    });

    _notifySub = _engine.notifications.listen((message) {
      if (_engine.settings.playSound) _sound.playPop();
      if (_engine.settings.showNotifications) _notifier.show(message);
    });

    _eventsSub = _engine.events.listen((event) {
      switch (event.type) {
        case SyncEventType.paired:
          _sound.playSuccess();
          break;
        case SyncEventType.unpaired:
          _sound.playUnpair();
          if (event.notify) _notifier.show(event.message);
          break;
      }
    });
  }

  @override
  void dispose() {
    _pairingSub?.cancel();
    _notifySub?.cancel();
    _eventsSub?.cancel();
    _sound.dispose();
    super.dispose();
  }

  Future<void> _sendNow() async {
    final ok = await _engine.sendCurrentClipboard();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Clipboard sent' : 'Clipboard is empty'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const pages = [DevicesPage(), SettingsPage()];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Send the app to the background instead of destroying it, so the
        // foreground service keeps syncing.
        FlutterForegroundTask.minimizeApp();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_index == 0 ? 'ClipSync' : 'Settings'),
          centerTitle: false,
        ),
        body: pages[_index],
        floatingActionButton: _index == 0
            ? FloatingActionButton.extended(
                onPressed: _sendNow,
                icon: const Icon(Icons.send),
                label: const Text('Send clipboard'),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.devices_outlined),
              selectedIcon: Icon(Icons.devices),
              label: 'Devices',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
