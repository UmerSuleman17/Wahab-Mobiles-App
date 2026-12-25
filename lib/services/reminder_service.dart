import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'whatsapp_service.dart';

class ReminderService {
  ReminderService(this._db, this._whatsApp);

  final AppDatabase _db;
  final WhatsAppService _whatsApp;

  WhatsAppService get whatsApp => _whatsApp;

  Future<void> scheduleReminder(
    String customerId,
    String saleId,
    double amount, {
    int delayHours = 24,
    String? message,
  }) async {
    final now = DateTime.now();
    final scheduledAt = now.add(Duration(hours: delayHours));
    final reminderId = IdGenerator.generate();

    await _db.into(_db.reminders).insert(
          RemindersCompanion.insert(
            id: reminderId,
            customerId: customerId,
            saleId: saleId,
            outstandingAmount: amount,
            scheduledAt: scheduledAt,
            status: ReminderStatus.scheduled.index,
            message: Value(message),
            createdAt: now,
          ),
        );
  }

  /// Returns due reminders for a caller to present for user-driven delivery.
  ///
  /// A reminder must not be marked as sent here: opening a WhatsApp composer
  /// does not prove that the user actually sent the message.
  Future<List<Reminder>> getDueReminders() async {
    final now = DateTime.now();
    return (_db.select(_db.reminders)
          ..where((t) =>
              t.status.equals(ReminderStatus.scheduled.index) &
              t.scheduledAt.isSmallerOrEqualValue(now))
          ..orderBy([(t) => OrderingTerm.asc(t.scheduledAt)]))
        .get();
  }

  Future<void> cancelReminder(String reminderId) async {
    await (_db.update(_db.reminders)..where((t) => t.id.equals(reminderId)))
        .write(
      RemindersCompanion(
        status: Value(ReminderStatus.cancelled.index),
      ),
    );
  }
}
