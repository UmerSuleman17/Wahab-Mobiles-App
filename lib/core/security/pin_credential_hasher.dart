import 'dart:convert';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart';

enum PinVerificationResult { currentMatch, legacyMatch, mismatch }

/// Creates and verifies versioned, salted PIN credentials.
class PinCredentialHasher {
  PinCredentialHasher({math.Random? random})
      : _random = random ?? math.Random.secure();

  static const _memoryKiB = 19456;
  static const _iterations = 2;
  static const _parallelism = 1;
  static const _hashLength = 32;
  static const _saltLength = 16;
  static const _recordPrefix = 'argon2id\$v=19\$m=19456,t=2,p=1\$';

  static final _argon2id = Argon2id(
    memory: _memoryKiB,
    parallelism: _parallelism,
    iterations: _iterations,
    hashLength: _hashLength,
  );

  final math.Random _random;

  /// Derives a credential using a new random salt for every PIN.
  Future<String> hash(String pin) async {
    final salt = randomBytes(_saltLength, random: _random);
    final derivedKey = await _argon2id.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
    final digest = await derivedKey.extractBytes();

    return '$_recordPrefix${_encode(salt)}\$${_encode(digest)}';
  }

  /// Verifies a current record or recognizes the old reversible Base64 value.
  ///
  /// Malformed, unsupported, or mismatching records fail closed.
  Future<PinVerificationResult> verify({
    required String pin,
    required String storedCredential,
  }) async {
    if (storedCredential.startsWith('argon2id\$')) {
      final parsed = _parseCurrentRecord(storedCredential);
      if (parsed == null) return PinVerificationResult.mismatch;

      final derivedKey = await _argon2id.deriveKeyFromPassword(
        password: pin,
        nonce: parsed.salt,
      );
      final candidate = await derivedKey.extractBytes();
      return constantTimeBytesEquality.equals(candidate, parsed.digest)
          ? PinVerificationResult.currentMatch
          : PinVerificationResult.mismatch;
    }

    try {
      final storedBytes = base64.decode(base64.normalize(storedCredential));
      final legacyBytes = utf8.encode('wm_salt_$pin');
      return constantTimeBytesEquality.equals(storedBytes, legacyBytes)
          ? PinVerificationResult.legacyMatch
          : PinVerificationResult.mismatch;
    } on FormatException {
      return PinVerificationResult.mismatch;
    }
  }

  static ({List<int> salt, List<int> digest})? _parseCurrentRecord(
    String record,
  ) {
    final fields = record.split(r'$');
    if (fields.length != 5 ||
        fields[0] != 'argon2id' ||
        fields[1] != 'v=19' ||
        fields[2] != 'm=$_memoryKiB,t=$_iterations,p=$_parallelism') {
      return null;
    }

    final salt = _decode(fields[3]);
    final digest = _decode(fields[4]);
    if (salt == null ||
        salt.length != _saltLength ||
        digest == null ||
        digest.length != _hashLength) {
      return null;
    }

    return (salt: salt, digest: digest);
  }

  static String _encode(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static List<int>? _decode(String value) {
    if (value.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      return null;
    }
    try {
      return base64Url.decode(base64Url.normalize(value));
    } on FormatException {
      return null;
    }
  }
}
