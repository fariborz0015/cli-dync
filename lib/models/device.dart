/// A device the user has paired with. The per-peer encryption key is stored
/// separately in secure storage, keyed by [id], and never serialized here.
class PairedDevice {
  /// Stable identifier of the remote device.
  final String id;

  /// Last known display name of the remote device.
  String name;

  /// Last known host/IP address (updated by discovery).
  String? host;

  /// Last known listening port (updated by discovery).
  int? port;

  /// When this device was paired (epoch millis).
  final int pairedAt;

  PairedDevice({
    required this.id,
    required this.name,
    this.host,
    this.port,
    required this.pairedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'pairedAt': pairedAt,
      };

  factory PairedDevice.fromJson(Map<String, dynamic> json) => PairedDevice(
        id: json['id'] as String,
        name: json['name'] as String,
        host: json['host'] as String?,
        port: json['port'] as int?,
        pairedAt: json['pairedAt'] as int? ?? 0,
      );
}

/// A device found on the local network via mDNS that may or may not be paired.
class DiscoveredDevice {
  final String id;
  final String name;
  final String host;
  final int port;

  DiscoveredDevice({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
  });
}
