'use client';
import Link from 'next/link';
import { useQuery } from '@tanstack/react-query';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { RecordViewControls, useRecordView } from './record-view-controls';
import {
  destination,
  sectionFor,
  subRoutes,
  allowedRoute,
  type Role
} from '@/features/operations/api/admin-navigation';
import { staffOptions } from '@/features/operations/api/workspaces';
import { operationUrl, operationsRequest, rows } from '@/features/operations/api/service';
export function SectionLinks({
  route,
  store,
  role
}: {
  route: string;
  store?: string;
  role: Role;
}) {
  const group = sectionFor(route);
  if (group?.id === 'settings') {
    return route === 'settings' ? null : (
      <nav aria-label='Settings navigation' className='mb-4'>
        <Link
          href={destination(store, 'settings')}
          className='inline-flex min-h-9 items-center gap-2 rounded-md px-2 text-sm font-medium text-muted-foreground hover:bg-muted hover:text-foreground focus-visible:outline-2 focus-visible:outline-ring'
        >
          <span aria-hidden='true'><Icons.chevronLeft className='size-4' /></span>
          Back to Settings
        </Link>
      </nav>
    );
  }
  const links = group?.routes.filter((r) => allowedRoute(r, role)) ?? [];
  if (links.length < 2) return null;
  return (
    <nav
      aria-label={group?.title + ' sections'}
      className='flex flex-wrap gap-2 rounded-xl border bg-card p-2 mb-4'
    >
      {links.map((r) => (
        <Link
          key={r}
          href={destination(store, r)}
          aria-current={route === r ? 'page' : undefined}
          className={
            'rounded-lg px-3 py-2 text-sm font-medium ' +
            (route === r ? 'bg-primary text-primary-foreground' : 'hover:bg-muted')
          }
        >
          {subRoutes[r] ?? r}
        </Link>
      ))}
      {group?.id === 'finance' && store && (
        <Link
          href={destination(store, 'delivery', { view: 'Cash settlements' })}
          className='rounded-lg px-3 py-2 text-sm font-medium hover:bg-muted'
        >
          Rider cash settlements
        </Link>
      )}
    </nav>
  );
}
export function SettingsHub({ store, role }: { store?: string; role: Role }) {
  const cards = [
    ['planning', 'Store operations', 'Opening hours, fees, capacity and closures'],
    ['notifications', 'Notifications', 'Message delivery, retries and templates'],
    ['history', 'Decision history', 'Product and inventory approval records'],
    ['platform', 'Branch configuration', 'Stores, legal entities and service coverage'],
    ['tax', 'Tax & billing rules', 'Tax profiles and invoice configuration'],
    ['audit', 'Security & audit', 'Review recorded administrative events']
  ];
  return (
    <div className='grid gap-3 sm:grid-cols-2 xl:grid-cols-3'>
      {cards
        .filter(
          ([r]) => allowedRoute(r, role) && (!!store || ['platform', 'tax', 'audit'].includes(r))
        )
        .map(([r, title, detail]) => (
          <Link
            key={r}
            href={destination(store, r)}
            className='rounded-xl border bg-card p-5 hover:border-primary'
          >
            <Icons.adjustments className='size-6 text-primary' />
            <h3 className='font-semibold mt-3'>{title}</h3>
            <p className='text-sm text-muted-foreground mt-1'>{detail}</p>
          </Link>
        ))}
    </div>
  );
}
function EligibleStaff({
  store,
  kind,
  search
}: {
  store: string;
  kind: 'pickers' | 'riders';
  search?: string;
}) {
  const q = useQuery({
    queryKey: ['operations', store, 'team', kind, search],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(staffOptions, store, { kind, ...(search ? { q: search } : {}), limit: '100' }),
        { signal }
      ),
    retry: false,
    refetchInterval: 30000
  });
  const presentation = useRecordView(rows(q.data), ['label', 'name', 'detail']);
  return (
    <section className='rounded-xl border bg-card p-4'>
      <div className='flex items-center justify-between'>
        <h3 className='font-semibold'>
          {kind === 'pickers' ? 'Eligible pickers' : 'Eligible riders'}
        </h3>
        <Button variant='outline' size='sm' onClick={() => q.refetch()}>
          Refresh
        </Button>
      </div>
      <div className='mt-3'>
        <RecordViewControls controls={presentation} paginated={false} />
      </div>
      {q.isError ? (
        <p role='alert' className='text-sm text-destructive'>
          {q.error.message}
        </p>
      ) : q.isPending ? (
        <p>Loading...</p>
      ) : (
        <div
          className={presentation.cardMode ? 'grid gap-2 mt-3 sm:grid-cols-2' : 'grid gap-2 mt-3'}
        >
          {presentation.records.length === 0 ? (
            <p className='text-sm text-muted-foreground'>No matching eligible employees.</p>
          ) : (
            presentation.records.map((r) => (
              <div key={String(r.id)} className='rounded-lg border p-3 flex gap-3 items-center'>
                <Icons.account className='size-5 text-primary' />
                <div>
                  <p className='font-medium'>{String(r.label ?? r.name ?? 'Employee')}</p>
                  <p className='text-xs text-muted-foreground'>
                    {String(r.detail ?? 'Eligible for assignment')}
                  </p>
                </div>
              </div>
            ))
          )}
          {rows(q.data).length >= 100 && (
            <p className='text-xs'>Showing up to 100 eligible employees.</p>
          )}
        </div>
      )}
    </section>
  );
}
export function TeamHub({ store, role, search }: { store: string; role: Role; search?: string }) {
  return (
    <div className='grid gap-4'>
      <div className='rounded-xl border bg-card p-5'>
        <h2 className='font-semibold text-xl'>Assign work to your team</h2>
        <p className='text-sm text-muted-foreground mt-1'>
          Eligible employees are not an attendance or on-duty roster. Assign work from the actual
          order or delivery task.
        </p>
        <div className='flex flex-wrap gap-2 mt-3'>
          <Link
            className='rounded-lg border px-3 py-2 text-sm font-medium hover:bg-muted'
            href={destination(store, 'fulfilment', { tab: 'Pickers' })}
          >
            Picker workload
          </Link>
          <Link
            className='rounded-lg border px-3 py-2 text-sm font-medium hover:bg-muted'
            href={destination(store, 'delivery')}
          >
            Rider assignments
          </Link>
          {role === 'Super Admin' && (
            <Link
              className='rounded-lg border px-3 py-2 text-sm font-medium hover:bg-muted'
              href={destination(store, 'staff')}
            >
              Manage accounts and access
            </Link>
          )}
        </div>
      </div>
      <div className='grid gap-3 md:grid-cols-2'>
        <EligibleStaff store={store} kind='pickers' search={search} />
        <EligibleStaff store={store} kind='riders' search={search} />
      </div>
    </div>
  );
}
