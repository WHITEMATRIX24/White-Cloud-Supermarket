import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/features/auth/domain/customer_auth.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

const _onboardingKey = 'customer.onboarded';

class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(authControllerProvider);
    return _AuthFrame(
      child: value.hasError
          ? Column(
              children: [
                Text(
                  context.l10n.restoreUnavailable,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: BrandMetrics.spacingMd),
                FilledButton(
                  onPressed: () => ref.invalidate(authControllerProvider),
                  child: Text(context.l10n.shopRetry),
                ),
              ],
            )
          : Semantics(
              label: context.l10n.restoringSession,
              child: const CircularProgressIndicator(),
            ),
    );
  }
}

class OnboardingPage extends ConsumerWidget {
  const OnboardingPage(this.next, {super.key});
  final String next;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _AuthFrame(
    artwork: const _WelcomeArtwork(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.onboardHeading,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: BrandMetrics.spacingSm),
        Text(context.l10n.onboardBody),
        const SizedBox(height: BrandMetrics.spacingLg),
        FilledButton(
          onPressed: () async {
            await ref
                .read(keyValueStoreProvider)
                .setBool(_onboardingKey, value: true);
            if (context.mounted) {
              ref.invalidate(hasOnboardedProvider);
              context.go(next);
            }
          },
          child: Text(context.l10n.shopContinue),
        ),
      ],
    ),
  );
}

final hasOnboardedProvider = FutureProvider<bool>((ref) async {
  return (await ref.watch(keyValueStoreProvider).getBool(_onboardingKey)) ??
      false;
});

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  OtpChallenge? _challenge;
  DateTime? _resendAt;
  Failure? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send({bool resend = false}) async {
    if (_busy || (!resend && !(_form.currentState?.validate() ?? false))) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(customerAuthProvider)
        .requestOtp('+91${_phone.text.trim()}');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull;
      if (result.valueOrNull case final challenge?) {
        _challenge = challenge;
        _resendAt = DateTime.now().add(const Duration(seconds: 30));
        _code.clear();
      } else if (_error case ServerFailure(:final retryAfter?)) {
        _resendAt = DateTime.now().add(retryAfter);
      }
    });
    _timer?.cancel();
    if (_challenge != null || _resendAt != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _verify() async {
    final challenge = _challenge;
    if (_busy ||
        challenge == null ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .confirm(challenge.id, _code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final verifying = _challenge != null;
    final now = DateTime.now();
    final expired = _challenge?.expiresAt.isBefore(now) ?? false;
    final wait = _resendAt?.difference(now).inSeconds ?? 0;
    final masked = _phone.text.length >= 4
        ? _phone.text.substring(_phone.text.length - 4)
        : '';
    return _AuthFrame(
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                verifying ? strings.verifyHeading : strings.loginHeading,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: BrandMetrics.spacingSm),
              Text(verifying ? strings.verifyBody(masked) : strings.loginBody),
              const SizedBox(height: BrandMetrics.spacingLg),
              if (verifying)
                TextFormField(
                  key: const ValueKey('otp'),
                  controller: _code,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(labelText: strings.otpField),
                  validator: (value) =>
                      value?.length == 6 ? null : strings.otpValidation,
                  onFieldSubmitted: (_) {
                    if (!expired) unawaited(_verify());
                  },
                )
              else
                TextFormField(
                  key: const ValueKey('phone'),
                  controller: _phone,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: strings.mobileField,
                    prefixText: '+91  ',
                  ),
                  validator: (value) =>
                      RegExp(r'^[6-9][0-9]{9}$').hasMatch(value ?? '')
                      ? null
                      : strings.mobileValidation,
                  onFieldSubmitted: (_) {
                    if (wait <= 0) unawaited(_send());
                  },
                ),
              if (_error != null || expired)
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: BrandMetrics.spacingMd,
                  ),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      expired
                          ? strings.otpExpired
                          : switch (_error) {
                              NetworkFailure() => strings.shopOffline,
                              ServerFailure(statusCode: 429) =>
                                strings.authThrottled,
                              ServerFailure(statusCode: 401 || 422) =>
                                strings.otpRejected,
                              _ => strings.shopUnavailable,
                            },
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _busy || expired || (!verifying && wait > 0)
                    ? null
                    : verifying
                    ? _verify
                    : _send,
                child: Text(
                  _busy
                      ? strings.shopWorking
                      : verifying
                      ? strings.verifyAction
                      : strings.sendCode,
                ),
              ),
              if (verifying) ...[
                TextButton(
                  onPressed: _busy || wait > 0
                      ? null
                      : () => _send(resend: true),
                  child: Text(
                    wait > 0 ? strings.resendTimer(wait) : strings.resendCode,
                  ),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _challenge = null;
                          _error = null;
                          _resendAt = null;
                        }),
                  child: Text(strings.editMobile),
                ),
              ],
              if (!verifying)
                TextButton(
                  onPressed: _busy ? null : () => context.go('/'),
                  child: Text(strings.shopBrowse),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeArtwork extends StatelessWidget {
  const _WelcomeArtwork();

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 4 / 3,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(BrandMetrics.radiusCard),
      child: Image.asset(
        'assets/editorial/grocery-welcome.webp',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    ),
  );
}

class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.child, this.artwork});
  final Widget child;
  final Widget? artwork;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(BrandMetrics.spacingLg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                const BrandMark(
                  width: 176,
                  variant: BrandMarkVariant.horizontal,
                ),
                if (artwork case final image?) ...[
                  const SizedBox(height: BrandMetrics.spacingMd),
                  image,
                ],
                const SizedBox(height: BrandMetrics.spacingXl),
                child,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
