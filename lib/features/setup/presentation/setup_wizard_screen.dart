import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/theme/app_colors.dart';
import 'package:wm_app/features/setup/providers/setup_service_provider.dart';

class SetupWizardScreen extends ConsumerStatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  ConsumerState<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends ConsumerState<SetupWizardScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  // Form keys and controllers
  final _businessFormKey = GlobalKey<FormState>();
  final _currencyFormKey = GlobalKey<FormState>();
  final _cashFormKey = GlobalKey<FormState>();
  final _pinFormKey = GlobalKey<FormState>();
  final _businessNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController(text: 'PKR');
  final _cashBalanceCtrl = TextEditingController(text: '0.0');
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();
  bool _isSaving = false;
  String? _setupError;

  Future<void> _nextStep() async {
    if (_isSaving) return;
    if (_currentStep == 1 && !_businessFormKey.currentState!.validate()) return;
    if (_currentStep == 2 && !_currencyFormKey.currentState!.validate()) return;
    if (_currentStep == 3 && !_cashFormKey.currentState!.validate()) return;
    if (_currentStep == 4) {
      if (!_pinFormKey.currentState!.validate()) return;
      await _completeSetup();
      return;
    }
    if (_currentStep == 5) {
      context.go('/login');
      return;
    }

    await _pageController.nextPage(
        duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
  }

  Future<void> _completeSetup() async {
    setState(() {
      _isSaving = true;
      _setupError = null;
    });

    try {
      await ref.read(setupServiceProvider).completeSetup(
            businessName: _businessNameCtrl.text,
            phone: _phoneCtrl.text,
            email: _emailCtrl.text,
            address: _addressCtrl.text,
            currency: _currencyCtrl.text,
            openingCash: _cashBalanceCtrl.text,
            pin: _pinCtrl.text,
            confirmPin: _confirmPinCtrl.text,
          );
      if (!mounted) return;
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } on AppException catch (error) {
      if (mounted) setState(() => _setupError = error.message);
    } catch (_) {
      if (mounted) {
        setState(
            () => _setupError = 'Setup could not be saved. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _businessNameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _currencyCtrl.dispose();
    _cashBalanceCtrl.dispose();
    _pinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setup Business'),
      ),
      body: Column(
        children: [
          LinearProgressIndicator(value: (_currentStep + 1) / 6),
          if (_setupError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                _setupError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (idx) => setState(() => _currentStep = idx),
              children: [
                _buildStep0(),
                _buildStep1(),
                _buildStep2(),
                _buildStep3(),
                _buildStep4(),
                _buildStep5(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (_currentStep > 0)
                  TextButton(
                    onPressed: _isSaving
                        ? null
                        : () => _pageController.previousPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            ),
                    child: const Text('Back'),
                  )
                else
                  const SizedBox.shrink(),
                ElevatedButton(
                  onPressed: _isSaving ? null : _nextStep,
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(switch (_currentStep) {
                          4 => 'Finish setup',
                          5 => 'Go to login',
                          _ => 'Next',
                        }),
                ),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildStep0() => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.store, size: 80, color: AppColors.primaryBlue),
            const SizedBox(height: 20),
            const Text('Let\'s set up your business',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _buildStep1() => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _businessFormKey,
          child: Column(
            children: [
              const Text('Business Information',
                  style: TextStyle(fontSize: 20)),
              TextFormField(
                controller: _businessNameCtrl,
                decoration: const InputDecoration(labelText: 'Business Name *'),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Required' : null,
              ),
              TextFormField(
                controller: _phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              TextFormField(
                controller: _addressCtrl,
                decoration: const InputDecoration(labelText: 'Address'),
              ),
            ],
          ),
        ),
      );

  Widget _buildStep2() => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _currencyFormKey,
          child: Column(
            children: [
              const Text('Currency Settings', style: TextStyle(fontSize: 20)),
              TextFormField(
                controller: _currencyCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration:
                    const InputDecoration(labelText: 'Default Currency'),
                validator: (value) => value != null &&
                        RegExp(r'^[A-Za-z]{3}$').hasMatch(value.trim())
                    ? null
                    : 'Enter a 3-letter currency code',
              ),
            ],
          ),
        ),
      );

  Widget _buildStep3() => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _cashFormKey,
          child: Column(
            children: [
              const Text('Opening Cash Balance',
                  style: TextStyle(fontSize: 20)),
              TextFormField(
                controller: _cashBalanceCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    const InputDecoration(labelText: 'Initial Cash in Drawer'),
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  return amount != null && amount.isFinite && amount >= 0
                      ? null
                      : 'Enter a finite amount of zero or more';
                },
              ),
            ],
          ),
        ),
      );

  Widget _buildStep4() => Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _pinFormKey,
          child: Column(
            children: [
              const Text('Create Admin PIN', style: TextStyle(fontSize: 20)),
              TextFormField(
                controller: _pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '4-6 Digit PIN'),
                validator: (value) =>
                    value != null && RegExp(r'^[0-9]{4,6}$').hasMatch(value)
                        ? null
                        : 'PIN must contain 4–6 digits',
              ),
              TextFormField(
                controller: _confirmPinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Confirm PIN'),
                validator: (value) => value == _pinCtrl.text
                    ? null
                    : 'PIN confirmation does not match',
              ),
            ],
          ),
        ),
      );

  Widget _buildStep5() => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.check_circle, size: 80, color: Colors.green),
            SizedBox(height: 20),
            Text('You\'re all set!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          ],
        ),
      );
}
