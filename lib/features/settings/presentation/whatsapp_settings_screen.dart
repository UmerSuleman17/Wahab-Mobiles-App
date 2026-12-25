import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/features/settings/providers/whatsapp_settings_provider.dart';

class WhatsappSettingsScreen extends ConsumerStatefulWidget {
  const WhatsappSettingsScreen({super.key});

  @override
  ConsumerState<WhatsappSettingsScreen> createState() =>
      _WhatsappSettingsScreenState();
}

class _WhatsappSettingsScreenState
    extends ConsumerState<WhatsappSettingsScreen> {
  final _templateController = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _templateController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final template = _templateController.text.trim();
    if (template.isEmpty) {
      setState(() => _error = 'Enter a reminder message.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(settingsRepositoryProvider)
          .setSetting(SettingKeys.reminderTemplate, template);
      ref.invalidate(whatsappReminderTemplateProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reminder message saved.')),
        );
        if (GoRouter.maybeOf(context) == null) {
          Navigator.of(context).pop();
        } else {
          context.pop();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save the reminder message.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final template = ref.watch(whatsappReminderTemplateProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('WhatsApp Reminders')),
      body: SafeArea(
        child: template.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load reminder settings.'),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(whatsappReminderTemplateProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (savedTemplate) {
            if (!_loaded) {
              _templateController.text = savedTemplate;
              _loaded = true;
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Automatic WhatsApp delivery is not available. '
                            'This message is used when you open a reminder '
                            'from a customer profile; review and send it in WhatsApp.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('whatsapp-reminder-template'),
                  controller: _templateController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Manual reminder message',
                    helperText: 'Tokens: [Customer Name], [Business Name], '
                        '[Currency], [Sale Total], [Amount Paid], '
                        '[Remaining Amount], [Due Date], [Business Contact]',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  minLines: 6,
                  maxLines: 10,
                  onChanged: (_) => setState(() => _error = null),
                ),
                if (_error case final message?) ...[
                  const SizedBox(height: 8),
                  Text(
                    message,
                    key: const ValueKey('whatsapp-settings-error'),
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('save-whatsapp-template'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save message'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
