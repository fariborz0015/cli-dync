import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/app_settings.dart';
import '../models/device.dart';

/// Persists [AppSettings] and the list of [PairedDevice]s as JSON files in the
/// application support directory, and stores per-peer encryption keys in the
/// Windows credential store via [FlutterSecureStorage] (DPAPI-backed).
class SettingsStore {
  static const _keyPrefix = 'peerkey_';

  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    wOptions: WindowsOptions(),
  );

  late final File _settingsFile;
  late final File _devicesFile;

  Future<void> init() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    _settingsFile = File(p.join(dir.path, 'settings.json'));
    _devicesFile = File(p.join(dir.path, 'devices.json'));
  }

  Future<AppSettings> loadSettings() async {
    if (await _settingsFile.exists()) {
      try {
        final json =
            jsonDecode(await _settingsFile.readAsString()) as Map<String, dynamic>;
        return AppSettings.fromJson(json);
      } catch (_) {
        // Corrupt file: fall through and recreate defaults.
      }
    }
    final settings = AppSettings(
      deviceId: const Uuid().v4(),
      deviceName: _defaultDeviceName(),
    );
    await saveSettings(settings);
    return settings;
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _settingsFile.writeAsString(jsonEncode(settings.toJson()));
  }

  Future<List<PairedDevice>> loadDevices() async {
    if (!await _devicesFile.exists()) return [];
    try {
      final list = jsonDecode(await _devicesFile.readAsString()) as List<dynamic>;
      return list
          .map((e) => PairedDevice.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDevices(List<PairedDevice> devices) async {
    await _devicesFile
        .writeAsString(jsonEncode(devices.map((d) => d.toJson()).toList()));
  }

  Future<void> savePeerKey(String deviceId, List<int> key) async {
    await _secure.write(key: '$_keyPrefix$deviceId', value: base64Encode(key));
  }

  Future<List<int>?> loadPeerKey(String deviceId) async {
    final value = await _secure.read(key: '$_keyPrefix$deviceId');
    if (value == null) return null;
    return base64Decode(value);
  }

  Future<void> deletePeerKey(String deviceId) async {
    await _secure.delete(key: '$_keyPrefix$deviceId');
  }

  String _defaultDeviceName() {
    final name = Platform.localHostname;
    return name.isEmpty ? 'Windows-PC' : name;
  }
}
