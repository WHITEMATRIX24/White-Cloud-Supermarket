'use client';

import { useEffect, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import Link from 'next/link';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Dialog, DialogContent, DialogDescription, DialogTitle } from '@/components/ui/dialog';
import {
  allowedRoute,
  destination,
  sections,
  subRoutes,
  type Role
} from '@/features/operations/api/admin-navigation';
import {
  operationUrl,
  operationsRequest,
  rows,
  formatValue,
  type RecordRow
} from '@/features/operations/api/service';
import { cardRecordTitle } from './record-presentation';

const mgr = '/v1/manager/stores/{store_id}';
type SearchSource = {
  title: string;
  path: string;
  route: string;
  view?: string;
  values?: Record<string, string>;
  max?: number;
  record?: boolean;
};
const searchSources: SearchSource[] = [
  {
    title: 'Product reviews',
    path: '/v1/manager/review-queue',
    route: 'catalogue',
    view: 'Product reviews',
    record: true
  },
  {
    title: 'Orders',
    path: mgr + '/orders',
    route: 'orders',
    view: 'Order board',
    max: 48,
    record: true
  },
  {
    title: 'Inventory products',
    path: '/v1/staff/stores/{store_id}/inventory/summaries',
    route: 'inventory',
    view: 'Stock summaries',
    record: true
  },
  {
    title: 'Stock batches and shelves',
    path: '/v1/staff/stores/{store_id}/inventory/lots',
    route: 'inventory',
    view: 'Stock batches & bins',
    record: true
  },
  {
    title: 'Products on sale',
    path: '/v1/catalogue',
    route: 'catalogue',
    view: 'Products on sale'
  },
  {
    title: 'Suppliers',
    path: mgr + '/catalogue/reference/{kind}',
    route: 'catalogue',
    view: 'Suppliers',
    values: { kind: 'suppliers' }
  },
  {
    title: 'Eligible pickers',
    path: mgr + '/staff-options/{kind}',
    route: 'team',
    values: { kind: 'pickers' },
    max: 64
  },
  {
    title: 'Eligible riders',
    path: mgr + '/staff-options/{kind}',
    route: 'team',
    values: { kind: 'riders' },
    max: 64
  }
];
const staffSource: SearchSource = {
  title: 'Employee accounts',
  path: '/v1/admin/staff',
  route: 'staff',
  view: 'Staff accounts',
  max: 64,
  record: true
};

