import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';

import 'package:my_finance/core/security/app_lock_service.dart';

/// App lock enabled hone par protected content ko authentication ke peechay rakhta hai.
class AppLockGate extends StatefulWidget {
  final Widget child;

  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _enabled = false;
  bool _locked = false;
  bool _checkingPin = false;
  bool _checkingBiometric = false;
  bool _biometricEnabled = false;
  bool _showPin = false;
  String? _error;
  DateTime? _pausedAt;
  final TextEditingController _pinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppLockService.revision.addListener(_reloadSettings);
    _loadSettings(initial: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLockService.revision.removeListener(_reloadSettings);
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _reloadSettings() => _loadSettings();

  Future<void> _loadSettings({bool initial = false}) async {
    try {
      final enabled = await AppLockService.isEnabled();
      final biometricEnabled = enabled && await AppLockService.isBiometricEnabled();
      if (!mounted) return;

      setState(() {
        final wasEnabled = _enabled;
        _enabled = enabled;
        _biometricEnabled = biometricEnabled;
        if (!enabled) {
          _locked = false;
          _pinController.clear();
          _error = null;
        } else if (initial || !wasEnabled) {
          _locked = true;
          _showPin = false;
          _pinController.clear();
          _error = null;
        }
        _loading = false;
      });
      if (enabled && biometricEnabled && (initial || !_locked)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _unlockWithBiometric();
        });
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'app lock startup',
          context: ErrorDescription('while loading App Lock settings'),
        ),
      );
      if (!mounted) return;
      setState(() {
        // Fail closed: if the security state cannot be read, never expose
        // the finance screens without successful PIN verification.
        _enabled = true;
        _biometricEnabled = false;
        _locked = true;
        _pinController.clear();
        _error = 'Security check could not be completed. The app remains locked. Please try your PIN again.';
        _loading = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _enabled) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (pausedAt != null) _checkAutoLock(pausedAt);
    }
  }

  Future<void> _checkAutoLock(DateTime pausedAt) async {
    try {
      final seconds = await AppLockService.autoLockSeconds();
      if (!mounted || !_enabled) return;
      if (seconds == 0 ||
          DateTime.now().difference(pausedAt).inSeconds >= seconds) {
        setState(() {
          _locked = true;
          _showPin = false;
          _pinController.clear();
          _error = null;
        });
        if (_biometricEnabled) await _unlockWithBiometric();
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'app lock lifecycle',
          context: ErrorDescription('while checking auto-lock timeout'),
        ),
      );
      if (!mounted) return;
      setState(() {
        _locked = true;
        _showPin = false;
        _pinController.clear();
        _error = 'Auto-lock security check failed. The app remains locked; retry your PIN.';
      });
    }
  }

  Future<void> _unlockWithBiometric() async {
    if (!_locked || !_enabled || !_biometricEnabled || _checkingBiometric) return;
    setState(() {
      _checkingBiometric = true;
      _error = null;
    });
    final success = await AppLockService.authenticateBiometric();
    if (!mounted) return;
    setState(() {
      _checkingBiometric = false;
      if (success) {
        _locked = false;
        _pinController.clear();
        _error = null;
      } else {
        _error = 'Biometric authentication was not completed. Enter your PIN.';
      }
    });
  }

  Future<void> _unlockWithPin() async {
    if (_checkingPin || _pinController.text.isEmpty) return;

    setState(() {
      _checkingPin = true;
      _error = null;
    });

    try {
      final success = await AppLockService.verifyPin(_pinController.text);
      if (!mounted) return;
      setState(() {
        _checkingPin = false;
        if (success) {
          _locked = false;
          _pinController.clear();
          _error = null;
        } else {
          _error = 'Incorrect PIN. Please try again.';
          _pinController.clear();
        }
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'app lock authentication',
          context: ErrorDescription('while verifying the App Lock PIN'),
        ),
      );
      if (!mounted) return;
      setState(() {
        _checkingPin = false;
        _error = 'Unable to verify PIN. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Material(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_locked || !_enabled) return widget.child;

    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      color: primary.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: Icon(Icons.lock_rounded, size: 42, color: primary),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    appText(context, 'My Finance is Locked', 'مائی فنانس مقفل ہے'),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _biometricEnabled
                        ? appText(context, 'Unlock with Face / Fingerprint or enter your private PIN.', 'فیس / فنگر پرنٹ سے یا اپنا خفیہ پن درج کرکے ان لاک کریں۔')
                        : appText(context, 'Enter your private PIN to access your financial data.', 'اپنے مالیاتی ڈیٹا تک رسائی کے لیے اپنا خفیہ پن درج کریں۔'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).hintColor),
                  ),
                  const SizedBox(height: 26),
                  if (_biometricEnabled) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _checkingBiometric ? null : _unlockWithBiometric,
                        icon: _checkingBiometric
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.fingerprint_rounded),
                        label: Text(appText(context, 'Unlock with Face / Fingerprint', 'فیس / فنگر پرنٹ سے ان لاک کریں')),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: _pinController,
                    autofocus: !_biometricEnabled,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    onSubmitted: (_) => _unlockWithPin(),
                    decoration: InputDecoration(
                      labelText: appText(context, 'Enter your PIN', 'اپنا پن درج کریں'),
                      errorText: _error,
                      counterText: '',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.password_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _checkingPin ? null : _unlockWithPin,
                      child: _checkingPin
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : Text(appText(context, 'Unlock', 'ان لاک کریں')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
