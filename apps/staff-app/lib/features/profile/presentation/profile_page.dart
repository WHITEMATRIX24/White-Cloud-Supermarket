import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class StaffAccountContent extends ConsumerWidget {
  const StaffAccountContent({
    this.onSwitchWorkspace,
    this.pendingOfflineCount = 0,
    this.onOpenQueue,
    super.key,
  });

  final VoidCallback? onSwitchWorkspace;
  final int pendingOfflineCount;
  final VoidCallback? onOpenQueue;

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.logoutConfirmTitle,
      message: l10n.logoutConfirmMessage,
      confirmLabel: l10n.logout,
      cancelLabel: l10n.cancel,
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final identity = ref.watch(authControllerProvider).asData?.value;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: StaffColors.gradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const BrandMark(
                    variant: BrandMarkVariant.symbol,
                    transparent: true,
                    width: 28,
                    decorative: true,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        identity?.name ?? l10n.staffRole,
                        style: const TextStyle(
                          color: StaffColors.ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        identity?.mfaVerified == true
                            ? l10n.staffMfaVerified
                            : l10n.staffRole,
                        style: const TextStyle(
                          color: StaffColors.muted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                StaffStatusPill(
                  identity?.mfaVerified == true ? 'MFA' : l10n.staffRole,
                  tone: identity?.mfaVerified == true
                      ? StaffPillTone.mint
                      : StaffPillTone.neutral,
                ),
              ],
            ),
          ),
        ),
        if (pendingOfflineCount > 0) ...[
          const SizedBox(height: 14),
          StaffNoticeBanner(
            icon: Icons.sync_problem_rounded,
            title: l10n.staffItemsAwaitingSync(pendingOfflineCount),
            body: l10n.staffReviewQueueHint,
            tone: StaffNoticeTone.warning,
            onTap: onOpenQueue,
          ),
        ],
        const SizedBox(height: 20),
        SectionHeader(title: l10n.profileAccountSection),
        if (onSwitchWorkspace != null) ...[
          StaffActionTile(
            icon: Icons.swap_horiz_rounded,
            title: l10n.staffChangeWorkspace,
            subtitle: l10n.staffWorkspaceHeading,
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: StaffColors.muted,
            ),
            onTap: onSwitchWorkspace,
          ),
          const SizedBox(height: 10),
        ],
        StaffActionTile(
          icon: Icons.info_outline_rounded,
          iconTone: StaffPillTone.mint,
          title: l10n.profileAbout,
          subtitle: l10n.appTitle,
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: StaffColors.muted,
          ),
          onTap: () => showAboutDialog(
            context: context,
            applicationName: l10n.appTitle,
            applicationIcon: const BrandMark(
              variant: BrandMarkVariant.symbol,
              width: 46,
              decorative: true,
            ),
          ),
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: () => _logout(context, ref),
          style: OutlinedButton.styleFrom(
            foregroundColor: StaffColors.dangerInk,
            side: const BorderSide(color: StaffColors.danger),
            backgroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 52),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: Text(l10n.logout),
        ),
      ],
    );
  }
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: StaffColors.canvas,
    appBar: AppBar(
      leading: const Center(child: StaffBackButton()),
      title: Text(context.l10n.staffNavAccount),
    ),
    body: const SafeArea(child: StaffAccountContent()),
  );
}
