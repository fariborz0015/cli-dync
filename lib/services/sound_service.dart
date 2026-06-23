import 'package:audioplayers/audioplayers.dart';

/// Plays short app sounds from assets/sounds. A separate player is cached per
/// asset so different sounds can overlap and replay with low latency.
class SoundService {
  final Map<String, AudioPlayer> _players = {};

  Future<void> _play(String asset) async {
    try {
      final player = _players.putIfAbsent(asset, () {
        final p = AudioPlayer();
        p.setReleaseMode(ReleaseMode.stop);
        return p;
      });
      await player.stop();
      await player.play(AssetSource(asset));
    } catch (_) {
      // Ignore audio errors; sound is non-critical.
    }
  }

  /// Clip received.
  Future<void> playPop() => _play('sounds/pop.wav');

  /// Incoming pairing request.
  Future<void> playPairRequest() => _play('sounds/paire_request.mp3');

  /// Pairing completed successfully.
  Future<void> playSuccess() => _play('sounds/success_connect.mp3');

  /// A device was unpaired.
  Future<void> playUnpair() => _play('sounds/unpaire.mp3');

  void dispose() {
    for (final player in _players.values) {
      player.dispose();
    }
    _players.clear();
  }
}
