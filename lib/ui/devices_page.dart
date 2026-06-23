import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../services/sync_engine.dart';
import 'pairing_dialog.dart';

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<SyncEngine>();
    final paired = engine.pairedDevices;
    final discovered = engine.discoveredUnpaired;

    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      children: [
        _Hero(engine: engine),
        const SizedBox(height: 28),
        const _SectionTitle('Paired devices'),
        const SizedBox(height: 12),
        if (paired.isEmpty)
          const _InfoCard(
            icon: Icons.link_off,
            title: 'No paired devices yet',
            subtitle:
                'Pair a device discovered below to start syncing clipboards.',
          )
        else
          ...paired.map((d) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _PairedCard(engine: engine, device: d),
              )),
        const SizedBox(height: 28),
        const _SectionTitle('Discovered on this network'),
        const SizedBox(height: 12),
        if (discovered.isEmpty)
          const _SearchingCard()
        else
          ...discovered.map((d) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _DiscoveredCard(engine: engine, device: d),
              )),
        const SizedBox(height: 28),
        const _SecureFooter(),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  final SyncEngine engine;
  const _Hero({required this.engine});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = engine.syncEnabled;
    final connected = engine.connectedCount;

    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.content_paste_go, color: scheme.primary, size: 26),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Clipboard Sync',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                on
                    ? (connected > 0
                        ? '$connected device${connected == 1 ? '' : 's'} connected'
                        : 'Waiting for devices to connect')
                    : 'Sync is paused',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: on ? scheme.primary : scheme.outline,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(value: on, onChanged: engine.setSyncEnabled),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
    );
  }
}

class _DeviceAvatar extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool circle;
  const _DeviceAvatar({
    required this.icon,
    required this.color,
    this.circle = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }
}

class _PairedCard extends StatelessWidget {
  final SyncEngine engine;
  final DeviceView device;
  const _PairedCard({required this.engine, required this.device});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final Color dot;
    final String status;
    if (device.connected) {
      dot = const Color(0xFF3FB950);
      status = 'Connected';
    } else if (device.online) {
      dot = const Color(0xFFD29922);
      status = 'Connecting';
    } else {
      dot = scheme.outline;
      status = 'Offline';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            _DeviceAvatar(icon: Icons.computer, color: scheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration:
                            BoxDecoration(color: dot, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        status,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => _confirmUnpair(context),
              style: TextButton.styleFrom(
                backgroundColor: scheme.surfaceContainerHigh,
                foregroundColor: scheme.onSurface,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              icon: const Icon(Icons.link_off, size: 18),
              label: const Text('Unpair'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmUnpair(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.link_off),
        title: Text('Unpair ${device.name}?'),
        content: const Text(
            'This device will no longer sync clipboard with you until you '
            'pair again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await engine.unpair(device.id);
    }
  }
}

class _DiscoveredCard extends StatefulWidget {
  final SyncEngine engine;
  final DeviceView device;
  const _DiscoveredCard({required this.engine, required this.device});

  @override
  State<_DiscoveredCard> createState() => _DiscoveredCardState();
}

class _DiscoveredCardState extends State<_DiscoveredCard> {
  bool _pairing = false;

  Future<void> _pair() async {
    final discovered = widget.engine.discoveredById(widget.device.id);
    if (discovered == null) return;
    setState(() => _pairing = true);
    try {
      final session = await widget.engine.startPairing(discovered);
      if (!mounted) return;
      if (!Platform.isAndroid && !Platform.isIOS) {
        await windowManager.show();
        await windowManager.focus();
        if (!mounted) return;
      }
      await showPairingDialog(context, widget.engine, session);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not reach ${widget.device.name}.')),
      );
    } finally {
      if (mounted) setState(() => _pairing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            _DeviceAvatar(
              icon: Icons.computer_outlined,
              color: scheme.primary,
              circle: true,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.device.name,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${widget.device.host}:${widget.device.port}',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
            ),
            _pairing
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : FilledButton.icon(
                    onPressed: _pair,
                    icon: const Icon(Icons.add_link, size: 18),
                    label: const Text('Pair'),
                  ),
          ],
        ),
      ),
    );
  }
}

class _SearchingCard extends StatelessWidget {
  const _SearchingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 20, 16),
        child: Row(
          children: [
            _DeviceAvatar(
              icon: Icons.search,
              color: scheme.primary,
              circle: true,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Searching for other ClipSync devices...',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Make sure they are running on the same Wi-Fi/LAN.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _AnimatedDots(color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

class _AnimatedDots extends StatefulWidget {
  final Color color;
  const _AnimatedDots({required this.color});

  @override
  State<_AnimatedDots> createState() => _AnimatedDotsState();
}

class _AnimatedDotsState extends State<_AnimatedDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_controller.value - i * 0.2) % 1.0;
            final t = (phase < 0.5) ? phase * 2 : (1 - phase) * 2;
            final opacity = 0.3 + 0.7 * t.clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: opacity),
                  shape: BoxShape.circle,
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _SecureFooter extends StatelessWidget {
  const _SecureFooter();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Row(
        children: [
          _DeviceAvatar(icon: Icons.shield_outlined, color: scheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Secure & private',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'All clipboard data is transferred securely over your local '
                  'network.\nNothing is stored on any server.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            height: 64,
            child: CustomPaint(
              painter: _LockArtPainter(scheme.primary),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small decorative "secure lock" illustration with a dotted backdrop.
class _LockArtPainter extends CustomPainter {
  final Color color;
  _LockArtPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()..color = color.withValues(alpha: 0.22);
    const spacing = 11.0;
    for (double y = 4; y < size.height; y += spacing) {
      for (double x = 2; x < size.width - 30; x += spacing) {
        canvas.drawCircle(Offset(x, y), 1.4, dotPaint);
      }
    }

    final cx = size.width - 26.0;
    final cy = size.height / 2;

    final bodyPaint = Paint()..color = color.withValues(alpha: 0.18);
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    // Shackle.
    final shackleRect = Rect.fromCircle(
      center: Offset(cx, cy - 10),
      radius: 9,
    );
    canvas.drawArc(shackleRect, 3.14, 3.14, false, strokePaint);

    // Body.
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 6), width: 30, height: 24),
      const Radius.circular(6),
    );
    canvas.drawRRect(bodyRect, bodyPaint);
    canvas.drawRRect(bodyRect, strokePaint);

    // Keyhole.
    final keyholePaint = Paint()..color = color;
    canvas.drawCircle(Offset(cx, cy + 3), 2.4, keyholePaint);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy + 8), width: 2.2, height: 6),
      keyholePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _LockArtPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          _DeviceAvatar(icon: icon, color: scheme.outline, circle: true),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.outline)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
