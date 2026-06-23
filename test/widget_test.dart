import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:clip_sync/services/crypto_service.dart';

void main() {
  final crypto = CryptoService();

  test('two peers derive the same session key and PIN', () async {
    final alice = await crypto.generateKeyPair();
    final bob = await crypto.generateKeyPair();
    final alicePub = await crypto.publicKeyBytes(alice);
    final bobPub = await crypto.publicKeyBytes(bob);

    final aliceKey = await crypto.deriveSessionKey(alice, bobPub);
    final bobKey = await crypto.deriveSessionKey(bob, alicePub);
    expect(aliceKey, equals(bobKey));

    final alicePin = await crypto.derivePin(alice, bobPub);
    final bobPin = await crypto.derivePin(bob, alicePub);
    expect(alicePin, equals(bobPin));
    expect(alicePin.length, 6);
  });

  test('encrypt/decrypt round-trips with the shared key', () async {
    final alice = await crypto.generateKeyPair();
    final bob = await crypto.generateKeyPair();
    final key = await crypto.deriveSessionKey(
      alice,
      await crypto.publicKeyBytes(bob),
    );

    final plain = utf8.encode('hello clipboard');
    final encrypted = await crypto.encrypt(plain, key);
    final decrypted = await crypto.decrypt(encrypted, key);
    expect(decrypted, equals(plain));
  });

  test('decrypt fails with the wrong key', () async {
    final a = await crypto.generateKeyPair();
    final b = await crypto.generateKeyPair();
    final c = await crypto.generateKeyPair();
    final key = await crypto.deriveSessionKey(a, await crypto.publicKeyBytes(b));
    final wrongKey =
        await crypto.deriveSessionKey(a, await crypto.publicKeyBytes(c));

    final encrypted = await crypto.encrypt(utf8.encode('secret'), key);
    expect(
      () => crypto.decrypt(encrypted, wrongKey),
      throwsA(isA<Object>()),
    );
  });
}
