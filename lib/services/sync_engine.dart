import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';

import '../models/app_settings.dart';
import '../models/clip_message.dart';
import '../models/device.dart';
import 'clipboard_port.dart';
import 'crypto_service.dart';
import 'discovery_service.dart';
import 'pairing_service.dart';
import 'protocol.dart';
import 'settings_store.dart';
import 'transport_service.dart';

/// A combined view of a device for the UI, merging paired state with live
/// discovery and connection state.
class DeviceView {
  final String id;
  final String name;
  final bool paired;
  final bool online;
  final bool connected;
  final String? host;
  final int? port;

  DeviceView({
    required this.id,
    required this.name,
    required this.paired,
    required this.online,
    required this.connected,
    this.host,
    this.port,
  });
}

class _PeerConn {
  final FramedConnection conn;
  final StreamSubscription<dynamic> sub;
  _PeerConn(this.conn, this.sub);
}

/// A non-clipboard lifecycle event the UI turns into a sound (and sometimes a
/// notification): a successful pairing, or an unpairing.
enum SyncEventType { paired, unpaired }

class SyncEvent {
  final SyncEventType type;
  final String message;

  /// Whether the UI should also surface a visible notification for this event.
  final bool notify;

  SyncEvent(this.type, this.message, {this.notify = false});
}

/// Orchestrates discovery, transport, pairing, encryption and the clipboard.
/// Exposes reactive state to the UI via [ChangeNotifier].
class SyncEngine extends ChangeNotifier {
  final SettingsStore store;
  final ClipboardPort clipboard;
  final TransportService transport;
  final DiscoveryService discovery;
  final CryptoService crypto;

  late PairingService _pairing;
  late AppSettings settings;

  final Map<String, PairedDevice> _paired = {};
  final Map<String, List<int>> _keys = {};
  final Map<String, DiscoveredDevice> _discovered = {};
  final Map<String, _PeerConn> _connections = {};

  final StreamController<PairingSession> _incomingPairing =
      StreamController<PairingSession>.broadcast();
  final StreamController<String> _notifications =
      StreamController<String>.broadcast();
  final StreamController<SyncEvent> _events =
      StreamController<SyncEvent>.broadcast();

  String? _lastAppliedHash;
  Timer? _reconnectTimer;
  int _serverPort = 0;

  /// Incoming pairing requests from peers; the UI shows a PIN dialog for these.
  Stream<PairingSession> get incomingPairing => _incomingPairing.stream;

  /// Human-readable notifications (e.g. "Received clipboard from X").
  Stream<String> get notifications => _notifications.stream;

  /// Pairing/unpairing lifecycle events (for sounds and notifications).
  Stream<SyncEvent> get events => _events.stream;

  SyncEngine({
    required this.store,
    required this.clipboard,
    required this.transport,
    required this.discovery,
    required this.crypto,
  });

  bool get syncEnabled => settings.syncEnabled;
  int get connectedCount => _connections.length;

  Future<void> init() async {
    settings = await store.loadSettings();
    _pairing = PairingService(
      crypto: crypto,
      selfId: settings.deviceId,
      selfName: settings.deviceName,
    );

    for (final d in await store.loadDevices()) {
      _paired[d.id] = d;
      final key = await store.loadPeerKey(d.id);
      if (key != null) _keys[d.id] = key;
    }

    clipboard.start();
    clipboard.onLocalText.listen(_onLocalText);
    clipboard.onLocalImage.listen(_onLocalImage);

    _serverPort = await transport.startServer(settings.port);
    transport.onConnection.listen(_onInboundConnection);

    await discovery.register(
      deviceId: settings.deviceId,
      name: settings.deviceName,
      port: _serverPort,
    );
    await discovery.startDiscovery();
    discovery.onFound.listen(_onDiscovered);
    discovery.onLost.listen(_onLost);

    _reconnectTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _reconnectAll(),
    );

