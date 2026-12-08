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
    final theme = WhiteCloudTheme.light();

    return Scaffold(
      backgroundColor: const Color(0xff282564),
      body: BrandShowcase(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 465),
                child: Column(
                  children: [
                    const BrandShowcaseMark(width: 214),
                    const Gap(AppSpacing.md),
                    Text(
                      l10n.staffOperations,
                      style: const TextStyle(
                        color: BrandShowcase.teal,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const Gap(AppSpacing.md),
                    if (MediaQuery.sizeOf(context).height >= 690)
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpacing.md,
                        runSpacing: AppSpacing.sm,
                        children: [
                          _OperationsTile(
                            Icons.inventory_2_outlined,
                            l10n.staffReceiver,
                          ),
                          _OperationsTile(
                            Icons.fact_check_outlined,
                            l10n.staffTasks,
                          ),
                          _OperationsTile(
                            Icons.local_shipping_outlined,
                            l10n.staffRider,
                          ),
                        ],
                      ),
                    const Gap(AppSpacing.lg),
                    Theme(
                      data: theme,
                      child: Material(
                        color: BrandShowcase.paper,
                        elevation: 10,
                        borderRadius: BorderRadius.circular(27),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: CircleAvatar(
                                    backgroundColor: Color(0xffd6f3f4),
                                    foregroundColor: BrandShowcase.ink,
                                    child: Icon(Icons.verified_user_outlined),
                                  ),
                                ),
                                const Gap(AppSpacing.sm),
                                Text(
                                  l10n.loginTitle,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w900),
                                ),
                                const Gap(AppSpacing.xs),
                                Text(
                                  l10n.loginSubtitle,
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
                                  textInputAction: TextInputAction.next,
                                  validator: (value) =>
                                      (value == null ||
                                          value.isEmpty ||
                                          value.length > 256)
                                      ? l10n.staffPasswordRequired
                                      : null,
                                ),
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
                                      value == null ||
                                          value.isEmpty ||
                                          RegExp(r'^[0-9]{6}$').hasMatch(value)
                                      ? null
                                      : l10n.staffMfaInvalid,
                                ),
                                const Gap(AppSpacing.xs),
                                Text(
                                  l10n.staffMfaHint,
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (_failure case final failure?)
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      switch (failure) {
                                        ServerFailure(statusCode: 401) =>
                                          l10n.staffCredentialsRejected,
                                        ServerFailure(statusCode: 429) =>
                                          l10n.staffThrottled,
                                        ServerFailure(
                                          code: 'API_ORIGIN_REQUIRED',
                                        ) =>
                                          l10n.staffApiRequired,
                                        _ => failure.localizedMessage(context),
                                      },
                                      style: TextStyle(
                                        color: theme.colorScheme.error,
                                      ),
                                    ),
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

class _OperationsTile extends StatelessWidget {
  const _OperationsTile(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    width: 82,
    padding: const EdgeInsets.symmetric(
      vertical: AppSpacing.sm,
      horizontal: AppSpacing.xs,
    ),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xff5f56ae), Color(0xff403886)],
      ),
      border: Border.all(color: const Color(0xff928adb)),
      borderRadius: AppRadius.lgAll,
    ),
    child: Column(
      children: [
        Icon(icon, size: 27, color: BrandShowcase.teal),
        const Gap(AppSpacing.xs),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 11),
        ),
      ],
    ),
  );
}
