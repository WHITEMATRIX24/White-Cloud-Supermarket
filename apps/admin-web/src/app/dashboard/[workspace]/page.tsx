import PageContainer from '@/components/layout/page-container';
import { BrandMark } from '@/components/brand/brand-mark';
import { actionForms, hasQueryParameter, hasRead } from '@/features/operations/api/contract';
import { isSuperAdmin } from '@/features/operations/api/session';
import { workspaces } from '@/features/operations/api/workspaces';
import { requireWorkspace, workspaceStores } from '@/features/operations/api/workspace-server';
import { WorkspaceView } from '@/features/operations/components/workspace-view';
import { Overview } from '@/features/operations/components/overview';
import { Reports } from '@/features/operations/components/reports';
import { notFound } from 'next/navigation';

export default async function OperationsPage({
  params,
  searchParams
}: {
  params: Promise<{ workspace: string }>;
  searchParams: Promise<{ store?: string; q?: string }>;
}) {
  const [{ workspace }, search, { identity }, stores] = await Promise.all([
    params,
    searchParams,
    requireWorkspace(),
    workspaceStores()
  ]);
  const superAdmin = isSuperAdmin(identity);
  const requestedReference =
    workspace === 'orders' && typeof search.q === 'string' ? search.q.trim().slice(0, 48) : '';
  const orderReference = requestedReference.length >= 2 ? requestedReference : '';
  if (search.store && !stores.some((item) => item.id === search.store)) {
    return (
      <PageContainer pageTitle='Access denied'>
        <p role='alert'>This store is outside your authorized workspace.</p>
      </PageContainer>
    );
  }
  const store = stores.find((item) => item.id === search.store) ?? stores[0];
  if (workspace === 'account')
    return (
      <PageContainer pageTitle='Account and about'>
        <div className='bg-card max-w-lg rounded-xl border p-6'>
          <BrandMark variant='horizontal' className='mb-6 w-52' />
          <dl className='grid gap-2 text-sm'>
            <dt className='text-muted-foreground'>Signed in as</dt>
            <dd>{identity.display_name}</dd>
            <dt className='text-muted-foreground'>Administrative role</dt>
            <dd>{superAdmin ? 'Super Admin' : 'Manager'}</dd>
            <dt className='text-muted-foreground'>Authenticator verification</dt>
            <dd>Verified</dd>
          </dl>
        </div>
      </PageContainer>
    );
  if (workspace === 'overview')
    return (
      <PageContainer pageTitle='Admin Dashboard' pageDescription={store?.name}>
        {store ? (
          <Overview key={store.id} store={store.id} />
        ) : (
          <p>Select or configure a store to see its operations.</p>
        )}
      </PageContainer>
    );
  if (workspace === 'reports')
    return (
      <PageContainer pageTitle='Operational reports' pageDescription={store?.name}>
        {store ? <Reports key={store.id} store={store.id} /> : <p>Select an authorized store.</p>}
      </PageContainer>
    );
  const page = Object.hasOwn(workspaces, workspace) ? workspaces[workspace] : undefined;
  if (!page) notFound();
  if (page.global && !superAdmin)
    return (
      <PageContainer pageTitle='Access denied'>
        <p role='alert'>This workspace requires Super Admin access.</p>
      </PageContainer>
    );
  if (!page.global && !store)
    return (
      <PageContainer pageTitle={page.title}>
        <p>No store is assigned to this account.</p>
      </PageContainer>
    );
  const views = page.views
    .filter(
      (view) =>
        hasRead(view.path) &&
        (!view.superOnly || superAdmin) &&
        (store || !view.path.includes('{store_id}'))
    )
    .map((view) => ({
      ...view,
      detail: view.detail?.filter((entry) => hasRead(entry.path)),
      forms: actionForms(view.actions ?? [], superAdmin).filter(
        (form) => store || !form.path.includes('{store_id}')
      ),
      paginated: hasQueryParameter(view.path, 'after'),
      limit: hasQueryParameter(view.path, 'limit')
    }));
  return (
    <PageContainer pageTitle={page.title} pageDescription={page.description}>
      <WorkspaceView
        key={workspace + ':' + (store?.id ?? 'global') + ':' + orderReference}
        views={views}
        store={store?.id}
        stores={stores}
        identity={identity.user_id}
        orderReference={orderReference}
      />
    </PageContainer>
  );
}
