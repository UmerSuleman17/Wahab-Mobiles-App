import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/services/whatsapp_service.dart';

final whatsappReminderTemplateProvider = FutureProvider<String>((ref) async {
  final value = await ref
      .watch(settingsRepositoryProvider)
      .getSetting(SettingKeys.reminderTemplate);
  return value == null || value.trim().isEmpty
      ? WhatsAppService.defaultReminderTemplate
      : value;
});
