import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/app/router/app_routes.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/assisted/presentation/call_desk_panel.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/home/presentation/availability_card.dart';
import 'package:white_cloud_staff/features/operations/presentation/customer_returns_page.dart';
import 'package:white_cloud_staff/features/operations/presentation/manager_inventory_panel.dart';
import 'package:white_cloud_staff/features/operations/presentation/task_panel.dart';
import 'package:white_cloud_staff/features/profile/presentation/profile_page.dart';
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
  StaffRole.picker => Icons.format_list_bulleted_rounded,
  StaffRole.rider => Icons.local_shipping_outlined,
  StaffRole.callDesk => Icons.headset_mic_outlined,
  StaffRole.manager => Icons.verified_user_outlined,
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

class StaffSplashPage extends ConsumerWidget {
  const StaffSplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    final l10n = context.l10n;

    if (state.hasError) {
      final failure = state.error is Failure ? state.error as Failure : null;
      final isNetwork = failure is NetworkFailure;
      return Scaffold(
        backgroundColor: StaffColors.canvas,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: const BoxDecoration(
                        color: Color(0x163d3498),
                        shape: BoxShape.circle,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          color: StaffColors.lavender,
                          shape: BoxShape.circle,
                        ),
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            gradient: StaffColors.gradient,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isNetwork
                                ? Icons.wifi_off_rounded
                                : Icons.lock_outline_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(
                      isNetwork
                          ? l10n.staffConnectionErrorTitle
                          : l10n.staffSessionExpiredTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: StaffColors.ink,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      failure != null
                          ? failure.localizedMessage(context)
                          : l10n.staffSessionExpiredBody,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: StaffColors.muted,
                        fontSize: 14.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 36),
                    StaffPrimaryButton(
                      label: l10n.retry,
                      showIcon: false,
                      onPressed: () => ref.invalidate(authControllerProvider),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SizedBox.expand(
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: StaffColors.gradient),
            child: Stack(
              children: [
                Positioned(
                  bottom: -110,
                  left: -90,
                  child: Container(
                    width: 340,
                    height: 340,
                    decoration: const BoxDecoration(
                      color: Color(0xff362d91),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  bottom: -145,
                  right: -100,
                  child: Container(
                    width: 340,
                    height: 340,
                    decoration: const BoxDecoration(
                      color: Color(0xff31b9a5),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const BrandMark(
                          variant: BrandMarkVariant.horizontal,
                          transparent: true,
                          width: 240,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'CLOUD SUPERMARKET',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 3.2,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x20ffffff),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0x45ffffff)),
                          ),
                          child: Text(
                            l10n.staffAppTagline,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: StaffColors.teal,
                            semanticsLabel: l10n.staffRestoring,
                          ),
                        ),
                      ],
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
  StaffGrant? _selected;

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

  Future<void> _confirmLogout() async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l10n.logoutConfirmTitle,
      message: l10n.logoutConfirmMessage,
      confirmLabel: l10n.logout,
      cancelLabel: l10n.cancel,
      isDestructive: true,
    );
    if (!ok || !mounted) return;
    await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final identity = ref.watch(authControllerProvider).asData?.value;
    final grants = identity?.grants ?? const <StaffGrant>[];
    final selected = (_selected != null && grants.contains(_selected))
        ? _selected
        : grants.firstOrNull;

    return Scaffold(
      backgroundColor: StaffColors.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                  child: Row(
                    children: [
                      StaffBackButton(
                        onPressed: _checking ? null : _confirmLogout,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          l10n.staffChooseWorkspace,
                          style: const TextStyle(
                            color: StaffColors.ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Notifications',
                        onPressed: () => context.push('/notifications'),
                        icon: const Icon(
                          Icons.notifications_none,
                          color: StaffColors.ink,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.tabProfile,
                        onPressed: () => context.push(AppRoute.profile.path),
                        icon: const Icon(
                          Icons.account_circle_outlined,
                          color: StaffColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_checking)
                  LinearProgressIndicator(semanticsLabel: l10n.staffRestoring),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                    children: [
                      Text(
                        l10n.staffWorkspaceHeading,
                        style: const TextStyle(
                          color: StaffColors.ink,
                          fontSize: 28,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.staffWorkspaceSubheading,
                        style: const TextStyle(
                          color: StaffColors.muted,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (_message case final message?) ...[
                        Semantics(
                          liveRegion: true,
                          child: StaffNoticeBanner(
                            icon: Icons.error_outline_rounded,
                            title: message,
                            tone: StaffNoticeTone.danger,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (grants.isEmpty)
                        EmptyView(message: l10n.staffNoAssignments)
                      else
                        for (final grant in grants) ...[
                          _WorkspaceGrantCard(
                            grant: grant,
                            storeName: grant.storeId == null
                                ? l10n.staffGlobal
                                : identity?.stores[grant.storeId]?.name ??
                                      l10n.staffAssignedStore,
                            selected: grant == selected,
                            enabled: !_checking,
                            onTap: () => setState(() => _selected = grant),
                          ),
                          const SizedBox(height: 12),
                        ],
                    ],
                  ),
                ),
                if (selected != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                    child: StaffPrimaryButton(
                      label: l10n.staffContinueWorkspace,
                      showIcon: false,
                      isLoading: _checking,
                      onPressed: _checking ? null : () => _choose(selected),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceGrantCard extends StatelessWidget {
  const _WorkspaceGrantCard({
    required this.grant,
    required this.storeName,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final StaffGrant grant;
  final String storeName;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = grant.role.index.isOdd
        ? StaffPillTone.mint
        : StaffPillTone.indigo;
    return StaffActionTile(
      icon: _roleIcon(grant.role),
      iconTone: tone,
      title: staffRoleLabel(context, grant.role),
      subtitle: '$storeName · ${_roleDescription(context, grant.role)}',
      selected: selected,
      onTap: enabled ? onTap : null,
      trailing: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? StaffColors.indigo : Colors.transparent,
          border: Border.all(
            color: selected ? StaffColors.indigo : const Color(0xffc9c6de),
            width: selected ? 6.5 : 1.8,
          ),
        ),
        child: selected
            ? Center(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class StaffWorkspacePage extends ConsumerStatefulWidget {
  const StaffWorkspacePage({super.key});

  @override
  ConsumerState<StaffWorkspacePage> createState() => _StaffWorkspacePageState();
}

class _StaffWorkspacePageState extends ConsumerState<StaffWorkspacePage> {
  int _tab = 0;
  int _pendingOffline = 0;
  int _receiverSyncRequest = 0;
  Object? _scopeKey;

  List<({IconData icon, String label})> _tabsFor(
    BuildContext context,
    StaffRole role,
  ) {
    final s = context.l10n;
    return switch (role) {
      StaffRole.receiver => [
        (icon: Icons.home_outlined, label: s.staffNavHome),
        (icon: Icons.qr_code_scanner_rounded, label: s.receiverNavReceive),
        (icon: Icons.format_list_bulleted_rounded, label: s.staffNavActivity),
        (icon: Icons.person_outline_rounded, label: s.staffNavAccount),
      ],
      StaffRole.picker => [
        (icon: Icons.home_outlined, label: s.staffNavHome),
        (icon: Icons.format_list_bulleted_rounded, label: s.staffNavTasks),
        (icon: Icons.person_outline_rounded, label: s.staffNavAccount),
      ],
      StaffRole.rider => [
        (icon: Icons.home_outlined, label: s.staffNavHome),
        (icon: Icons.local_shipping_outlined, label: s.staffNavDeliveries),
        (icon: Icons.payments_outlined, label: s.staffNavCash),
        (icon: Icons.person_outline_rounded, label: s.staffNavAccount),
      ],
      StaffRole.callDesk => [
        (icon: Icons.home_outlined, label: s.staffNavHome),
        (icon: Icons.phone_outlined, label: s.staffNavSessions),
        (icon: Icons.person_outline_rounded, label: s.staffNavAccount),
      ],
      StaffRole.manager => [
        (icon: Icons.home_outlined, label: s.staffNavHome),
        (icon: Icons.warning_amber_rounded, label: s.staffNavExceptions),
        (icon: Icons.format_list_bulleted_rounded, label: s.staffNavReviews),
        (icon: Icons.person_outline_rounded, label: s.staffNavAccount),
      ],
      StaffRole.superAdmin => [
        (icon: Icons.home_outlined, label: s.staffNavHome),
        (icon: Icons.person_outline_rounded, label: s.staffNavAccount),
      ],
    };
  }

  void _switchWorkspace() {
    ref.read(selectedGrantProvider.notifier).clear();
    context.go(AppRoute.selection.path);
  }

  @override
  Widget build(BuildContext context) {
    final grant = ref.watch(selectedGrantProvider);
    final identity = ref.watch(authControllerProvider).asData?.value;
    if (grant == null || identity == null || !identity.grants.contains(grant)) {
      return const SizedBox.shrink();
    }

    final key = (identity.id, grant);
    if (_scopeKey != key) {
      _scopeKey = key;
      _tab = 0;
      _pendingOffline = 0;
      _receiverSyncRequest = 0;
    }

    final navItems = _tabsFor(context, grant.role);
    final safeTab = _tab.clamp(0, navItems.length - 1);
    final accountTabIndex = navItems.length - 1;
    final isAccount = safeTab == accountTabIndex;

    final roleTitle = staffRoleLabel(context, grant.role);
    final store = grant.storeId == null ? null : identity.stores[grant.storeId];
    final storeName = grant.storeId == null
        ? context.l10n.staffGlobal
        : store?.name ?? grant.storeId!;

    final scope = grant.storeId == null
        ? null
        : (staffId: identity.id, storeId: grant.storeId!, role: grant.role);

    return Scaffold(
      backgroundColor: StaffColors.canvas,
      body: Column(
        children: [
          StaffWorkspaceHeader(
            roleLabel: roleTitle,
            storeLabel: storeName,
            compactReceiver: scope?.role == StaffRole.receiver,
            compactOperations:
                scope?.role == StaffRole.picker ||
                scope?.role == StaffRole.rider,
            onSwitchStore: _switchWorkspace,
            onNotifications: () => context.push('/notifications'),
          ),
          if (!isAccount &&
              scope != null &&
              (scope.role == StaffRole.picker || scope.role == StaffRole.rider))
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: AvailabilityCard(scope, key: ValueKey(scope)),
            ),
          Expanded(
            child: IndexedStack(
              key: ValueKey(key),
              index: isAccount ? 1 : 0,
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: scope == null
                          ? StaffHeroCard(
                              eyebrow: roleTitle,
                              title: context.l10n.staffAdminWeb,
                              subtitle: context.l10n.staffAdminHandoff,
                              ctaLabel: context.l10n.staffNavAccount,
                              heroIcon: Icons.admin_panel_settings_outlined,
                              onPressed: () =>
                                  setState(() => _tab = accountTabIndex),
                            )
                          : switch (scope.role) {
                              StaffRole.receiver => ReceiverPanel(
                                scope,
                                activeTab: safeTab,
                                syncRequest: _receiverSyncRequest,
                                onTabSelected: (index) =>
                                    setState(() => _tab = index),
                                onPendingChanged: (count) {
                                  if (_pendingOffline != count && mounted) {
                                    setState(() => _pendingOffline = count);
                                  }
                                },
                              ),
                              StaffRole.picker || StaffRole.rider => TaskPanel(
                                scope,
                                activeTab: safeTab,
                                onReturnPickups: scope.role == StaffRole.rider
                                    ? () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              CustomerReturnsPage(scope),
                                        ),
                                      )
                                    : null,
                                onTabSelected: (index) =>
                                    setState(() => _tab = index),
                              ),
                              StaffRole.manager => ManagerInventoryPanel(
                                scope,
                                activeTab: safeTab,
                                onTabSelected: (index) =>
                                    setState(() => _tab = index),
                              ),
                              StaffRole.callDesk => CallDeskPanel(
                                scope,
                                activeTab: safeTab,
                                onTabSelected: (index) =>
                                    setState(() => _tab = index),
                              ),
                              StaffRole.superAdmin => const SizedBox.shrink(),
                            },
                    ),
                  ),
                ),
                StaffAccountContent(
                  onSwitchWorkspace: _switchWorkspace,
                  pendingOfflineCount: _pendingOffline,
                  onOpenQueue: scope?.role == StaffRole.receiver
                      ? () => setState(() {
                          _receiverSyncRequest++;
                          _tab = 2;
                        })
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: StaffBottomNavBar(
        items: navItems,
        currentIndex: safeTab,
        onTap: (index) => setState(() => _tab = index),
      ),
    );
  }
}
