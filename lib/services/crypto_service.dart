import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Wraps the cryptographic primitives used for pairing and transport:
///   * X25519 ECDH for the pairing key exchange,
///   * HKDF-SHA256 to derive the session key and the 6-digit verification PIN,
///   * ChaCha20-Poly1305 (AEAD) to encrypt clipboard payloads.
class CryptoService {
  static const int _nonceLength = 12;
  static const int _macLength = 16;

  final X25519 _x25519 = X25519();
  final Chacha20 _aead = Chacha20.poly1305Aead();
  final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  Future<SimpleKeyPair> generateKeyPair() => _x25519.newKeyPair();

  Future<List<int>> publicKeyBytes(SimpleKeyPair keyPair) async {
    final pub = await keyPair.extractPublicKey();
    return pub.bytes;
  }

  /// Computes the raw X25519 shared secret. Identical on both peers.
  Future<List<int>> _rawSharedSecret(
    SimpleKeyPair keyPair,
    List<int> remotePublicKey,
  ) async {
    final secret = await _x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey:
          SimplePublicKey(remotePublicKey, type: KeyPairType.x25519),
    );
    return secret.extractBytes();
  }

  /// Derives the 32-byte symmetric session key from a completed key exchange.
  Future<List<int>> deriveSessionKey(
    SimpleKeyPair keyPair,
    List<int> remotePublicKey,
  ) async {
    final raw = await _rawSharedSecret(keyPair, remotePublicKey);
    final derived = await _hkdf.deriveKey(
      secretKey: SecretKey(raw),
      nonce: const <int>[],
      info: utf8.encode('clipsync-session-key-v1'),
    );
    return derived.extractBytes();
  }

  /// Derives a 6-digit short-authentication-string from the same key exchange.
  /// Both peers display this; a human comparison defeats a MITM attacker.
  Future<String> derivePin(
    SimpleKeyPair keyPair,
    List<int> remotePublicKey,
  ) async {
    final raw = await _rawSharedSecret(keyPair, remotePublicKey);
    final derived = await _hkdf.deriveKey(
      secretKey: SecretKey(raw),
      nonce: const <int>[],
      info: utf8.encode('clipsync-pin-v1'),
    );
    final bytes = await derived.extractBytes();
    final n = ((bytes[0] << 24) |
            (bytes[1] << 16) |
            (bytes[2] << 8) |
            bytes[3]) &
        0x7fffffff;
    return (n % 1000000).toString().padLeft(6, '0');
  }

  /// Encrypts [plain] with [key], returning nonce || ciphertext || mac.
  Future<Uint8List> encrypt(List<int> plain, List<int> key) async {
    final box = await _aead.encrypt(plain, secretKey: SecretKey(key));
    return box.concatenation();
  }

  /// Reverses [encrypt]. Throws [SecretBoxAuthenticationError] on tampering or
  /// a wrong key, which callers should treat as "drop the packet".
  Future<List<int>> decrypt(List<int> data, List<int> key) async {
    final box = SecretBox.fromConcatenation(
      data,
      nonceLength: _nonceLength,
      macLength: _macLength,
    );
    return _aead.decrypt(box, secretKey: SecretKey(key));
  }
}
