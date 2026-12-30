import PageContainer from '@/components/layout/page-container';
import { BrandMark } from '@/components/brand/brand-mark';
import { actionForms, hasQueryParameter, hasRead } from '@/features/operations/api/contract';
import { isSuperAdmin } from '@/features/operations/api/session';
import { workspaces } from '@/features/operations/api/workspaces';
import { requireWorkspace, workspaceStores } from '@/features/operations/api/workspace-server';
import { WorkspaceView } from '@/features/operations/components/workspace-view';
import { SectionLinks, SettingsHub, TeamHub } from '@/features/operations/components/admin-hubs';
import { TaskCentre } from '@/features/operations/components/task-centre';
import { Overview } from '@/features/operations/components/overview';
import { Reports } from '@/features/operations/components/reports';
import { notFound } from 'next/navigation';

export default async function OperationsPage({
  params,
  searchParams
}: {
  params: Promise<{ workspace: string }>;
  searchParams: Promise<{
    store?: string;
    q?: string;
    view?: string;
    tab?: string;
    record?: string;
    cursor?: string;
    page_size?: string;
    reconciliation?: string;
    order_id?: string;
  }>;
}) {
  const [{ workspace }, search, { identity }, stores] = await Promise.all([
    params,
    searchParams,
    requireWorkspace(),
    workspaceStores()
  ]);
  const superAdmin = isSuperAdmin(identity);
  const role = superAdmin ? 'Super Admin' : 'Manager';
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  const orderId =
    typeof search.order_id === 'string' && uuid.test(search.order_id) ? search.order_id : undefined;
  const record =
    typeof search.record === 'string' && uuid.test(search.record) ? search.record : undefined;
  const cursor =
    typeof search.cursor === 'string' && uuid.test(search.cursor) ? search.cursor : undefined;
  const pageSize = ['12', '24', '25', '48', '96', '100'].includes(search.page_size ?? '')
    ? Number(search.page_size)
    : undefined;
  const requestedReference =
    ['orders', 'finance', 'inventory', 'catalogue', 'staff', 'team'].includes(workspace) &&
    typeof search.q === 'string'
      ? search.q
          .trim()
          .slice(
            0,
            ['orders', 'finance'].includes(workspace)
              ? 48
              : ['staff', 'team'].includes(workspace)
                ? 64
                : 100
          )
      : '';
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
          <BrandMark variant='horizontal' lightSurface className='mb-6 w-52' />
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
      <PageContainer>
        {store ? (
          <Overview
            identity={identity.user_id}
            supportForms={actionForms(workspaces.support.views[0].actions ?? [], superAdmin)}
            key={identity.user_id + store.id}
            store={store.id}
            stores={stores}
            superAdmin={superAdmin}
          />
        ) : (
          <p>Select or configure a store to see its operations.</p>
        )}
      </PageContainer>
    );
  if (workspace === 'tasks')
    return (
      <PageContainer pageTitle='Task Centre' pageDescription={store?.name}>
        {store ? (
          <TaskCentre key={identity.user_id + store.id} store={store.id} />
        ) : (
          <p>Select an authorized store.</p>
        )}
      </PageContainer>
    );
  if (workspace === 'settings')
    return (
      <PageContainer pageTitle='Settings' pageDescription='Operational and administrative settings'>
        <SettingsHub store={store?.id} role={role} />
      </PageContainer>
    );
  if (workspace === 'team')
    return (
      <PageContainer pageTitle='Team' pageDescription={store?.name}>
        <SectionLinks route={workspace} store={store?.id} role={role} />
        {store ? (
          <TeamHub
            key={store.id + orderReference}
            store={store.id}
            role={role}
            search={orderReference}
          />
        ) : (
          <p>Select an authorized store.</p>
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
    <PageContainer pageTitle={page.title} pageHeaderAction={
      page.description && <details className='max-w-md text-sm text-muted-foreground'>
        <summary className='cursor-pointer'>Help</summary>
        <p className='mt-2'>{page.description}</p>
      </details>
    }>
      <SectionLinks route={workspace} store={store?.id} role={role} />
      <WorkspaceView
        superAdmin={superAdmin}
        key={
          workspace +
          ':' +
          (store?.id ?? 'global') +
          ':' +
          orderReference +
          ':' +
          (search.view ?? '') +
          ':' +
          (search.tab ?? '') +
          ':' +
          (record ?? '') +
          ':' +
          (cursor ?? '') +
          ':' +
          (pageSize ?? '') +
          ':' +
          (orderId ?? '')
        }
        views={views}
        store={store?.id}
        stores={stores}
        identity={identity.user_id}
        orderReference={orderReference}
        initialView={typeof search.view === 'string' ? search.view : undefined}
        initialTab={typeof search.tab === 'string' ? search.tab : undefined}
        initialRecord={record}
        initialCursor={cursor}
        initialPageSize={pageSize}
        initialFilters={
          workspace === 'reconciliation' && search.reconciliation === 'EXCEPTION'
            ? { reconciliation: 'EXCEPTION' }
            : orderId && ['fulfilment', 'delivery', 'support'].includes(workspace)
              ? { order_id: orderId }
              : undefined
        }
      />
    </PageContainer>
  );
}
