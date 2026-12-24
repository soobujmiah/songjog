import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/auth/auth_service.dart';
import '../../application/sale/sale_service.dart';
import '../../data/remote/api_client.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Maps an API failure to a plain, localized sentence. Server details never
/// reach the screen.
String apiFailureText(Object error, AppLocale locale) {
  final kind = error is ApiException ? error.kind : ApiFailureKind.server;
  return AppText.get(locale, 'api_error_${kind.name}');
}

/// Phone number, then a six-digit code sent by SMS. Signing in adds an
/// online account; it never moves or deletes local records.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;
  int _wait = 0;
  Timer? _timer;

  String t(String key) => AppText.get(widget.locale, key);
  AuthService get _auth => widget.services.auth;

  @override
  void initState() {
    super.initState();
    _phone.addListener(() => setState(() {}));
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _phoneDigits => toLatinDigits(_phone.text).replaceAll(RegExp(r'[^0-9+]'), '');
  bool get _phoneLooksValid => RegExp(r'^(\+?88)?01[3-9]\d{8}$').hasMatch(_phoneDigits);
  bool get _codeLooksValid => RegExp(r'^\d{6}$').hasMatch(toLatinDigits(_code.text.trim()));

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _wait = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
      if (_wait == 0) timer.cancel();
    });
  }

  Future<void> _sendCode() async {
    if (!_phoneLooksValid || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _auth.requestCode(_phoneDigits);
      if (!mounted) return;
      switch (result.status) {
        case OtpRequestStatus.sent:
          setState(() => _codeSent = true);
          _startCountdown(result.retryAfterSeconds > 0 ? result.retryAfterSeconds : 60);
        case OtpRequestStatus.rateLimited:
          setState(() => _error = t('otp_rate_limited'));
          _startCountdown(result.retryAfterSeconds);
        case OtpRequestStatus.invalidPhone:
          setState(() => _error = t('phone_invalid'));
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiFailureText(e, widget.locale));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await _auth.signInWithGoogle();
      if (!mounted) return;
      switch (status) {
        case GoogleSignInStatus.authenticated:
          Navigator.of(context).pop(true);
          return;
        case GoogleSignInStatus.cancelled:
          break;
        case GoogleSignInStatus.notConfigured:
          setState(() => _error = t('google_not_configured'));
        case GoogleSignInStatus.unavailable:
          setState(() => _error = t('google_unavailable'));
        case GoogleSignInStatus.rateLimited:
          setState(() => _error = t('otp_rate_limited'));
        case GoogleSignInStatus.rejected:
          setState(() => _error = t('google_rejected'));
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiFailureText(e, widget.locale));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (!_codeLooksValid || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await _auth.verifyCode(_phoneDigits, toLatinDigits(_code.text.trim()));
      if (!mounted) return;
      switch (status) {
        case OtpVerifyStatus.authenticated:
          Navigator.of(context).pop(true);
          return;
        case OtpVerifyStatus.expired:
          setState(() => _error = t('otp_expired'));
        case OtpVerifyStatus.tooManyAttempts:
          setState(() => _error = t('otp_too_many'));
        case OtpVerifyStatus.rateLimited:
          setState(() => _error = t('otp_rate_limited'));
        case OtpVerifyStatus.invalidPhone:
          setState(() => _error = t('phone_invalid'));
        case OtpVerifyStatus.invalidCode:
          setState(() => _error = t('otp_invalid'));
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiFailureText(e, widget.locale));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final configured = widget.services.api.isConfigured;
    return Scaffold(
      appBar: AppBar(title: Text(t('sign_in_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Icon(Icons.lock_outline, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: Space.md),
            Text(t('sign_in_heading'), style: text.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: Space.sm),
            Text(t('sign_in_explainer'), textAlign: TextAlign.center),
            const SizedBox(height: Space.lg),
            if (!configured)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cloud_off_outlined),
                  title: Text(t('online_not_configured_title')),
                  subtitle: Text(t('online_not_configured_message')),
                ),
              )
            else ...[
              if (_auth.googleAvailable && !_codeSent) ...[
                FilledButton.icon(
                  key: const Key('google_sign_in'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                  onPressed: _busy ? null : _google,
                  icon: const Icon(Icons.account_circle_outlined),
                  label: Text(t('sign_in_google')),
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                      child: Text(t('or_with_phone'), style: text.bodySmall),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: Space.md),
              ],
              TextField(
                controller: _phone,
                enabled: !_codeSent && !_busy,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: InputDecoration(
                  labelText: t('phone'),
                  hintText: '01XXXXXXXXX',
                  prefixIcon: const Icon(Icons.phone_android),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_codeSent) ...[
                const SizedBox(height: Space.md),
                TextField(
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  decoration: InputDecoration(
                    labelText: t('otp_code'),
                    helperText: t('otp_sent_to').replaceFirst('{phone}', _phone.text.trim()),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: Space.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              ],
              const SizedBox(height: Space.md),
              FilledButton(
                style: _auth.googleAvailable
                    ? FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(Space.touch),
                        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                        foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                      )
                    : FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                onPressed: _busy
                    ? null
                    : _codeSent
                        ? (_codeLooksValid ? _verify : null)
                        : (_phoneLooksValid && _wait == 0 ? _sendCode : null),
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(t(_codeSent ? 'verify_code' : 'send_code')),
              ),
              if (_codeSent) ...[
                const SizedBox(height: Space.sm),
                TextButton(
                  onPressed: _busy || _wait > 0 ? null : _sendCode,
                  child: Text(_wait > 0
                      ? t('resend_in').replaceFirst('{seconds}', formatCount(_wait, widget.locale))
                      : t('resend_code')),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _codeSent = false;
                            _code.clear();
                            _error = null;
                          }),
                  child: Text(t('change_phone')),
                ),
              ],
            ],
            const SizedBox(height: Space.lg),
            Text(t('local_data_stays'), style: text.bodySmall, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
