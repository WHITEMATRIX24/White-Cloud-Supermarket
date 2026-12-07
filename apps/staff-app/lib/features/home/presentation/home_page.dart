import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/app/router/app_routes.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

/// The "Home" tab: a small dashboard linking to the example screens.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const Gap(AppSpacing.sm),
          const Center(
            child: BrandMark(variant: BrandMarkVariant.horizontal, width: 180),
          ),
          const Gap(AppSpacing.sm),
          Center(child: BrandStatus(l10n.staffRole)),
          const Gap(AppSpacing.md),
          Text(
            l10n.homeWelcome,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const Gap(AppSpacing.xs),
          Text(
            l10n.homeSubtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Gap(AppSpacing.xl),
          _NavCard(
            icon: Icons.add_circle_outline,
            title: l10n.counterTitle,
            subtitle: l10n.homeCounterSubtitle,
            onTap: () => context.pushNamed(AppRoute.counter.name),
          ),
          const Gap(AppSpacing.md),
          _NavCard(
            icon: Icons.widgets_outlined,
            title: l10n.componentsTitle,
            subtitle: l10n.homeComponentsSubtitle,
            onTap: () => context.pushNamed(AppRoute.components.name),
          ),
        ],
      ),
    );
  }
}

class _NavCard extends StatelessWidget {
  const _NavCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const Gap.h(AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
