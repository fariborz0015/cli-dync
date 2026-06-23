import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:provider/provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../services/sound_service.dart';
import '../services/sync_engine.dart';
import 'devices_page.dart';
import 'pairing_dialog.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WindowListener, TrayListener {
  int _index = 0;
  late SyncEngine _engine;
  StreamSubscription<dynamic>? _pairingSub;
  StreamSubscription<String>? _notifySub;
  StreamSubscription<SyncEvent>? _eventsSub;
  final SoundService _sound = SoundService();
  LocalNotification? _toast;

  @override
  void initState() {
    super.initState();
    _engine = context.read<SyncEngine>();

    windowManager.addListener(this);
    windowManager.setPreventClose(true);

    trayManager.addListener(this);
    _initTray();

    _engine.addListener(_onEngineChanged);

    _pairingSub = _engine.incomingPairing.listen((session) async {
      _sound.playPairRequest();
      if (!mounted) return;
      await _showWindow();
      if (!mounted) return;
      showPairingDialog(context, _engine, session);
    });

    _notifySub = _engine.notifications.listen((message) {
      if (_engine.settings.playSound) _sound.playPop();
      if (_engine.settings.showNotifications) _showToast(message);
    });

    _eventsSub = _engine.events.listen((event) {
      switch (event.type) {
        case SyncEventType.paired:
          _sound.playSuccess();
          break;
        case SyncEventType.unpaired:
          _sound.playUnpair();
          if (event.notify) _showToast(event.message);
          break;
      }
    });
  }

  /// Shows a minimal OS desktop notification (appears even when the window is
  /// hidden/minimized to the tray). Reuses a single notification so repeated
  /// clips replace the previous toast instead of stacking.
  void _showToast(String message) {
    final toast = _toast ??= LocalNotification(title: 'ClipSync');
    toast.title = 'ClipSync';
    toast.body = message;
    // We play our own sound via the separate "Play sound" setting.
    toast.silent = true;
    toast.show();
  }

  @override
  void dispose() {
    _pairingSub?.cancel();
    _notifySub?.cancel();
    _eventsSub?.cancel();
    _toast?.destroy();
    _sound.dispose();
    _engine.removeListener(_onEngineChanged);
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  void _onEngineChanged() => _updateTrayMenu();

  Future<void> _initTray() async {
    await trayManager.setIcon('assets/tray_icon.ico');
    await _updateTrayMenu();
  }

  Future<void> _updateTrayMenu() async {
    final status = _engine.syncEnabled
        ? 'ClipSync - ${_engine.connectedCount} connected'
        : 'ClipSync - paused';
    await trayManager.setToolTip(status);
    final menu = Menu(items: [
      MenuItem(key: 'show', label: 'Show ClipSync'),
      MenuItem(
        key: 'toggle_sync',
        label: _engine.syncEnabled ? 'Pause sync' : 'Resume sync',
      ),
      MenuItem.separator(),
      MenuItem(key: 'exit', label: 'Quit'),
    ]);
    await trayManager.setContextMenu(menu);
  }

  Future<void> _showWindow() async {
    if (await windowManager.isMinimized()) {
      await windowManager.restore();
    }
    await windowManager.show();
    await windowManager.focus();
  }

  // --- Tray events --------------------------------------------------------

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        _showWindow();
        break;
      case 'toggle_sync':
        _engine.setSyncEnabled(!_engine.syncEnabled);
        break;
      case 'exit':
        _quit();
        break;
    }
  }

  // --- Window events ------------------------------------------------------

  @override
  void onWindowClose() async {
    if (await windowManager.isPreventClose()) {
      await windowManager.hide();
    }
  }

  @override
  void onWindowMinimize() async {
    await windowManager.hide();
  }

  Future<void> _quit() async {
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
    exit(0);
  }

  void _showHelp() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Image.asset('assets/app_icon.png', width: 40, height: 40),
        title: const Text('ClipSync'),
        content: const Text(
          'Securely sync your clipboard between Windows PCs on the same '
          'local network.\n\nVersion 1.0.0',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pages = const [DevicesPage(), SettingsPage()];

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: Column(
        children: [
          _TitleBar(brightness: theme.brightness),
          Expanded(
            child: Row(
              children: [
                _SideNav(
                  selectedIndex: _index,
                  onSelected: (i) => setState(() => _index = i),
                  onHelp: _showHelp,
                ),
                Container(width: 1, color: theme.colorScheme.outlineVariant),
                Expanded(
                  child: IndexedStack(index: _index, children: pages),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Windows 11 style custom title bar with the app brand and caption buttons.
class _TitleBar extends StatelessWidget {
  final Brightness brightness;
  const _TitleBar({required this.brightness});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: kWindowCaptionHeight + 8,
      child: WindowCaption(
        brightness: brightness,
        backgroundColor: Colors.transparent,
        title: Row(
          children: [
            Image.asset('assets/app_icon.png', width: 18, height: 18),
            const SizedBox(width: 10),
            Text(
              'ClipSync',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onHelp;

  const _SideNav({
    required this.selectedIndex,
    required this.onSelected,
    required this.onHelp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 188,
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NavItem(
            icon: Icons.devices_outlined,
            selectedIcon: Icons.devices,
            label: 'Devices',
            selected: selectedIndex == 0,
            onTap: () => onSelected(0),
          ),
          const SizedBox(height: 6),
          _NavItem(
            icon: Icons.settings_outlined,
            selectedIcon: Icons.settings,
            label: 'Settings',
            selected: selectedIndex == 1,
            onTap: () => onSelected(1),
          ),
          const Spacer(),
          _NavItem(
            icon: Icons.help_outline,
            selectedIcon: Icons.help,
            label: 'Help & Feedback',
            selected: false,
            onTap: onHelp,
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Text(
              'v1.0.0',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.surfaceContainerHigh : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? scheme.outlineVariant : Colors.transparent,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Icon(
                selected ? selectedIcon : icon,
                size: 20,
                color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color:
                        selected ? scheme.onSurface : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
