import { AdminShell } from '@/features/operations/components/admin-shell';
import { isSuperAdmin } from '@/features/operations/api/session';
import { requireWorkspace, workspaceStores } from '@/features/operations/api/workspace-server';
import { cookies } from 'next/headers';
import type { Metadata } from 'next';

export const metadata: Metadata = { robots: { index: false, follow: false } };

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  const { identity } = await requireWorkspace();
  const stores = await workspaceStores();
  const defaultOpen = (await cookies()).get('sidebar_state')?.value !== 'false';
  return (
    <AdminShell
      identity={identity.user_id}
      name={identity.display_name}
      role={isSuperAdmin(identity) ? 'Super Admin' : 'Manager'}
      stores={stores}
      open={defaultOpen}
    >
      {children}
    </AdminShell>
  );
}
