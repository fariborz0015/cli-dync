import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nsd/nsd.dart' as nsd;

import '../models/device.dart';

/// Advertises this device and discovers other ClipSync instances on the
/// LAN via mDNS (`_clipsync._tcp`). The stable device id travels in a TXT record
/// so peers are matched by id rather than by the (possibly renamed) service name.
class DiscoveryService {
  static const String serviceType = '_clipsync._tcp';

  nsd.Registration? _registration;
  nsd.Discovery? _discovery;

  final StreamController<DiscoveredDevice> _found =
      StreamController<DiscoveredDevice>.broadcast();
  final StreamController<String> _lost = StreamController<String>.broadcast();

  /// Emits when a peer (with resolvable address) appears or is updated.
  Stream<DiscoveredDevice> get onFound => _found.stream;

  /// Emits the device id of a peer that disappeared.
  Stream<String> get onLost => _lost.stream;

  String? _selfId;

  Future<void> register({
    required String deviceId,
    required String name,
    required int port,
  }) async {
    _selfId = deviceId;
    _registration = await nsd.register(nsd.Service(
      name: name,
      type: serviceType,
      port: port,
      txt: {
        'id': Uint8List.fromList(utf8.encode(deviceId)),
        'name': Uint8List.fromList(utf8.encode(name)),
      },
    ));
  }

  /// Re-advertises the service, e.g. after the device name changed. Leaves the
  /// active discovery and its stream controllers untouched.
  Future<void> reregister({
    required String deviceId,
    required String name,
    required int port,
  }) async {
    final old = _registration;
    _registration = null;
    if (old != null) {
      try {
        await nsd.unregister(old);
      } catch (_) {}
    }
    await register(deviceId: deviceId, name: name, port: port);
  }

  Future<void> startDiscovery() async {
    _discovery = await nsd.startDiscovery(
      serviceType,
      ipLookupType: nsd.IpLookupType.v4,
    );
    _discovery!.addServiceListener((service, status) {
      if (status == nsd.ServiceStatus.found) {
        final device = _toDevice(service);
        if (device != null && device.id != _selfId) {
          _found.add(device);
        }
      } else if (status == nsd.ServiceStatus.lost) {
        final id = _idFromService(service);
        if (id != null) _lost.add(id);
      }
    });
  }

  String? _idFromService(nsd.Service service) {
    final raw = service.txt?['id'];
    if (raw == null) return null;
    return utf8.decode(raw);
  }

  DiscoveredDevice? _toDevice(nsd.Service service) {
    final id = _idFromService(service);
    if (id == null) return null;
    final addresses = service.addresses;
    final host = (addresses != null && addresses.isNotEmpty)
        ? addresses.first.address
        : service.host;
    final port = service.port;
    if (host == null || port == null) return null;
    final nameRaw = service.txt?['name'];
    final name = nameRaw != null ? utf8.decode(nameRaw) : (service.name ?? id);
    return DiscoveredDevice(id: id, name: name, host: host, port: port);
  }

  Future<void> dispose() async {
    final discovery = _discovery;
    if (discovery != null) {
      await nsd.stopDiscovery(discovery);
    }
    final registration = _registration;
    if (registration != null) {
      await nsd.unregister(registration);
    }
    await _found.close();
    await _lost.close();
  }
}
