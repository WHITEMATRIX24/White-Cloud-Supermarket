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

IconData _roleIcon(StaffRole role) => switch (role) {
  StaffRole.receiver => Icons.inventory_2_outlined,
  StaffRole.picker => Icons.shopping_cart_checkout_rounded,
  StaffRole.rider => Icons.delivery_dining_rounded,
  StaffRole.callDesk => Icons.headset_mic_outlined,
  StaffRole.manager => Icons.fact_check_outlined,
  StaffRole.superAdmin => Icons.admin_panel_settings_outlined,
};

String _roleDescription(BuildContext context, StaffRole role) => switch (role) {
  StaffRole.receiver => context.l10n.workspaceReceiving,
  StaffRole.picker => context.l10n.workspacePicking,
  StaffRole.rider => context.l10n.workspaceRider,
  StaffRole.callDesk => context.l10n.workspaceCallDesk,
  StaffRole.manager => context.l10n.workspaceManager,
  StaffRole.superAdmin => context.l10n.workspaceAdmin,
};

class _WorkspaceBanner extends StatelessWidget {
  const _WorkspaceBanner({
    required this.name,
    required this.caption,
    this.onSwitch,
  });

  final String name;
  final String caption;
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
    child: BrandShowcase(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 23),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: BrandShowcaseMark(width: 170)),
            const Gap(AppSpacing.md),
            Row(
              children: [
                const Icon(Icons.storefront_outlined, color: Colors.white),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: Text(
                    caption,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onSwitch != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: BrandShowcase.teal,
                    ),
                    onPressed: onSwitch,
                    child: Text(context.l10n.staffChangeWorkspace),
                  ),
              ],
            ),
            const Gap(AppSpacing.sm),
            Text(
              context.l10n.workspaceWelcome(name),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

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
      backgroundColor: Theme.of(context).brightness == Brightness.light
          ? const Color(0xffefedfb)
          : null,
      body: SafeArea(
        child: ListView(
          children: [
            if (identity != null)
              _WorkspaceBanner(
                name: identity.name,
                caption: context.l10n.staffOperations,
              ),
            const Gap(AppSpacing.md),
            if (_checking)
              LinearProgressIndicator(
                semanticsLabel: context.l10n.staffRestoring,
              ),
            if (_message case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            if (scoped.isEmpty)
              EmptyView(message: context.l10n.staffNoAssignments),
            for (final entry in scoped.entries)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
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
                      Card(
                        color: BrandShowcase.paper,
                        elevation: 3,
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: ListTile(
                          enabled: !_checking,
                          contentPadding: const EdgeInsets.all(AppSpacing.sm),
                          leading: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: grant.role.index.isEven
                                    ? const [
                                        Color(0xff46c8c5),
                                        Color(0xff137581),
                                      ]
                                    : const [
                                        Color(0xff8f7de9),
                                        Color(0xff4c3aae),
                                      ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: AppRadius.mdAll,
                            ),
                            child: Icon(
                              _roleIcon(grant.role),
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            staffRoleLabel(context, grant.role),
                            style: const TextStyle(
                              color: BrandShowcase.ink,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          subtitle: Text(
                            _roleDescription(context, grant.role),
                            style: const TextStyle(color: Color(0xff4d476b)),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: BrandShowcase.ink,
                          ),
                          onTap: () => _choose(grant),
                        ),
                      ),
                  ],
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
      backgroundColor: Theme.of(context).brightness == Brightness.light
          ? const Color(0xffefedfb)
          : null,
      body: SafeArea(
        child: ListView(
          key: ValueKey((identity.id, grant)),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            _WorkspaceBanner(
              name: identity.name,
              caption: grant.storeId == null
                  ? role
                  : identity.stores[grant.storeId]?.name ?? grant.storeId!,
              onSwitch: () {
                ref.read(selectedGrantProvider.notifier).clear();
                context.go(AppRoute.selection.path);
              },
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
