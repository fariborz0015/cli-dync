import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_settings.dart';
import '../services/android_background.dart';
import '../services/sync_engine.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    final engine = context.read<SyncEngine>();
    _nameController = TextEditingController(text: engine.settings.deviceName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<SyncEngine>();
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
      children: [
        Text('Settings',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        _SettingsSection(
          icon: Icons.badge_outlined,
          title: 'This device',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Device name',
                        helperText: 'Shown to other devices on the network',
                        prefixIcon: Icon(Icons.computer),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: FilledButton(
                      onPressed: () {
                        engine.setDeviceName(_nameController.text);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Device name updated')),
                        );
                      },
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsSection(
          icon: Icons.tune,
          title: 'General',
          children: [
            if (!Platform.isAndroid) ...[
              SwitchListTile(
                secondary: const Icon(Icons.power_settings_new),
                title: const Text('Start on Windows login'),
                subtitle: const Text('Launch ClipSync automatically'),
                value: engine.settings.startOnLogin,
                onChanged: engine.setStartOnLogin,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              SwitchListTile(
                secondary: const Icon(Icons.bedtime_outlined),
                title: const Text('Start minimized to tray'),
                subtitle: const Text(
                    'On login, start silently in the tray (no window)'),
                value: engine.settings.startMinimized,
                onChanged: engine.settings.startOnLogin
                    ? engine.setStartMinimized
                    : null,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
            ],
            if (Platform.isAndroid) ...[
              SwitchListTile(
                secondary: const Icon(Icons.sync),
                title: const Text('Run in background'),
                subtitle:
                    const Text('Keep syncing when the app is in the background'),
                value: engine.settings.runInBackground,
                onChanged: (v) async {
                  await engine.setRunInBackground(v);
                  if (v) {
                    await AndroidBackground.startService();
                  } else {
                    await AndroidBackground.stopService();
                  }
                },
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.battery_saver_outlined),
                title: const Text('Battery optimization'),
                subtitle: const Text(
                    'Disable it for ClipSync to keep background sync reliable'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: AndroidBackground.openBatterySettings,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
            ],
            SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Show notification'),
              subtitle:
                  const Text('Show a message when a clip is received from a peer'),
              value: engine.settings.showNotifications,
              onChanged: engine.setShowNotifications,
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              secondary: const Icon(Icons.volume_up_outlined),
              title: const Text('Play sound'),
              subtitle:
                  const Text('Play a sound when a clip is received from a peer'),
              value: engine.settings.playSound,
              onChanged: engine.setPlaySound,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsSection(
          icon: Icons.swap_horiz,
          title: 'Sync direction',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<SyncDirection>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: SyncDirection.both,
                        label: Text('Two-way'),
                      ),
                      ButtonSegment(
                        value: SyncDirection.sendOnly,
                        label: Text('Send'),
                      ),
                      ButtonSegment(
                        value: SyncDirection.receiveOnly,
                        label: Text('Receive'),
                      ),
                    ],
                    selected: {engine.settings.syncDirection},
                    onSelectionChanged: (s) =>
                        engine.setSyncDirection(s.first),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _directionHint(engine.settings.syncDirection),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.outline),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsSection(
          icon: Icons.palette_outlined,
          title: 'Appearance',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'system',
                    icon: Icon(Icons.brightness_auto, size: 18),
                    label: Text('System'),
                  ),
                  ButtonSegment(
                    value: 'light',
                    icon: Icon(Icons.light_mode, size: 18),
                    label: Text('Light'),
                  ),
                  ButtonSegment(
                    value: 'dark',
                    icon: Icon(Icons.dark_mode, size: 18),
                    label: Text('Dark'),
                  ),
                ],
                selected: {engine.settings.themeMode},
                onSelectionChanged: (s) => engine.setThemeMode(s.first),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _SettingsSection(
          icon: Icons.info_outline,
          title: 'About',
          children: [
            _InfoTile(
              icon: Icons.lan_outlined,
              label: 'Listening port',
              value: '${engine.settings.port}',
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _InfoTile(
              icon: Icons.fingerprint,
              label: 'Device ID',
              value: engine.settings.deviceId,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Clipboard contents are end-to-end encrypted (ChaCha20-'
                  'Poly1305) and only shared with devices you have paired. '
                  'Windows may ask to allow network access on first run.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _directionHint(SyncDirection direction) {
  switch (direction) {
    case SyncDirection.both:
      return 'Send your clips to peers and apply clips you receive.';
    case SyncDirection.sendOnly:
      return 'Only send your clips to peers; incoming clips are ignored.';
    case SyncDirection.receiveOnly:
      return 'Only apply incoming clips; your clips are never sent.';
  }
}

class _SettingsSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Widget> children;
  const _SettingsSection({
    required this.icon,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        Card(child: Column(children: children)),
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.outline),
      title: Text(label),
      subtitle: SelectableText(
        value,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
    );
  }
}
