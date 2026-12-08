import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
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
  final _codeController = TextEditingController();
  bool _submitting = false;
  bool _showCode = false;
  Failure? _failure;

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _formKey.currentState?.validate() != true) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .login(
          _nameController.text.trim(),
          _passwordController.text,
          _codeController.text.isEmpty ? null : _codeController.text,
        );
    if (!mounted) return;
    _passwordController.clear();
    _codeController.clear();
    setState(() {
      _submitting = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: ClipRRect(
                        borderRadius: AppRadius.lgAll,
                        child: BrandMark(
                          width: 176,
                          variant: BrandMarkVariant.horizontal,
                        ),
                      ),
                    ),
                    const Gap(AppSpacing.md),
                    Center(child: BrandStatus(l10n.staffRole)),
                    Text(
                      l10n.loginTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const Gap(AppSpacing.xs),
                    Text(
                      l10n.loginSubtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Gap(AppSpacing.xl),
                    AppTextField(
                      label: l10n.staffLoginName,
                      controller: _nameController,
                      prefixIcon: Icons.badge_outlined,
                      enabled: !_submitting,
                      textInputAction: TextInputAction.next,
                      validator: (value) =>
                          (value == null ||
                              value.trim().length < 3 ||
                              value.trim().length > 64)
                          ? l10n.staffLoginNameInvalid
                          : null,
                    ),
                    const Gap(AppSpacing.md),
                    AppTextField(
                      label: l10n.passwordLabel,
                      controller: _passwordController,
                      prefixIcon: Icons.lock_outline,
                      obscurable: true,
                      enabled: !_submitting,
                      textInputAction: _showCode
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onSubmitted: _showCode ? null : (_) => _submit(),
                      validator: (value) =>
                          (value == null || value.isEmpty || value.length > 256)
                          ? l10n.staffPasswordRequired
                          : null,
                    ),
                    if (_showCode) ...[
                      const Gap(AppSpacing.md),
                      AppTextField(
                        label: l10n.staffMfaCode,
                        controller: _codeController,
                        prefixIcon: Icons.security_outlined,
                        obscurable: true,
                        enabled: !_submitting,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        validator: (value) =>
                            value != null &&
                                RegExp(r'^[0-9]{6}$').hasMatch(value)
                            ? null
                            : l10n.staffMfaInvalid,
                      ),
                    ] else
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _showCode = true),
                        child: Text(l10n.staffUseAuthenticator),
                      ),
                    if (_failure case final failure?)
                      Semantics(
                        liveRegion: true,
                        child: Text(switch (failure) {
                          ServerFailure(statusCode: 401) =>
                            l10n.staffCredentialsRejected,
                          ServerFailure(statusCode: 429) => l10n.staffThrottled,
                          ServerFailure(code: 'API_ORIGIN_REQUIRED') =>
                            l10n.staffApiRequired,
                          _ => failure.localizedMessage(context),
                        }, style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    const Gap(AppSpacing.xl),
                    AppButton(
                      label: l10n.loginButton,
                      onPressed: _submit,
                      isLoading: _submitting,
                      expanded: true,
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
