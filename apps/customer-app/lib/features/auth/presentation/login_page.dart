import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart'
    show BrandMark, BrandMarkVariant;
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/appearance.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/features/auth/domain/customer_auth.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';
import 'package:white_cloud_customer/l10n/language.dart';

class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    final strings = context.l10n;
    return Scaffold(
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [CustomerColors.violet, CustomerColors.deep],
            ),
          ),
          child: Stack(
            children: [
              const Positioned(
                bottom: -100,
                left: -87,
                child: _Orb(380, Color(0xff372f91)),
              ),
              const Positioned(
                bottom: -150,
                right: -110,
                child: _Orb(380, Color(0xff2eafa6)),
              ),
              const Positioned(
                top: 110,
                left: 45,
                child: _Orb(7, Color(0xffa8a0d3)),
              ),
              const Positioned(
                top: 72,
                right: 31,
                child: _Orb(12, Color(0xff5bcbc4)),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _EntryLogo(width: 258),
                      const SizedBox(height: 8),
                      Text(
                        strings.redesignCloudSupermarket.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: CustomerColors.teal,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3.4,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        strings.redesignSplash,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                        ),
                      ),
                      if (state.hasError) ...[
                        const SizedBox(height: 24),
                        Text(
                          strings.restoreUnavailable,
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () =>
                              ref.invalidate(authControllerProvider),
                          child: Text(strings.shopRetry),
                        ),
                      ] else
                        Semantics(label: strings.restoringSession),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb(this.diameter, this.color);

  final double diameter;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: diameter,
    height: diameter,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _EntryLogo extends StatelessWidget {
  const _EntryLogo({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => BrandMark(
    variant: BrandMarkVariant.horizontal,
    transparent: true,
    width: width,
  );
}

class _EntryHeading extends StatelessWidget {
  const _EntryHeading(this.first, this.second);

  final String first;
  final String second;

  @override
  Widget build(BuildContext context) {
    final latin = const [
      'en',
      'es',
    ].contains(Localizations.localeOf(context).languageCode);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: first),
          if (second.isNotEmpty) const TextSpan(text: '\n'),
          TextSpan(
            text: second,
            style: const TextStyle(color: CustomerColors.teal),
          ),
        ],
      ),
      style: TextStyle(
        fontSize: 36,
        color: Colors.white,
        height: latin ? 1.06 : 1.35,
        fontWeight: FontWeight.w800,
        letterSpacing: latin ? -1.5 : 0,
      ),
    );
  }
}

class _EntryLayout extends StatelessWidget {
  const _EntryLayout({required this.body, required this.footer});

