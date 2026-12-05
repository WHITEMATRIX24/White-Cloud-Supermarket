import 'package:flutter/material.dart';
import 'package:white_cloud_customer/core/theme/app_spacing.dart';
import 'package:white_cloud_customer/core/widgets/widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

/// A living catalog of the shared widget kit.
///
/// Every reusable component appears here at least once, so the gallery doubles
/// as documentation and as a smoke test surface. When you add a component to
/// `core/widgets/`, add it here too.
class ComponentsGalleryPage extends StatelessWidget {
  const ComponentsGalleryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.componentsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          SectionHeader(title: l10n.componentsButtons),
          const Gap(AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppButton(label: 'Primary', onPressed: () {}),
              AppButton(
                label: 'Secondary',
                onPressed: () {},
                variant: AppButtonVariant.secondary,
              ),
              AppButton(
                label: 'Outline',
                onPressed: () {},
                variant: AppButtonVariant.outline,
              ),
              AppButton(
                label: 'Text',
                onPressed: () {},
                variant: AppButtonVariant.text,
              ),
              const AppButton(
                label: 'Loading',
                onPressed: null,
                isLoading: true,
              ),
              AppButton(label: 'With icon', onPressed: () {}, icon: Icons.star),
            ],
          ),
          const Gap(AppSpacing.lg),

          SectionHeader(title: l10n.componentsInputs),
          const Gap(AppSpacing.sm),
          const AppTextField(
            label: 'Email',
            hint: 'you@example.com',
            prefixIcon: Icons.email_outlined,
          ),
          const Gap(AppSpacing.md),
          const AppTextField(
            label: 'Password',
            prefixIcon: Icons.lock_outline,
            obscurable: true,
          ),
          const Gap(AppSpacing.lg),

          SectionHeader(title: l10n.componentsFeedback),
          const Gap(AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppButton(
                label: 'Info',
                variant: AppButtonVariant.secondary,
                onPressed: () => context.showSnackBar(l10n.comingSoon),
              ),
              AppButton(
                label: 'Success',
                variant: AppButtonVariant.secondary,
                onPressed: () =>
                    context.showSnackBar('Saved!', type: SnackType.success),
              ),
              AppButton(
                label: 'Error',
                variant: AppButtonVariant.secondary,
                onPressed: () => context.showSnackBar(
                  'Something failed',
                  type: SnackType.error,
                ),
              ),
              AppButton(
                label: 'Confirm dialog',
                variant: AppButtonVariant.secondary,
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Delete item?',
                    message: 'This action cannot be undone.',
                    confirmLabel: 'Delete',
                    cancelLabel: l10n.cancel,
                    isDestructive: true,
                  );
                  if (context.mounted) {
                    context.showSnackBar(ok ? 'Confirmed' : 'Cancelled');
                  }
                },
              ),
            ],
          ),
          const Gap(AppSpacing.lg),

          SectionHeader(title: l10n.componentsData),
          const Gap(AppSpacing.sm),
          AppCard(
            onTap: () {},
            child: Row(
              children: [
                const AppAvatar(name: 'Ada Lovelace'),
                const Gap.h(AppSpacing.md),
                Expanded(
                  child: Text(
                    l10n.componentsCardExample,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          const Gap(AppSpacing.md),
          SizedBox(
            height: 280,
            child: EmptyView(
              message: l10n.emptyPosts,
              actionLabel: l10n.retry,
              onAction: () {},
            ),
          ),
        ],
      ),
    );
  }
}
