import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart'
    show BrandShowcase, BrandShowcaseMark, WhiteCloudTheme;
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
    return _CustomerSignInFrame(
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                verifying ? strings.verifyHeading : strings.loginHeading,
                style: const TextStyle(
                  color: BrandShowcase.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: BrandMetrics.spacingSm),
              Text(verifying ? strings.verifyBody(masked) : strings.loginBody),
              const SizedBox(height: BrandMetrics.spacingLg),
              TextFormField(
                key: const ValueKey('phone'),
                controller: _phone,
                readOnly: verifying || _busy,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: strings.mobileField,
                  prefixText: '+91  ',
                  prefixIcon: const Icon(Icons.phone_android_outlined),
                  counterText: '',
                ),
                validator: (value) =>
                    RegExp(r'^[6-9][0-9]{9}$').hasMatch(value ?? '')
                    ? null
                    : strings.mobileValidation,
                onFieldSubmitted: (_) {
                  if (!verifying && wait <= 0) unawaited(_send());
                },
              ),
              const SizedBox(height: BrandMetrics.spacingMd),
              TextFormField(
                key: const ValueKey('otp'),
                controller: _code,
                enabled: verifying && !_busy && !expired,
                autofillHints: const [AutofillHints.oneTimeCode],
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: strings.otpField,
                  prefixIcon: const Icon(Icons.lock_outline),
                  counterText: '',
                ),
                validator: (value) => !verifying || value?.length == 6
                    ? null
                    : strings.otpValidation,
                onFieldSubmitted: (_) {
                  if (!expired) unawaited(_verify());
                },
              ),
              const SizedBox(height: BrandMetrics.spacingMd),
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
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xff33dfd4),
                  foregroundColor: BrandShowcase.ink,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _busy || expired || (!verifying && wait > 0)
                    ? null
                    : verifying
                    ? _verify
                    : _send,
                icon: const Icon(Icons.arrow_forward_rounded),
                iconAlignment: IconAlignment.end,
                label: Text(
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
                          _code.clear();
                        }),
                  child: Text(strings.editMobile),
                ),
              ],
              if (!verifying) ...[
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(strings.newToWhiteCloud),
                    TextButton(
                      onPressed: _busy || wait > 0 ? null : _send,
                      child: Text(strings.createCustomerAccount),
                    ),
                  ],
                ),
                const Divider(),
                TextButton.icon(
                  onPressed: _busy ? null : () => context.go('/'),
                  icon: const Icon(Icons.storefront_outlined),
                  label: Text(strings.continueAsGuest),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerSignInFrame extends StatelessWidget {
  const _CustomerSignInFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xff282564),
      body: BrandShowcase(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: BrandShowcaseMark(width: 202)),
                    const SizedBox(height: 22),
                    LayoutBuilder(
                      builder: (context, constraints) => Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.welcomeTitle,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                const Text(
                                  'White Cloud',
                                  style: TextStyle(
                                    color: BrandShowcase.teal,
                                    fontSize: 27,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  strings.welcomeTagline,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                          if (constraints.maxWidth >= 290)
                            Image.asset(
                              'assets/editorial/grocery-cart.webp',
                              width: constraints.maxWidth * .42,
                              excludeFromSemantics: true,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Theme(
                      data: WhiteCloudTheme.light(),
                      child: Material(
                        color: BrandShowcase.paper,
                        elevation: 12,
                        shadowColor: const Color(0x604f47b6),
                        borderRadius: BorderRadius.circular(28),
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: child,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