  final Widget body;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: body),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 34),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: footer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _phoneFocus = FocusNode();
  final _codeFocus = FocusNode();
  final _form = GlobalKey<FormState>();
  OtpChallenge? _challenge;
  DateTime? _resendAt;
  Failure? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _phoneFocus.addListener(_handleFocusChange);
    _codeFocus.addListener(_handleFocusChange);
    _code.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneFocus
      ..removeListener(_handleFocusChange)
      ..dispose();
    _codeFocus
      ..removeListener(_handleFocusChange)
      ..dispose();
    _phone.dispose();
    _code
      ..removeListener(_handleFocusChange)
      ..dispose();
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
    if (_challenge != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _challenge != null) _codeFocus.requestFocus();
      });
    }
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

  void _continueAsGuest() {
    if (!_busy) context.go('/');
  }

  void _changeNumber() {
    _timer?.cancel();
    setState(() {
      _challenge = null;
      _resendAt = null;
      _error = null;
      _code.clear();
    });
  }

  void _back() {
    if (_busy) return;
    if (_challenge != null) {
      _changeNumber();
    } else if (context.canPop()) {
      context.pop();
    } else {
      final from = GoRouterState.of(context).uri.queryParameters['from'] ?? '/';
      context.go(
        Uri(path: '/welcome', queryParameters: {'from': from}).toString(),
      );
    }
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
    final error = expired
        ? strings.otpExpired
        : switch (_error) {
            null => null,
            NetworkFailure() => strings.shopOffline,
            ServerFailure(statusCode: 429) => strings.authThrottled,
            ServerFailure(statusCode: 401 || 422) => strings.otpRejected,
            _ => strings.shopUnavailable,
          };
    final errorMessage = error == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          );

    return _EntryLayout(
      body: AutofillGroup(
        child: Form(
          key: _form,
          child: verifying
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CustomerBackButton(onPressed: _back),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              strings.redesignVerifyNumber,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      const CustomerBadge(
                        Icons.verified_user_outlined,
                        size: 68,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        strings.redesignCheckPhone,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        strings.verifyBody(masked),
                        style: TextStyle(color: context.wcMuted),
                      ),
                      const SizedBox(height: 20),
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          ExcludeSemantics(
                            child: Row(
                              spacing: 8,
                              children: [
                                for (var index = 0; index < 6; index++)
                                  Expanded(
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 140,
                                      ),
                                      height: 58,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: context.wcSurface,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color:
                                              _codeFocus.hasFocus &&
                                                  index == _code.text.length
                                              ? context.wcPrimary
                                              : context.wcBorder,
                                        ),
                                      ),
                                      child: Text(
                                        index < _code.text.length
                                            ? _code.text[index]
                                            : '',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.headlineSmall,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0,
                              alwaysIncludeSemantics: true,
                              child: TextFormField(
                                key: const ValueKey('otp'),
                                controller: _code,
                                focusNode: _codeFocus,
                                enabled: !_busy && !expired,
                                autofillHints: const [
                                  AutofillHints.oneTimeCode,
                                ],
                                keyboardType: TextInputType.number,
                                maxLength: 6,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: InputDecoration(
                                  labelText: strings.otpHint,
                                  counterText: '',
                                ),
                                validator: (value) => value?.length == 6
                                    ? null
                                    : strings.otpValidation,
                                onFieldSubmitted: (_) {
                                  if (!expired && _code.text.length == 6) {
                                    unawaited(_verify());
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                      Align(
                        child: TextButton.icon(
                          icon: const Icon(Icons.schedule_outlined, size: 16),
                          onPressed: _busy || wait > 0
                              ? null
                              : () => _send(resend: true),
                          label: Text(
                            wait > 0
                                ? strings.resendTimer(wait)
                                : strings.resendCode,
                          ),
                        ),
                      ),
                      ?errorMessage,
                    ],
                  ),
                )
              : Stack(
                  children: [
                    const Positioned.fill(
                      bottom: 174,
                      child: CustomerHero(
                        color: Color(0xff382f8f),
                        child: SizedBox.expand(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              CustomerBackButton(
                                onDark: true,
                                onPressed: _back,
                              ),
                              const ThemeToggle(onDark: true),
                            ],
                          ),
                          const SizedBox(height: 26),
                          const _EntryLogo(width: 150),
                          const SizedBox(height: 12),
                          _EntryHeading(
                            strings.redesignWelcomeBack,
                            strings.redesignBack,
                          ),
                          const SizedBox(height: 9),
                          Text(
                            strings.redesignLoginPrompt,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 24),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  LanguagePicker(enabled: !_busy),
                                  const SizedBox(height: 16),
                                  Text(
                                    strings.redesignMobile,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    key: const ValueKey('phone'),
                                    controller: _phone,
                                    focusNode: _phoneFocus,
                                    readOnly: _busy,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumberNational,
                                    ],
                                    keyboardType: TextInputType.phone,
                                    maxLength: 10,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    decoration: InputDecoration(
                                      prefixText: '+91  ',
                                      counterText: '',
                                      hintText: strings.mobileHintFocused,
                                    ),
                                    validator: (value) =>
                                        RegExp(
                                          r'^[6-9][0-9]{9}$',
                                        ).hasMatch(value ?? '')
                                        ? null
                                        : strings.mobileValidation,
                                    onFieldSubmitted: (_) {
                                      if (wait <= 0) unawaited(_send());
                                    },
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    strings.loginBody,
                                    style: TextStyle(color: context.wcMuted),
                                  ),
                                  ?errorMessage,
                                  const SizedBox(height: 14),
                                  CustomerPrimaryButton(
                                    label: _busy
                                        ? strings.shopWorking
                                        : strings.redesignSendOtp,
                                    icon: Icons.arrow_forward_rounded,
                                    onPressed: _busy || wait > 0 ? null : _send,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
      footer: verifying
          ? [
              CustomerPrimaryButton(
                label: _busy ? strings.shopWorking : strings.redesignVerify,
                onPressed: _busy || expired || _code.text.length != 6
                    ? null
                    : _verify,
              ),
              TextButton(
                onPressed: _busy ? null : _changeNumber,
                child: Text(strings.redesignChangeNumber),
              ),
            ]
          : [
              OutlinedButton(
                onPressed: _busy ? null : _continueAsGuest,
                child: Text(strings.redesignContinueGuest),
              ),
            ],
    );
  }
}
