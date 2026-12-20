import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Salted PBKDF2-HMAC-SHA256. No plaintext PIN is ever stored.
class PinHasher {
  PinHasher._();

  /// Tuned to stay under ~1s on low-end phones. Stored per user so it can be
  /// raised later without breaking existing PINs.
  static const int defaultIterations = 60000;

  static String newSalt() {
    final rnd = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
  }

  /// Runs in a background isolate so the UI never freezes.
  static Future<String> hash(String pin, String salt, int iterations) =>
      compute(_hashSync, _HashArgs(pin, salt, iterations));

  static Future<bool> verify(
      String pin, String salt, int iterations, String expected) async {
    final actual = await hash(pin, salt, iterations);
    return constantTimeEquals(actual, expected);
  }

  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

class _HashArgs {
  const _HashArgs(this.pin, this.salt, this.iterations);
  final String pin;
  final String salt;
  final int iterations;
}

String _hashSync(_HashArgs a) => hashSyncForTest(a.pin, a.salt, a.iterations);

/// Synchronous PBKDF2 (single 32-byte block). Exposed for unit tests.
String hashSyncForTest(String pin, String salt, int iterations) {
  final hmac = Hmac(sha256, utf8.encode(pin));
  final saltBytes = base64Decode(salt);
  var u = hmac.convert([...saltBytes, 0, 0, 0, 1]).bytes;
  final t = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < t.length; j++) {
      t[j] ^= u[j];
    }
  }
  return base64Encode(Uint8List.fromList(t));
}