export function GlobalSearch({
  store,
  role,
  identity
}: {
  store: string;
  role: Role;
  identity: string;
}) {
  const [open, setOpen] = useState(false);
  const [text, setText] = useState('');
  const [term, setTerm] = useState('');
  useEffect(() => {
    function shortcut(e: KeyboardEvent) {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setOpen((v) => !v);
      }
    }
    window.addEventListener('keydown', shortcut);
    return () => window.removeEventListener('keydown', shortcut);
  }, []);
  const data = useQuery({
    queryKey: ['global-search', identity, store, role, term],
    enabled: open && !!store && term.length >= 2,
    retry: false,
    queryFn: async ({ signal }) => {
      const sources = role === 'Super Admin' ? [...searchSources, staffSource] : searchSources;
      return Promise.all(
        sources.map(async (source) => {
          try {
            const query = term.slice(0, source.max ?? 100);
            const data = await operationsRequest(
              operationUrl(source.path, store, { ...source.values, q: query, limit: '5' }),
              { signal }
            );
            return { source, records: rows(data), error: false };
          } catch {
            return { source, records: [] as RecordRow[], error: true };
          }
        })
      );
    }
  });
  const nav = sections.flatMap((section) =>
    [...section.routes]
      .filter((r) => allowedRoute(r, role))
      .map((route) => ({ route, title: subRoutes[route] ?? section.title }))
  );
  const navResults = nav
    .filter((n) => !text.trim() || n.title.toLowerCase().includes(text.trim().toLowerCase()))
    .slice(0, 8);
  return (
    <>
      <Button
        variant='outline'
        className='ml-auto min-w-0 justify-start lg:w-64'
        onClick={() => setOpen(true)}
        aria-label='Search White Cloud'
      >
        <Icons.search className='size-4' />
        <span className='hidden flex-1 truncate text-left text-muted-foreground sm:inline'>
          Search White Cloud
        </span>
        <kbd className='hidden rounded border px-1 text-xs text-muted-foreground lg:inline'>
          Ctrl K
        </kbd>
      </Button>
      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className='max-h-[85dvh] overflow-y-auto sm:max-w-2xl'>
          <DialogTitle>Search White Cloud</DialogTitle>
          <DialogDescription>
            Search the selected store and your authorized workspaces.
          </DialogDescription>
          <form
            className='flex gap-2'
            onSubmit={(e) => {
              e.preventDefault();
              setTerm(text.trim());
            }}
          >
            <Input
              autoFocus
              aria-label='Search products, orders or staff'
              placeholder='Product, barcode, batch, order or employee'
              value={text}
              maxLength={100}
              onChange={(e) => setText(e.target.value)}
            />
            <Button type='submit' disabled={text.trim().length < 2}>
              Search
            </Button>
          </form>
          {navResults.length > 0 && (
            <section className='grid gap-1'>
              <h3 className='text-xs font-semibold uppercase tracking-wider text-muted-foreground'>
                Workspaces
              </h3>
              {navResults.map((n) => (
                <Link
                  key={n.route}
                  onClick={() => setOpen(false)}
                  href={destination(store, n.route)}
                  className='flex items-center justify-between rounded-lg px-3 py-2 text-sm hover:bg-muted'
                >
                  {n.title}
                  <Icons.chevronRight className='size-4' />
                </Link>
              ))}
            </section>
          )}
          {term.length >= 2 && (
            <section className='grid gap-3'>
              <h3 className='text-xs font-semibold uppercase tracking-wider text-muted-foreground'>
                Results for {term}
              </h3>
              {data.isFetching && (
                <p role='status' className='text-sm text-muted-foreground'>
                  Searching authorized records...
                </p>
              )}
              {data.data?.map(({ source, records, error }) => (
                <div key={source.title} className='rounded-lg border p-3'>
                  <h4 className='text-sm font-semibold'>{source.title}</h4>
                  {error ? (
                    <p className='mt-1 text-xs text-muted-foreground'>
                      Search unavailable for this group.
                    </p>
                  ) : records.length === 0 ? (
                    <p className='mt-1 text-xs text-muted-foreground'>No matching records.</p>
                  ) : (
                    records.map((row, i) => {
                      const q = term.slice(0, source.max ?? 100);
                      const id = row.id ?? row.product_version_id ?? row.sku_id;
                      const params: Record<string, string> = {
                        q,
                        ...(source.view ? { view: source.view } : {}),
                        ...(source.record && typeof id === 'string' ? { record: id } : {})
                      };
                      return (
                        <Link
                          key={String(id ?? i)}
                          onClick={() => setOpen(false)}
                          href={destination(store, source.route, params)}
                          className='mt-1 flex items-center gap-2 rounded-md px-2 py-2 text-sm hover:bg-muted'
                        >
                          <span className='min-w-0 flex-1 break-words'>
                            {cardRecordTitle(row, source.title)}
                          </span>
                          <Icons.chevronRight className='size-4 shrink-0 text-muted-foreground' />
                        </Link>
                      );
                    })
                  )}
                  {!error && records.length === 5 && (
                    <Link
                      onClick={() => setOpen(false)}
                      className='mt-2 inline-block text-xs font-medium text-primary'
                      href={destination(store, source.route, {
                        q: term.slice(0, source.max ?? 100),
                        ...(source.view ? { view: source.view } : {})
                      })}
                    >
                      View matching records
                    </Link>
                  )}
                </div>
              ))}
            </section>
          )}
        </DialogContent>
      </Dialog>
    </>
  );
}

