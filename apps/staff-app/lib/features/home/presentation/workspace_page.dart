import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/app/router/app_routes.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/assisted/presentation/call_desk_panel.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/operations/presentation/manager_inventory_panel.dart';
import 'package:white_cloud_staff/features/operations/presentation/task_panel.dart';
import 'package:white_cloud_staff/features/receiving/presentation/count_panel.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiver_panel.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

String staffRoleLabel(BuildContext context, StaffRole role) => switch (role) {
  StaffRole.receiver => context.l10n.staffReceiver,
  StaffRole.picker => context.l10n.staffPicker,
  StaffRole.rider => context.l10n.staffRider,
  StaffRole.callDesk => context.l10n.staffCallDesk,
  StaffRole.manager => context.l10n.staffManager,
  StaffRole.superAdmin => context.l10n.staffSuperAdmin,
};

class StaffSplashPage extends ConsumerWidget {
  const StaffSplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(width: 220),
                const Gap(AppSpacing.lg),
                if (state.hasError)
                  ErrorView(
                    message: switch (state.error) {
                      final Failure failure => failure.localizedMessage(
                        context,
                      ),
                      _ => context.l10n.errorUnknown,
                    },
                    onRetry: () => ref.invalidate(authControllerProvider),
                  )
                else
                  CircularProgressIndicator(
                    semanticsLabel: context.l10n.staffRestoring,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WorkspaceSelectionPage extends ConsumerStatefulWidget {
  const WorkspaceSelectionPage({super.key});

  @override
  ConsumerState<WorkspaceSelectionPage> createState() =>
      _WorkspaceSelectionPageState();
}

class _WorkspaceSelectionPageState
    extends ConsumerState<WorkspaceSelectionPage> {
  bool _checking = false;
  String? _message;

  Future<void> _choose(StaffGrant grant) async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _message = null;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .refreshIdentity();
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _checking = false;
        _message = failure.localizedMessage(context);
      });
      return;
    }
    if (!ref.read(selectedGrantProvider.notifier).select(grant)) {
      setState(() {
        _checking = false;
        _message = context.l10n.staffAssignmentChanged;
      });
      return;
    }
    context.go(AppRoute.home.path);
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(authControllerProvider).asData?.value;
    final grants = identity?.grants ?? const <StaffGrant>[];
    final scoped = <String?, Set<StaffGrant>>{};
    for (final grant in grants) {
      scoped.putIfAbsent(grant.storeId, () => {}).add(grant);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.staffChooseWorkspace),
        actions: [
          IconButton(
            tooltip: context.l10n.tabProfile,
            onPressed: () => context.push(AppRoute.profile.path),
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const Center(
              child: BrandMark(
                variant: BrandMarkVariant.horizontal,
                width: 156,
                height: 34,
              ),
            ),
            const Gap(AppSpacing.lg),
            if (_checking)
              LinearProgressIndicator(
                semanticsLabel: context.l10n.staffRestoring,
              ),
            if (_message case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            if (scoped.isEmpty)
              EmptyView(message: context.l10n.staffNoAssignments),
            for (final entry in scoped.entries)
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(
                          entry.key == null
                              ? context.l10n.staffGlobal
                              : identity?.stores[entry.key]?.name ??
                                    context.l10n.staffAssignedStore,
                        ),
                        subtitle: switch (identity?.stores[entry.key]) {
                          final store? => Text(
                            '${store.code} · ${store.active ? context.l10n.staffStoreActive : context.l10n.staffStoreInactive}',
                          ),
                          null => entry.key == null ? null : Text(entry.key!),
                        },
                      ),
                      for (final grant in entry.value)
                        ListTile(
                          enabled: !_checking,
                          title: Text(staffRoleLabel(context, grant.role)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _choose(grant),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class StaffWorkspacePage extends ConsumerWidget {
  const StaffWorkspacePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grant = ref.watch(selectedGrantProvider);
    final identity = ref.watch(authControllerProvider).asData?.value;
    if (grant == null || identity == null || !identity.grants.contains(grant)) {
      return const SizedBox.shrink();
    }
    final role = staffRoleLabel(context, grant.role);
    return Scaffold(
      appBar: AppBar(
        leading: const Center(
          child: BrandMark(variant: BrandMarkVariant.symbol, width: 40),
        ),
        title: Text(role),
        actions: [
          IconButton(
            tooltip: context.l10n.tabProfile,
            onPressed: () => context.push(AppRoute.profile.path),
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          key: ValueKey((identity.id, grant)),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Card(
              margin: EdgeInsets.zero,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      grant.storeId == null
                          ? role
                          : identity.stores[grant.storeId]?.name ??
                                grant.storeId!,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const Gap(AppSpacing.xs),
                    Text(identity.name),
                    TextButton.icon(
                      onPressed: () {
                        ref.read(selectedGrantProvider.notifier).clear();
                        context.go(AppRoute.selection.path);
                      },
                      icon: const Icon(Icons.swap_horiz),
                      label: Text(context.l10n.staffChangeWorkspace),
                    ),
                  ],
                ),
              ),
            ),
            const Gap(AppSpacing.md),
            if (grant.storeId case final store?)
              _workspace((
                staffId: identity.id,
                storeId: store,
                role: grant.role,
              ))
            else
              Text(context.l10n.staffOperationalPending),
          ],
        ),
      ),
    );
  }

  Widget _workspace(StaffScope scope) => switch (scope.role) {
    StaffRole.receiver => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReceiverPanel(scope),
        const Gap(AppSpacing.lg),
        CountPanel(scope),
      ],
    ),
    StaffRole.picker || StaffRole.rider => TaskPanel(scope),
    StaffRole.manager => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TaskPanel(scope),
        const Gap(AppSpacing.lg),
        ManagerInventoryPanel(scope),
      ],
    ),
    StaffRole.callDesk => CallDeskPanel(scope),
    StaffRole.superAdmin => const SizedBox.shrink(),
  };
}
