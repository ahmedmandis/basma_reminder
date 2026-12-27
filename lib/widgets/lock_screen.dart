import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// شاشة قفل التطبيق ببصمة الموبايل / الوجه أو رمز PIN من 4 أرقام.
class LockScreen extends StatefulWidget {
  final String? pin;
  final bool useBiometrics;
  final VoidCallback onUnlocked;

  const LockScreen({
    super.key,
    required this.pin,
    required this.useBiometrics,
    required this.onUnlocked,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pinCtrl = TextEditingController();
  final _auth = LocalAuthentication();
  bool _biometricAvailable = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initBiometrics();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _initBiometrics() async {
    if (!widget.useBiometrics) return;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      if (!mounted) return;
      setState(() => _biometricAvailable = supported || canCheck);
      if (supported || canCheck) {
        await _authenticateBiometric();
      }
    } catch (_) {}
  }

  Future<void> _authenticateBiometric() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await _auth.authenticate(
        localizedReason: s.isEn
            ? 'Authenticate to unlock Basmati'
            : 'تأكيد هويتك لفتح تطبيق بصمتي',
        biometricOnly: false,
      );
      if (!mounted) return;
      if (ok) {
        widget.onUnlocked();
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = s.isEn
              ? 'Biometric authentication failed. Use your PIN.'
              : 'تعذّر التحقق بالبصمة، استخدم رمز PIN.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _checkPin() {
    final s = AppStrings.of(context);
    final entered = _pinCtrl.text.trim();
    if (widget.pin == null || widget.pin!.isEmpty || entered == widget.pin) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = s.isEn ? 'Incorrect PIN code' : 'رمز PIN غير صحيح';
        _pinCtrl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final hasPin = widget.pin != null && widget.pin!.isNotEmpty;

    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primary, AppColors.primaryDark],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.lock_rounded,
                          size: 38,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.appName,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isEn
                            ? 'Unlock to access your attendance log'
                            : 'افتح التطبيق للوصول إلى سجل حضورك',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (hasPin) ...[
                        const SizedBox(height: 18),
                        TextField(
                          controller: _pinCtrl,
                          obscureText: true,
                          maxLength: 4,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: const TextStyle(
                            fontSize: 22,
                            letterSpacing: 10,
                            fontWeight: FontWeight.w800,
                          ),
                          decoration: InputDecoration(
                            labelText: isEn ? '4-Digit PIN' : 'رمز PIN (4 أرقام)',
                            counterText: '',
                          ),
                          onChanged: (v) {
                            if (v.length == 4) _checkPin();
                          },
                          onSubmitted: (_) => _checkPin(),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _checkPin,
                            child: Text(isEn ? 'Unlock' : 'فتح التطبيق'),
                          ),
                        ),
                      ],
                      if (_biometricAvailable) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _authenticateBiometric,
                            icon: const Icon(Icons.fingerprint_rounded),
                            label: Text(
                              isEn
                                  ? 'Use Fingerprint / Face'
                                  : 'الفتح بالبصمة / الوجه',
                            ),
                          ),
                        ),
                      ],
                      if (!hasPin && !_biometricAvailable) ...[
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: widget.onUnlocked,
                          child: Text(isEn ? 'Continue' : 'متابعة'),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