    notifyListeners();
  }

  // --- Discovery handling -------------------------------------------------

  void _onDiscovered(DiscoveredDevice device) {
    _discovered[device.id] = device;
    final paired = _paired[device.id];
    if (paired != null) {
      paired.host = device.host;
      paired.port = device.port;
      // Keep the stored name in sync when a peer renames itself.
      paired.name = device.name;
      store.saveDevices(_paired.values.toList());
      _maybeConnect(device.id);
    }
    notifyListeners();
  }

  void _onLost(String id) {
    _discovered.remove(id);
    notifyListeners();
  }

  void _reconnectAll() {
    for (final id in _paired.keys) {
      _maybeConnect(id);
    }
  }

  /// Connection de-duplication: only the device with the smaller id dials, the
  /// other waits for the inbound ident. This guarantees a single connection.
  void _maybeConnect(String peerId) {
    final device = _paired[peerId];
    if (device == null) return;
    if (_connections.containsKey(peerId)) return;
    if (device.host == null || device.port == null) return;
    if (settings.deviceId.compareTo(peerId) < 0) {
      _connectForSync(device);
    }
  }

  Future<void> _connectForSync(PairedDevice device) async {
    if (_connections.containsKey(device.id)) return;
    try {
      final conn = await transport.connect(device.host!, device.port!);
      conn.send(Msg.encode({'t': Msg.ident, 'id': settings.deviceId}));
      late StreamSubscription<dynamic> sub;
      sub = conn.frames.listen(
        (frame) => _onPeerFrame(device.id, frame),
        onError: (_) => _dropConnection(device.id),
        onDone: () => _dropConnection(device.id),
      );
      _registerConnection(device.id, conn, sub);
    } catch (_) {
      // Peer not accepting yet; the periodic timer will retry.
    }
  }

  // --- Inbound connections ------------------------------------------------

  void _onInboundConnection(FramedConnection conn) {
    late StreamSubscription<dynamic> sub;
    var identified = false;
    String? peerId;

    sub = conn.frames.listen((frame) async {
      Map<String, dynamic> map;
      try {
        map = Msg.decode(frame);
      } catch (_) {
        return;
      }

      switch (map['t']) {
        case Msg.hello:
          await sub.cancel();
          final session = await _pairing.respond(conn, map);
          _incomingPairing.add(session);
          // Give the ack time to flush, then close the pairing socket.
          Future.delayed(const Duration(seconds: 1), conn.close);
          break;
        case Msg.ident:
          peerId = map['id'] as String?;
          if (peerId != null && _keys.containsKey(peerId)) {
            identified = true;
            _registerConnection(peerId!, conn, sub);
          } else {
            await sub.cancel();
            conn.close();
          }
          break;
        case Msg.clip:
          if (identified && peerId != null) {
            await _handleClip(peerId!, map);
          }
          break;
        case Msg.unpair:
          if (identified && peerId != null) {
            _handleRemoteUnpair(peerId!);
          }
          break;
      }
    }, onError: (_) => conn.close());
  }

  void _onPeerFrame(String peerId, frame) async {
    Map<String, dynamic> map;
    try {
      map = Msg.decode(frame);
    } catch (_) {
      return;
    }
    if (map['t'] == Msg.clip) {
      await _handleClip(peerId, map);
    } else if (map['t'] == Msg.unpair) {
      _handleRemoteUnpair(peerId);
    }
  }

  /// A peer told us it removed the pairing: mirror it locally so both sides stay
  /// in sync, and surface a notification.
  void _handleRemoteUnpair(String peerId) {
    final name = _paired[peerId]?.name ?? peerId;
    _dropConnection(peerId);
    _paired.remove(peerId);
    _keys.remove(peerId);
    store.saveDevices(_paired.values.toList());
    store.deletePeerKey(peerId);
    _events.add(SyncEvent(
      SyncEventType.unpaired,
      '$name unpaired from you',
      notify: true,
    ));
    notifyListeners();
  }

  void _registerConnection(
    String peerId,
    FramedConnection conn,
    StreamSubscription<dynamic> sub,
  ) {
    final existing = _connections[peerId];
    if (existing != null) {
      // Already connected: keep the older connection, drop the new one.
      sub.cancel();
      conn.close();
      return;
    }
    _connections[peerId] = _PeerConn(conn, sub);
    notifyListeners();
  }

  void _dropConnection(String peerId) {
    final peer = _connections.remove(peerId);
    if (peer != null) {
      peer.sub.cancel();
      peer.conn.close();
      notifyListeners();
    }
  }

  // --- Clipboard flow -----------------------------------------------------

  /// Largest image (raw CF_DIB) we will send over the LAN.
  static const int _maxImageBytes = 16 * 1024 * 1024;

  bool get _canSend =>
      settings.syncEnabled && settings.syncDirection != SyncDirection.receiveOnly;

  bool get _canReceive =>
      settings.syncEnabled && settings.syncDirection != SyncDirection.sendOnly;

  void _onLocalText(String text) {
    if (!_canSend) return;
    _broadcast(ClipMessage(
      format: 'text',
      data: text,
      hash: clipHashText(text),
      ts: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  void _onLocalImage(Uint8List dib) {
    if (!_canSend) return;
    if (dib.length > _maxImageBytes) return; // Too large for LAN transfer.
    _broadcast(ClipMessage(
      format: 'image',
      data: base64Encode(dib),
      hash: clipHashBytes(dib),
      ts: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  Future<void> _broadcast(ClipMessage msg) async {
    if (_connections.isEmpty) return;
    final plain = utf8.encode(jsonEncode(msg.toJson()));
    for (final entry in _connections.entries) {
      final key = _keys[entry.key];
      if (key == null) continue;
      try {
        final enc = await crypto.encrypt(plain, key);
        entry.value.conn
            .send(Msg.encode({'t': Msg.clip, 'p': base64Encode(enc)}));
      } catch (_) {
        // Ignore send failures for an individual peer.
      }
    }
  }

  Future<void> _handleClip(String peerId, Map<String, dynamic> map) async {
    if (!_canReceive) return;
    final key = _keys[peerId];
    if (key == null) return;
    final payload = map['p'];
    if (payload is! String) return;

    List<int> plain;
    try {
      plain = await crypto.decrypt(base64Decode(payload), key);
    } catch (_) {
      return; // Bad auth tag / wrong key: drop the packet.
    }

    ClipMessage msg;
    try {
      msg = ClipMessage.fromJson(
          jsonDecode(utf8.decode(plain)) as Map<String, dynamic>);
    } catch (_) {
      return;
    }
    if (msg.data.isEmpty) return;
    if (msg.hash == _lastAppliedHash) return;
    _lastAppliedHash = msg.hash;

    final name = _paired[peerId]?.name ?? peerId;
    switch (msg.format) {
      case 'text':
        clipboard.applyRemoteText(msg.data);
        _notify('Received clipboard from $name');
        break;
      case 'image':
        try {
          clipboard.applyRemoteImage(base64Decode(msg.data));
          _notify('Received image from $name');
        } catch (_) {
          // Malformed image payload: ignore.
        }
        break;
    }
  }

  void _notify(String message) {
    // Always emit; the UI decides whether to show a notification and/or play a
    // sound based on the user's settings.
    _notifications.add(message);
  }

  /// Explicitly sends [text] to all connected peers (manual action / share
  /// sheet). Honors the master sync switch but ignores the auto-send direction,
  /// since this is a deliberate user action.
  Future<void> sendText(String text) async {
    if (!settings.syncEnabled || text.isEmpty) return;
    await _broadcast(ClipMessage(
      format: 'text',
      data: text,
      hash: clipHashText(text),
      ts: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  /// Reads the current clipboard text and sends it (manual "Send clipboard").
  Future<bool> sendCurrentClipboard() async {
    final text = await clipboard.readText();
    if (text == null || text.isEmpty) return false;
    await sendText(text);
    return true;
  }

  // --- Pairing ------------------------------------------------------------

  Future<PairingSession> startPairing(DiscoveredDevice device) async {
    final conn = await transport.connect(device.host, device.port);
    try {
      return await _pairing.initiate(
        conn,
        host: device.host,
        port: device.port,
      );
    } finally {
      Future.delayed(const Duration(milliseconds: 400), conn.close);
    }
  }

  Future<void> confirmPairing(PairingSession session) async {
    _paired[session.peerId] = PairedDevice(
      id: session.peerId,
      name: session.peerName,
      host: session.host ?? _discovered[session.peerId]?.host,
      port: session.port ?? _discovered[session.peerId]?.port,
      pairedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _keys[session.peerId] = session.sessionKey;
    await store.saveDevices(_paired.values.toList());
    await store.savePeerKey(session.peerId, session.sessionKey);
    _maybeConnect(session.peerId);
    _events.add(SyncEvent(
      SyncEventType.paired,
      'Paired with ${session.peerName}',
    ));
    notifyListeners();
  }

  Future<void> unpair(String peerId) async {
    final name = _paired[peerId]?.name ?? peerId;

    // Tell the peer so it removes the pairing too (keeps both sides in sync).
    final peer = _connections[peerId];
    if (peer != null) {
      try {
        peer.conn.send(Msg.encode({'t': Msg.unpair, 'id': settings.deviceId}));
        await peer.conn.socket.flush();
      } catch (_) {}
    }

    _dropConnection(peerId);
    _paired.remove(peerId);
    _keys.remove(peerId);
    await store.saveDevices(_paired.values.toList());
    await store.deletePeerKey(peerId);
    _events.add(SyncEvent(SyncEventType.unpaired, 'Unpaired from $name'));
    notifyListeners();
  }

  // --- Settings -----------------------------------------------------------

  Future<void> setSyncEnabled(bool value) async {
    settings.syncEnabled = value;
    await store.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setShowNotifications(bool value) async {
    settings.showNotifications = value;
    await store.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setPlaySound(bool value) async {
    settings.playSound = value;
    await store.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setDeviceName(String name) async {
    if (name.trim().isEmpty) return;
    settings.deviceName = name.trim();
    await store.saveSettings(settings);
    // Re-advertise under the new name without tearing down discovery.
    try {
      await discovery.reregister(
        deviceId: settings.deviceId,
        name: settings.deviceName,
        port: _serverPort,
      );
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setStartOnLogin(bool value) async {
    settings.startOnLogin = value;
    await store.saveSettings(settings);
    await _applyAutostart();
    notifyListeners();
  }

  Future<void> setStartMinimized(bool value) async {
    settings.startMinimized = value;
    await store.saveSettings(settings);
    // Re-register so the Run entry's "--minimized" arg matches the new value.
    await _applyAutostart();
    notifyListeners();
  }

  /// Re-registers (or removes) the Windows login entry, embedding the
  /// "--minimized" argument when silent autostart is enabled.
  Future<void> _applyAutostart() async {
    try {
      launchAtStartup.setup(
        appName: 'ClipSync',
        appPath: Platform.resolvedExecutable,
        args: settings.startMinimized ? const ['--minimized'] : const [],
      );
      if (settings.startOnLogin) {
        await launchAtStartup.enable();
      } else {
        await launchAtStartup.disable();
      }
    } catch (_) {}
  }

  Future<void> setSyncDirection(SyncDirection direction) async {
    settings.syncDirection = direction;
    await store.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    settings.themeMode = mode;
    await store.saveSettings(settings);
    notifyListeners();
  }

  /// Android: persist the "run in background" preference. Starting/stopping the
  /// actual foreground service is handled by the platform layer.
  Future<void> setRunInBackground(bool value) async {
    settings.runInBackground = value;
    await store.saveSettings(settings);
    notifyListeners();
  }

  // --- UI view models -----------------------------------------------------

  List<DeviceView> get pairedDevices {
    return _paired.values.map((d) {
      final online = _discovered.containsKey(d.id);
      final connected = _connections.containsKey(d.id);
      final disc = _discovered[d.id];
      return DeviceView(
        id: d.id,
        name: d.name,
        paired: true,
        online: online,
        connected: connected,
        host: disc?.host ?? d.host,
        port: disc?.port ?? d.port,
      );
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  List<DeviceView> get discoveredUnpaired {
    return _discovered.values
        .where((d) => !_paired.containsKey(d.id))
        .map((d) => DeviceView(
              id: d.id,
              name: d.name,
              paired: false,
              online: true,
              connected: false,
              host: d.host,
              port: d.port,
            ))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  DiscoveredDevice? discoveredById(String id) => _discovered[id];

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    for (final c in _connections.values) {
      c.sub.cancel();
      c.conn.close();
    }
    _incomingPairing.close();
    _notifications.close();
    _events.close();
    clipboard.dispose();
    super.dispose();
  }
}