const operationalAlerts = [
  {
    key: 'pending_approvals',
    title: 'Products awaiting review',
    route: 'catalogue',
    view: 'Product reviews'
  },
  {
    key: 'inventory_exceptions',
    title: 'Inventory exceptions',
    route: 'inventory',
    view: 'Exceptions'
  },
  { key: 'near_expiry_lots', title: 'Stock nearing expiry', route: 'inventory', view: 'Expiry' },
  {
    key: 'payment_exceptions',
    title: 'Payment exceptions (last 7 days)',
    route: 'reconciliation',
    view: 'Payment attempts'
  },
  { key: 'cash_variances', title: 'Cash differences', route: 'delivery', view: 'Cash settlements' },
  {
    key: 'refunds',
    title: 'Refunds in progress',
    route: 'reconciliation',
    view: 'Refund requests'
  },
  { key: 'support_cases', title: 'Open customer cases', route: 'support', view: 'Support cases' }
];
export function OperationalAlerts({ store, identity }: { store: string; identity: string }) {
  const [open, setOpen] = useState(false);
  const result = useQuery({
    queryKey: ['header-alerts', identity, store],
    enabled: !!store,
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(mgr + '/dashboard', store, { days: '7' }), {
        signal
      }) as Promise<RecordRow>,
    retry: false,
    refetchInterval: 30000,
    refetchIntervalInBackground: false
  });
  const dead = useQuery({
    queryKey: ['header-dead-letters', identity, store],
    enabled: open && !!store,
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(mgr + '/notification-outbox', store, { state: 'DEAD', limit: '5' }),
        { signal }
      ),
    retry: false
  });
  const alerts = operationalAlerts.filter((a) => Number(result.data?.[a.key] ?? 0) > 0);
  return (
    <>
      <Button
        variant='outline'
        size='sm'
        className='relative'
        aria-label={
          'Operational alerts' + (result.data ? ', ' + alerts.length + ' active categories' : '')
        }
        onClick={() => setOpen(true)}
      >
        <Icons.notification className='size-5' />
        {result.data && alerts.length > 0 && (
          <span className='rounded-md bg-primary px-1.5 text-xs text-primary-foreground'>
            {alerts.length}
          </span>
        )}
      </Button>
      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className='max-h-[85dvh] overflow-y-auto sm:max-w-xl'>
          <DialogTitle>Notification centre</DialogTitle>
          <DialogDescription>
            Live store alerts and notification delivery failures. Counts represent active
            categories, not unread messages.
          </DialogDescription>
          <div className='flex justify-between items-center gap-2'>
            <h3 className='font-semibold text-sm'>Operational alerts</h3>
            <Button
              size='sm'
              variant='outline'
              onClick={() => {
                void result.refetch();
                void dead.refetch();
              }}
            >
              Refresh
            </Button>
          </div>
          {result.isError ? (
            <p role='alert' className='text-sm text-destructive'>
              Alert counts unavailable.
            </p>
          ) : result.isPending ? (
            <p className='text-sm text-muted-foreground'>Loading alerts...</p>
          ) : !alerts.length ? (
            <p className='rounded-lg border p-3 text-sm'>
              No active alerts in monitored categories.
            </p>
          ) : (
            alerts.map((a) => (
              <Link
                key={a.key}
                href={destination(store, a.route, { view: a.view })}
                onClick={() => setOpen(false)}
                className='flex items-center gap-3 rounded-lg border p-3 hover:border-primary'
              >
                <Icons.warning className='size-5 shrink-0 text-warning' />
                <span className='flex-1 text-sm'>{a.title}</span>
                <strong className='tabular-nums'>{String(result.data?.[a.key])}</strong>
                <Icons.chevronRight className='size-4' />
              </Link>
            ))
          )}
          <Link
            href={destination(store, 'tasks')}
            onClick={() => setOpen(false)}
            className='text-sm font-medium text-primary'
          >
            Open Task Centre
          </Link>
          <div className='border-t pt-3'>
            <h3 className='text-sm font-semibold'>Notification delivery failures</h3>
            <p className='text-xs text-muted-foreground'>Up to five matching outbox records.</p>
          </div>
          {dead.isError ? (
            <p className='text-sm text-muted-foreground'>Outbox unavailable.</p>
          ) : dead.isPending ? (
            <p className='text-sm text-muted-foreground'>Loading outbox...</p>
          ) : rows(dead.data).length === 0 ? (
            <p className='text-sm text-muted-foreground'>No dead letters returned.</p>
          ) : (
            rows(dead.data).map((r, i) => (
              <Link
                key={String(r.id ?? i)}
                href={destination(store, 'notifications', {
                  view: 'Dead letters',
                  ...(typeof r.id === 'string' ? { record: r.id } : {})
                })}
                onClick={() => setOpen(false)}
                className='rounded-lg border p-3 text-sm hover:border-primary'
              >
                <p className='font-medium'>{formatValue('event_type', r.event_type)}</p>
                <p className='text-xs text-muted-foreground'>{formatValue('state', r.state)}</p>
              </Link>
            ))
          )}
          <Link
            href={destination(store, 'notifications', { view: 'Dead letters' })}
            onClick={() => setOpen(false)}
            className='text-sm font-medium text-primary'
          >
            Open notification records
          </Link>
        </DialogContent>
      </Dialog>
    </>
  );
}
