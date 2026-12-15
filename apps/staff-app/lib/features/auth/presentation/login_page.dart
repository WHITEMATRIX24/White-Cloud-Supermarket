import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  final List<TextEditingController> _otpControllers = List.generate(
    6,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  bool _obscured = true;
  bool _mfaStep = false;
  bool _submitting = false;
  Failure? _failure;

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _otpCode => _otpControllers.map((c) => c.text.trim()).join();

  void _clearOtp() {
    for (final c in _otpControllers) {
      c.clear();
    }
  }

  String _errorMessage(BuildContext context, Failure failure) {
    final l10n = context.l10n;
    return switch (failure) {
      ServerFailure(statusCode: 401) => l10n.staffCredentialsRejected,
      ServerFailure(statusCode: 429) => l10n.staffThrottled,
      ServerFailure(code: 'API_ORIGIN_REQUIRED') => l10n.staffApiRequired,
      _ => failure.localizedMessage(context),
    };
  }

  Future<void> _submit({bool withMfa = false}) async {
    if (_submitting) return;
    if (!withMfa && _formKey.currentState?.validate() != true) return;
    final code = withMfa ? _otpCode : null;
    if (withMfa && !RegExp(r'^[0-9]{6}$').hasMatch(code ?? '')) {
      setState(() {
        _failure = const ServerFailure(code: 'MFA_INVALID');
      });
      return;
    }

    setState(() {
      _submitting = true;
      _failure = null;
    });

    final failure = await ref
        .read(authControllerProvider.notifier)
        .login(_nameController.text.trim(), _passwordController.text, code);
    if (!mounted) return;
    _clearOtp();
    if (!withMfa &&
        failure is ServerFailure &&
        failure.code == 'MFA_REQUIRED') {
      setState(() {
        _submitting = false;
        _failure = null;
        _mfaStep = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otpFocusNodes.first.requestFocus();
      });
      return;
    }
    _passwordController.clear();
    setState(() {
      _submitting = false;
      _failure = failure;
      if (failure != null) _mfaStep = false;
    });
  }

  void _showHelpDialog() {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.staffNeedHelpSignIn),
        content: Text(l10n.staffHelpSignInBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.staffConfirm),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      _mfaStep ? _buildMfaScreen(context) : _buildCredentialsScreen(context);

  Widget _buildCredentialsScreen(BuildContext context) {
    final l10n = context.l10n;
    const verticalGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [StaffColors.violet, StaffColors.deep],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: StaffColors.canvas,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(gradient: verticalGradient),
                child: Stack(
                  children: [
                    Positioned(
                      right: -70,
                      top: -40,
                      child: IgnorePointer(
                        child: Container(
                          width: 240,
                          height: 240,
                          decoration: const BoxDecoration(
                            color: Color(0x14ffffff),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const BrandMark(
                                  variant: BrandMarkVariant.horizontal,
                                  transparent: true,
                                  height: 30,
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0x2effffff),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    l10n.staffBadgeLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  l10n.staffSignInHeadline,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    height: 1.05,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.0,
                                  ),
                                ),
                                Text(
                                  l10n.staffSignInHighlight,
                                  style: const TextStyle(
                                    color: StaffColors.teal,
                                    fontSize: 34,
                                    height: 1.08,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.0,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  l10n.staffSignInBody,
                                  style: const TextStyle(
                                    color: Color(0xffe1dff7),
                                    fontSize: 14.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 68,
                      decoration: const BoxDecoration(
                        color: StaffColors.deep,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1f26216a),
                                blurRadius: 28,
                                offset: Offset(0, 12),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(22),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _FieldLabel(l10n.staffCredentialLabel),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _nameController,
                                  enabled: !_submitting,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    prefixIcon: Icon(
                                      Icons.person_outline_rounded,
                                      color: StaffColors.muted,
                                    ),
                                  ),
                                  validator: (value) =>
                                      (value == null ||
                                          value.trim().length < 3 ||
                                          value.trim().length > 64)
                                      ? l10n.staffLoginNameInvalid
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                _FieldLabel(l10n.passwordLabel),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _passwordController,
                                  enabled: !_submitting,
                                  obscureText: _obscured,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                      color: StaffColors.muted,
                                    ),
                                    suffixIcon: TextButton(
                                      onPressed: () => setState(
                                        () => _obscured = !_obscured,
                                      ),
                                      child: Text(
                                        _obscured
                                            ? l10n.staffPasswordShow
                                            : l10n.staffPasswordHide,
                                      ),
                                    ),
                                  ),
                                  validator: (value) =>
                                      (value == null ||
                                          value.isEmpty ||
                                          value.length > 256)
                                      ? l10n.staffPasswordRequired
                                      : null,
                                ),
                                if (_failure case final failure?) ...[
                                  const SizedBox(height: 14),
                                  Semantics(
                                    liveRegion: true,
                                    child: StaffNoticeBanner(
                                      icon: Icons.error_outline_rounded,
                                      title: _errorMessage(context, failure),
                                      tone: StaffNoticeTone.danger,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 20),
                                StaffPrimaryButton(
                                  label: l10n.staffSignInSecurely,
                                  showIcon: false,
                                  isLoading: _submitting,
                                  onPressed: _submit,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
                    child: Column(
                      children: [
                        StaffNoticeBanner(
                          icon: Icons.verified_user_outlined,
                          title: l10n.staffRoleAccessNote,
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _showHelpDialog,
                          child: Text(l10n.staffNeedHelpSignIn),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMfaScreen(BuildContext context) {
    final l10n = context.l10n;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: StaffColors.canvas,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 460,
                    minHeight: (viewport.maxHeight - 36).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              StaffBackButton(
                                onPressed: _submitting
                                    ? null
                                    : () {
                                        _passwordController.clear();
                                        _clearOtp();
                                        setState(() {
                                          _failure = null;
                                          _mfaStep = false;
                                        });
                                      },
                              ),
                              const SizedBox(width: 14),
                              Text(
                                l10n.staffVerificationTitle,
                                style: const TextStyle(
                                  color: StaffColors.ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          const Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: StaffIconBadge(
                              Icons.phonelink_lock_rounded,
                              tone: StaffPillTone.mint,
                              size: 56,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            l10n.staffMfaCode,
                            style: const TextStyle(
                              color: StaffColors.ink,
                              fontSize: 29,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.staffAuthStepSubtitle,
                            style: const TextStyle(
                              color: StaffColors.muted,
                              fontSize: 14.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              for (var i = 0; i < 6; i++) ...[
                                Expanded(
                                  child: _OtpDigitBox(
                                    controller: _otpControllers[i],
                                    focusNode: _otpFocusNodes[i],
                                    enabled: !_submitting,
                                    onChanged: (value) {
                                      final digits = value.replaceAll(
                                        RegExp(r'[^0-9]'),
                                        '',
                                      );
                                      if (digits.length > 1) {
                                        for (var j = 0; j < 6; j++) {
                                          _otpControllers[j].text =
                                              j < digits.length
                                              ? digits[j]
                                              : '';
                                        }
                                        final last =
                                            digits.length.clamp(1, 6) - 1;
                                        _otpFocusNodes[last].requestFocus();
                                      } else {
                                        if (_otpControllers[i].text != digits) {
                                          _otpControllers[i].text = digits;
                                        }
                                        if (digits.isNotEmpty && i < 5) {
                                          _otpFocusNodes[i + 1].requestFocus();
                                        } else if (digits.isEmpty && i > 0) {
                                          _otpFocusNodes[i - 1].requestFocus();
                                        }
                                      }
                                      setState(() => _failure = null);
                                    },
                                    onSubmitted: (_) {
                                      if (i == 5) _submit(withMfa: true);
                                    },
                                  ),
                                ),
                                if (i < 5) const SizedBox(width: 8),
                              ],
                            ],
                          ),
                          const SizedBox(height: 18),
                          StaffNoticeBanner(
                            icon: Icons.schedule_rounded,
                            title: l10n.staffCodesRefreshHint,
                          ),
                          if (_failure case final failure?) ...[
                            const SizedBox(height: 14),
                            Semantics(
                              liveRegion: true,
                              child: StaffNoticeBanner(
                                icon: Icons.error_outline_rounded,
                                title:
                                    failure is ServerFailure &&
                                        failure.code == 'MFA_INVALID'
                                    ? l10n.staffMfaInvalid
                                    : _errorMessage(context, failure),
                                tone: StaffNoticeTone.danger,
                              ),
                            ),
                          ],
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            StaffPrimaryButton(
                              label: l10n.staffVerifyContinue,
                              showIcon: false,
                              isLoading: _submitting,
                              onPressed: () => _submit(withMfa: true),
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: TextButton(
                                onPressed: _submitting
                                    ? null
                                    : () {
                                        _passwordController.clear();
                                        _clearOtp();
                                        setState(() {
                                          _failure = null;
                                          _mfaStep = false;
                                        });
                                      },
                                child: Text(l10n.staffBackToSignIn),
                              ),
                            ),
                          ],
                        ),
                      ),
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

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: StaffColors.muted,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _OtpDigitBox extends StatelessWidget {
  const _OtpDigitBox({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    enabled: enabled,
    textAlign: TextAlign.center,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.next,
    maxLength: 6,
    style: const TextStyle(
      color: StaffColors.ink,
      fontSize: 22,
      fontWeight: FontWeight.w800,
    ),
    decoration: InputDecoration(
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      fillColor: Colors.white,
      filled: true,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: StaffColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: StaffColors.indigo, width: 2),
      ),
    ),
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    onChanged: onChanged,
    onSubmitted: onSubmitted,
  );
}
