import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/security/pin_credential_hasher.dart';
import 'package:wm_app/data/repositories/setup_repository.dart';

/// Validates and completes first-run business setup.
class SetupService {
  SetupService(this._repository, {PinCredentialHasher? pinHasher})
      : _pinHasher = pinHasher ?? PinCredentialHasher();

  final SetupRepository _repository;
  final PinCredentialHasher _pinHasher;

  static final _currencyPattern = RegExp(r'^[A-Za-z]{3}$');
  static final _pinPattern = RegExp(r'^[0-9]{4,6}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> completeSetup({
    required String businessName,
    String? phone,
    String? email,
    String? address,
    required String currency,
    required String openingCash,
    required String pin,
    required String confirmPin,
  }) async {
    final normalizedName = businessName.trim();
    if (normalizedName.isEmpty) {
      throw const ValidationException('Business name is required');
    }

    final normalizedCurrency = currency.trim().toUpperCase();
    if (!_currencyPattern.hasMatch(normalizedCurrency)) {
      throw const ValidationException('Currency must be a 3-letter code');
    }

    final parsedOpeningCash = double.tryParse(openingCash.trim());
    if (parsedOpeningCash == null ||
        !parsedOpeningCash.isFinite ||
        parsedOpeningCash < 0) {
      throw const ValidationException(
        'Opening cash must be a finite amount of zero or more',
      );
    }
    final normalizedOpeningCash = roundMoney(parsedOpeningCash);
    if (!normalizedOpeningCash.isFinite) {
      throw const ValidationException('Opening cash amount is too large');
    }

    if (!_pinPattern.hasMatch(pin)) {
      throw const ValidationException('PIN must contain 4–6 digits');
    }
    if (pin != confirmPin) {
      throw const ValidationException('PIN confirmation does not match');
    }

    final normalizedEmail = _optionalText(email);
    if (normalizedEmail != null && !_emailPattern.hasMatch(normalizedEmail)) {
      throw const ValidationException('Enter a valid email address');
    }

    await _repository.completeInitialSetup(
      businessName: normalizedName,
      phone: _optionalText(phone),
      email: normalizedEmail,
      address: _optionalText(address),
      currency: normalizedCurrency,
      openingCash: normalizedOpeningCash,
      pinHash: await _pinHasher.hash(pin),
    );
  }

  static String? _optionalText(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
