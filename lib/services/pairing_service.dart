import 'dart:async';
import 'dart:convert';

import 'crypto_service.dart';
import 'protocol.dart';
import 'transport_service.dart';

/// The result of a successful key exchange, pending human PIN verification.
class PairingSession {
  final String peerId;
  final String peerName;
  final String pin;
  final List<int> sessionKey;
  final bool initiator;

  /// Known for the initiator (from discovery); null for the responder.
  final String? host;
  final int? port;

  PairingSession({
    required this.peerId,
    required this.peerName,
    required this.pin,
    required this.sessionKey,
    required this.initiator,
    this.host,
    this.port,
  });
}

/// Drives the X25519 pairing handshake over a [FramedConnection]. The resulting
/// [PairingSession] must still be confirmed by the user comparing the 6-digit
/// PIN shown on both devices.
class PairingService {
  final CryptoService crypto;
  final String selfId;
  final String selfName;

  PairingService({
    required this.crypto,
    required this.selfId,
    required this.selfName,
  });

  /// Initiator side: owns [conn], sends `hello`, waits for `hello_ack`.
  Future<PairingSession> initiate(
    FramedConnection conn, {
    required String host,
    required int port,
  }) async {
    final keyPair = await crypto.generateKeyPair();
    final pub = await crypto.publicKeyBytes(keyPair);

    final ackCompleter = Completer<Map<String, dynamic>>();
    final sub = conn.frames.listen((frame) {
      if (ackCompleter.isCompleted) return;
      try {
        final map = Msg.decode(frame);
        if (map['t'] == Msg.helloAck) ackCompleter.complete(map);
      } catch (_) {
        // Ignore malformed frames during handshake.
      }
    });

    conn.send(Msg.encode({
      't': Msg.hello,
      'id': selfId,
      'name': selfName,
      'pub': base64Encode(pub),
    }));

    try {
      final ack = await ackCompleter.future
          .timeout(const Duration(seconds: 8));
      final remotePub = base64Decode(ack['pub'] as String);
      final sessionKey = await crypto.deriveSessionKey(keyPair, remotePub);
      final pin = await crypto.derivePin(keyPair, remotePub);
      return PairingSession(
        peerId: ack['id'] as String,
        peerName: (ack['name'] as String?) ?? (ack['id'] as String),
        pin: pin,
        sessionKey: sessionKey,
        initiator: true,
        host: host,
        port: port,
      );
    } finally {
      await sub.cancel();
    }
  }

  /// Responder side: a `hello` was already read from [conn]; derive keys and
  /// send back `hello_ack`.
  Future<PairingSession> respond(
    FramedConnection conn,
    Map<String, dynamic> hello,
  ) async {
    final keyPair = await crypto.generateKeyPair();
    final pub = await crypto.publicKeyBytes(keyPair);
    final remotePub = base64Decode(hello['pub'] as String);

    final sessionKey = await crypto.deriveSessionKey(keyPair, remotePub);
    final pin = await crypto.derivePin(keyPair, remotePub);

    conn.send(Msg.encode({
      't': Msg.helloAck,
      'id': selfId,
      'name': selfName,
      'pub': base64Encode(pub),
    }));

    return PairingSession(
      peerId: hello['id'] as String,
      peerName: (hello['name'] as String?) ?? (hello['id'] as String),
      pin: pin,
      sessionKey: sessionKey,
      initiator: false,
      host: conn.remoteHost,
      port: null,
    );
  }
}
