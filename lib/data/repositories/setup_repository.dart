import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/data/repositories/auth_repository.dart';
import 'package:wm_app/data/repositories/business_repository.dart';
import 'package:wm_app/data/repositories/settings_repository.dart';

/// Persists the initial business setup as one all-or-nothing database change.
class SetupRepository {
  SetupRepository(this._db)
      : _businesses = BusinessRepository(_db),
        _admins = AuthRepository(_db),
        _settings = SettingsRepository(_db),
        _ledger = Ledger(_db);

  final AppDatabase _db;
  final BusinessRepository _businesses;
  final AuthRepository _admins;
  final SettingsRepository _settings;
  final Ledger _ledger;

  Future<void> completeInitialSetup({
    required String businessName,
    required String? phone,
    required String? email,
    required String? address,
    required String currency,
    required double openingCash,
    required String pinHash,
  }) async {
    await _db.transaction(() async {
      if (await _businesses.getBusiness() != null ||
          await _admins.getAdmin() != null) {
        throw const DuplicateRecordException('business setup', 'initial');
      }

      final businessId = IdGenerator.generate();
      await _businesses.createBusiness(
        id: businessId,
        name: businessName,
        phone: phone,
        email: email,
        address: address,
        currency: currency,
        openingCash: openingCash,
      );
      await _admins.createAdmin(pinHash);
      final admin = await _admins.getAdmin();
      if (admin == null) {
        throw const RecordNotFoundException('Admin', 'initial');
      }

      if (await _settings.getReceiptSettings() == null) {
        await _settings.saveReceiptSettings(
          ReceiptSettingsCompanion.insert(id: IdGenerator.generate()),
        );
      }

      if (openingCash > 0) {
        await _ledger.addCash(
          type: CashEntryType.openingBalance,
          signedAmount: openingCash,
          description: 'Opening cash balance',
          referenceId: businessId,
        );
      }

      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.business,
        entityId: businessId,
        newValue: 'Initial business setup completed',
      );
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.admin,
        entityId: admin.id,
        newValue: 'Initial admin account created',
      );
      await _businesses.markSetupComplete();
    });
  }
}
