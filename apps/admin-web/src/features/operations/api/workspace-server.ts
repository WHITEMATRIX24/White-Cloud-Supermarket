import { cache } from 'react';
import { redirect } from 'next/navigation';
import { currentSession, isSuperAdmin, staffFetch, type Store } from './session';

export const requireWorkspace = cache(async () => {
  let session;
  try {
    session = await currentSession();
  } catch {
    redirect('/login?unavailable=1');
  }
  if (!session) redirect('/login');
  return session;
});

export const workspaceStores = cache(async (): Promise<Store[]> => {
  const { identity, access } = await requireWorkspace();
  if (!isSuperAdmin(identity)) {
    return identity.roles.flatMap((grant) =>
      grant.role_code === 'MANAGER' && grant.store ? [grant.store] : []
    );
  }
  const stores: Store[] = [];
  let after: string | null = null;
  do {
    const query = new URLSearchParams({ limit: '200' });
    if (after) query.set('after', after);
    const response = await staffFetch('/v1/admin/platform/stores?' + query, {
      headers: { Authorization: 'Bearer ' + access }
    });
    if (!response.ok) throw new Error('Store directory unavailable');
    const page = (await response.json()) as { items: Store[]; next_after: string | null };
    stores.push(...page.items);
    after = page.next_after;
  } while (after && stores.length < 2000);
  return stores.toSorted((left, right) => left.name.localeCompare(right.name));
});
