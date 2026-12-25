import 'package:wm_app/core/security/pin_credential_hasher.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/auth_repository.dart';

/// Service for authentication and admin credential management.
class AuthService {
  AuthService(this._authRepository, {PinCredentialHasher? pinHasher})
      : _pinHasher = pinHasher ?? PinCredentialHasher();

  final AuthRepository _authRepository;
  final PinCredentialHasher _pinHasher;

  /// Authenticate with a PIN.
  ///
  /// Returns `true` if the PIN matches the stored hash, `false` otherwise.
  Future<bool> login(String pin) async {
    await _throwIfLockedOut();
    final admin = await _authRepository.getAdmin();
    if (admin == null) {
      throw const AuthException(
        'No admin account has been set up',
        code: 'NO_ADMIN',
      );
    }

    if (!_isValidPin(pin)) {
      await _authRepository.recordFailedPinLogin();
      return false;
    }

    final result = await _pinHasher.verify(
      pin: pin,
      storedCredential: admin.pinHash,
    );
    if (result == PinVerificationResult.mismatch) {
      await _authRepository.recordFailedPinLogin();
      return false;
    }
    if (result == PinVerificationResult.currentMatch) {
      await _authRepository.recordSuccessfulPinLogin(admin.id);
      return true;
    }

    final upgradedHash = await _pinHasher.hash(pin);
    final migrated = await _authRepository.replacePinHash(
      id: admin.id,
      expectedPinHash: admin.pinHash,
      newPinHash: upgradedHash,
    );
    if (migrated) await _authRepository.recordSuccessfulPinLogin(admin.id);
    return migrated;
  }

  /// Create the initial admin account with the given PIN.
  ///
  /// Throws if an admin account already exists.
  Future<void> createAdmin(String pin) async {
    if (!_isValidPin(pin)) {
      throw const ValidationException('PIN must contain 4–6 digits');
    }
    if (await _authRepository.getAdmin() != null) {
      throw const AuthException(
        'Admin account already exists',
        code: 'ADMIN_EXISTS',
      );
    }

    await _authRepository.createAdmin(await _pinHasher.hash(pin));
  }

  /// Change the admin PIN.
  ///
  /// Validates the old PIN before updating to the new one.
  Future<void> changePin(String oldPin, String newPin) async {
    await _throwIfLockedOut();
    final admin = await _authRepository.getAdmin();
    if (admin == null) {
      throw const AuthException(
        'No admin account found',
        code: 'NO_ADMIN',
      );
    }

    if (await _pinHasher.verify(
          pin: oldPin,
          storedCredential: admin.pinHash,
        ) ==
        PinVerificationResult.mismatch) {
      await _authRepository.recordFailedPinLogin();
      throw const InvalidCredentialsException();
    }

    if (!_isValidPin(newPin)) {
      throw const ValidationException('PIN must contain 4–6 digits');
    }

    final replacement = await _pinHasher.hash(newPin);
    final updated = await _authRepository.replacePinHash(
      id: admin.id,
      expectedPinHash: admin.pinHash,
      newPinHash: replacement,
    );
    if (!updated) throw const InvalidCredentialsException();
    await _authRepository.clearPinLoginAttempts();
  }

  /// Check if an admin account has been set up.
  Future<bool> isAdminSetup() async {
    return await _authRepository.getAdmin() != null;
  }

  Future<void> recordLogout() async {
    final admin = await _authRepository.getAdmin();
    if (admin != null) await _authRepository.recordLogout(admin.id);
  }

  static final _pinPattern = RegExp(r'^[0-9]{4,6}$');

  static bool _isValidPin(String pin) => _pinPattern.hasMatch(pin);

  Future<void> _throwIfLockedOut() async {
    final lockedUntil = await _authRepository.getPinLoginLockout();
    if (lockedUntil == null) return;

    final remaining = lockedUntil.difference(DateTime.now()).inMilliseconds;
    throw LoginLockedException(
      retryAfterSeconds: (remaining / 1000).ceil().clamp(1, 900),
    );
  }
}
