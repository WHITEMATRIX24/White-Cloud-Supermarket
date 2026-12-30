'use client';
import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import Link from 'next/link';
import { Icons } from '@/components/icons';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { RecordPageSize } from './record-page-size';
import { Button } from '@/components/ui/button';
import { destination } from '@/features/operations/api/admin-navigation';
import { workspaces } from '@/features/operations/api/workspaces';
import {
  operationUrl,
  operationsRequest,
  rows,
  formatValue,
  type RecordRow
} from '@/features/operations/api/service';
import { recordTitle } from './record-presentation';

const manager = '/v1/manager/stores/{store_id}';
const sources = [
  {
    id: 'categories',
    title: 'Category requests',
    route: 'catalogue',
    view: 'Category requests',
    match: (r: RecordRow) => r.status === 'PENDING'
  },
  {
    id: 'products',
    title: 'Products to publish',
    route: 'catalogue',
    view: 'Product reviews',
    match: (r: RecordRow) => Array.isArray(r.ineligibility) && r.ineligibility.length > 0
  },
  {
    id: 'suppliers',
    title: 'Supplier approvals',
    route: 'catalogue',
    view: 'Supplier requests',
    params: { status: 'PENDING' },
    match: (r: RecordRow) => r.status === 'PENDING'
  },
  {
    id: 'lots',
    title: 'Stock to verify',
    route: 'inventory',
    view: 'Stock batches & bins',
    match: (r: RecordRow) =>
      ['PENDING', 'HELD'].includes(String(r.status)) && Number(r.physical_on_hand) > 0
  },
  {
    id: 'counts',
    title: 'Stock count reviews',
    route: 'inventory',
    view: 'Counts',
    match: (r: RecordRow) => r.review_status === 'PENDING'
  },
  {
    id: 'requests',
    title: 'Adjustments & disposal',
    route: 'inventory',
    view: 'Adjustment and disposal requests',
    match: (r: RecordRow) => r.state === 'PENDING'
  },
  {
    id: 'stockissues',
    title: 'Stock issues',
    route: 'inventory',
    view: 'Exceptions',
    match: (r: RecordRow) => !r.resolved_at
  },
  {
    id: 'orders',
    title: 'Orders needing attention',
    route: 'orders',
    view: 'Order board',
    match: (r: RecordRow) =>
      r.safety_blocked === true ||
      ['CANCEL_REQUESTED', 'DELIVERY_FAILED', 'RETURN_RECEIVED'].includes(String(r.status))
  },
  {
    id: 'delivery',
    title: 'Delivery work',
    route: 'delivery',
    view: 'Delivery tasks',
    match: (r: RecordRow) => !['CLOSED', 'DELIVERED', 'CANCELLED'].includes(String(r.state))
  },
  {
    id: 'cash',
    title: 'Cash differences',
    route: 'delivery',
    view: 'Cash settlements',
    match: (r: RecordRow) => r.state === 'VARIANCE' || r.state === 'REVIEW'
  },
  {
    id: 'payments',
    title: 'Payment exceptions',
    route: 'reconciliation',
    view: 'Payment attempts',
    params: { reconciliation: 'EXCEPTION' },
    match: (_: RecordRow) => true
  },
  {
    id: 'refunds',
    title: 'Refunds in progress',
    route: 'reconciliation',
    view: 'Refund requests',
    match: (r: RecordRow) => ['REQUESTED', 'PROCESSING', 'REVIEW'].includes(String(r.state))
  },
  {
    id: 'support',
    title: 'Open customer cases',
    route: 'support',
    view: 'Support cases',
    match: (r: RecordRow) => !['CLOSED', 'RESOLVED'].includes(String(r.state))
  }
] as const;
export const queueSources = sources;
type Source = (typeof sources)[number];
type Dashboard = {
  inventory_exceptions: number;
  payment_exceptions: number;
  cash_variances: number;
  pending_approvals: number;
  near_expiry_lots: number;
  refunds: number;
  support_cases: number;
  picking_tasks: number;
  delivery_tasks: number;
};
export function Queue({ store, source, compact = false, timezone, onCase }: {
  store: string; source: Source; compact?: boolean; timezone?: string;
  onCase?: (id: string) => void;
}) {
  const [cursors, setCursors] = useState<string[]>([]);
  const [pageSize, setPageSize] = useState(24);
  const after = cursors.at(-1);
  const view = workspaces[source.route].views.find((v) => v.title === source.view)!;
  // The underlying route's normal page size is retained so a task link opens the same page.
  const paginated = [
    'products',
    'suppliers',
    'categories',
    'lots',
    'counts',
    'requests',
    'stockissues',
    'orders',
    'payments',
    'refunds',
    'support'
  ].includes(source.id);
  const q = useQuery({
    queryKey: ['operations', store, 'task-centre', source.id, after, pageSize],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(view.path, store, {
          limit: String(pageSize),
          ...('params' in source ? source.params : {}),
          ...(after ? { after } : {})
        }),
        { signal }
      ),
    retry: false,
    refetchInterval: 30000
  });
  const page = rows(q.data);
  const presentation = useRecordView(page.filter(source.match), [
    ...new Set([...view.columns, 'created_at', 'review_status', 'status', 'state', 'quantity'])
  ]);
  const filtered = presentation.records;
  const rawNext = (q.data as { next_after?: string } | undefined)?.next_after;
  const next =
    rawNext ??
    (source.id === 'support' && page.length === pageSize ? String(page.at(-1)?.id) : undefined);
  const target = (r: RecordRow) =>
    destination(store, source.route, {
      view: source.view,
      record: String(r.id ?? r.product_version_id),
      page_size: String(pageSize),
      ...(after ? { cursor: after } : {}),
      ...(source.id === 'payments' ? { reconciliation: 'EXCEPTION' } : {})
    });
  return (
    <section className='rounded-2xl border bg-card p-5 space-y-3'>
      <div className='flex flex-wrap gap-2 justify-between items-center'>
        <div>
          <h3 className='font-semibold text-lg'>{source.title}</h3>
          {!compact && <p className='text-xs text-muted-foreground'>Matches on this page</p>}
        </div>
        <Link
          href={destination(store, source.route, { view: source.view })}
          className='text-sm text-primary font-medium'
        >
          {compact ? 'View all' : 'Open full workspace'}
        </Link>
      </div>
      {!compact && <RecordViewControls controls={presentation} />}
      {q.isError ? (
        <p role='alert' className='text-sm text-destructive'>
          {q.error.message}{' '}
          <Button variant='outline' onClick={() => q.refetch()}>
            Retry
          </Button>
        </p>
      ) : q.isPending ? (
        <p>Loading tasks...</p>
      ) : filtered.length === 0 ? (
        <p className='text-sm text-muted-foreground'>
          No matching work on this page.{' '}
          {next ? 'More records are available on the next page.' : ''}
        </p>
      ) : (
        <div
          className={
            compact ? 'grid max-h-80 gap-2 overflow-y-auto' : presentation.cardMode
              ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
              : 'grid gap-2'
          }
        >
          {filtered.map((r, i) => source.id === 'support' && onCase && typeof r.id === 'string' ? (
            <button type='button' key={r.id} onClick={() => onCase(String(r.id))}
              className='flex items-center gap-3 rounded-xl border p-3 text-left hover:border-primary'>
              <Icons.chat className='size-5 shrink-0 text-primary'/>
              <span className='min-w-0 flex-1'>
                <strong className='block'>{formatValue('category', r.category)}</strong>
                <span className='text-xs text-muted-foreground'>
                  {formatValue('state', r.state)} · {timezone && typeof r.created_at === 'string' && Number.isFinite(Date.parse(r.created_at))
                    ? new Intl.DateTimeFormat('en-IN', { day: 'numeric', month: 'short', hour: 'numeric',
                        minute: '2-digit', timeZone: timezone }).format(new Date(r.created_at))
                    : formatValue('created_at', r.created_at)}
                </span>
              </span>
              <Icons.chevronRight className='size-4'/>
            </button>
          ) : (
            <Link
              key={String(r.id ?? r.product_version_id ?? i)}
              href={target(r)}
              className={
                !compact && presentation.cardMode
                  ? 'grid gap-2 border rounded-xl p-3 hover:border-primary'
                  : 'flex items-center gap-3 border rounded-xl p-3 hover:border-primary'
              }
            >
              <Icons.forms className='size-5 text-primary shrink-0' />
              <div className='flex-1 min-w-0'>
                <p className='font-medium break-words'>
                  {source.id === 'support' && r.category
                    ? formatValue('category', r.category)
                    : recordTitle(r, source.title)}
                </p>
                <p className='text-xs text-muted-foreground'>
                  {formatValue(
                    'status',
                    r.review_status ??
                      r.state ??
                      r.status ??
                      (source.id === 'products'
                        ? 'Review publication requirements'
                        : 'Needs review')
                  )}
                  {r.quantity != null ? ' / ' + r.quantity + ' units' : ''}
                </p>
              </div>
              <span className='text-sm font-medium text-primary'>Review</span>
              <Icons.chevronRight className='size-4' />
            </Link>
          ))}
        </div>
      )}
      <div className='flex flex-wrap items-center gap-2 justify-end'>
        {!compact && <RecordPageSize
          size={pageSize}
          paginated={paginated}
          onChange={(n) => {
            setPageSize(n);
            setCursors([]);
          }}
        />}
        {paginated && (!compact || next || cursors.length > 0) && (
          <>
            <Button
              variant='outline'
              disabled={!cursors.length || q.isFetching}
              onClick={() => setCursors((a) => a.slice(0, -1))}
            >
              Previous
            </Button>
            <Button
              variant='outline'
              disabled={!next || q.isFetching}
              onClick={() => next && setCursors((a) => [...a, next])}
            >
              Next
            </Button>
          </>
        )}
      </div>
      {!paginated && page.length === pageSize && (
        <p className='text-xs text-muted-foreground'>
          Showing first {pageSize} records. Use the full workspace for its available queue.
        </p>
      )}
    </section>
  );
}
export function TaskCentre({ store }: { store: string }) {
  const [id, setId] = useState<string>('products');
  const dashboard = useQuery({
    queryKey: ['overview', store, '1'],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(manager + '/dashboard', store, { days: '1' }), {
        signal
      }) as Promise<Dashboard>,
    retry: false,
    refetchInterval: 30000
  });
  const supplier = useQuery({
    queryKey: ['supplier-alert', store],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(manager + '/supplier-requests', store, { status: 'PENDING', limit: '1' }),
        { signal }
      ) as Promise<{ pending: number }>,
    retry: false,
    refetchInterval: 30000
  });
  const d = dashboard.data;
  const metrics = [
    ['Stock exceptions', d?.inventory_exceptions, 'stockissues'],
    ['Payment exceptions', d?.payment_exceptions, 'payments'],
    ['Supplier requests', supplier.data?.pending, 'suppliers'],
    ['Pending data approvals', d?.pending_approvals, 'products'],
    ['Open customer cases', d?.support_cases, 'support'],
    ['Refunds in progress', d?.refunds, 'refunds'],
    ['Cash variances', d?.cash_variances, 'cash']
  ] as const;
  return (
    <div className='grid gap-4'>
      <section className='rounded-2xl border bg-card p-5'>
        <div className='flex flex-wrap justify-between items-center gap-2'>
          <div>
            <h2 className='font-semibold text-xl'>Requires attention</h2>
            <p className='text-sm text-muted-foreground'>
              One order may appear in several queues.
            </p>
          </div>
          <Button
            variant='outline'
            onClick={() => {
              void dashboard.refetch();
              void supplier.refetch();
            }}
          >
            Refresh counts
          </Button>
        </div>
        <div className='grid gap-2 sm:grid-cols-2 xl:grid-cols-4 mt-4'>
          {metrics.map(([title, count, target]) => (
            <button
              type='button'
              key={target}
              onClick={() => setId(target)}
              className='rounded-xl border p-3 text-left hover:border-primary'
            >
              <p className='text-xs text-muted-foreground'>{title}</p>
              <strong className='text-2xl'>{count ?? 'Not available'}</strong>
            </button>
          ))}
        </div>
        {(dashboard.isError || supplier.isError) && (
          <p role='alert' className='text-sm text-destructive mt-3'>
            Some counts are unavailable. Open the relevant queue to check its records.
          </p>
        )}
        <div className='flex flex-wrap gap-2 mt-4'>
          <Link
            className='rounded-lg border px-3 py-2 text-sm font-medium'
            href={destination(store, 'fulfilment', { tab: 'Exceptions' })}
          >
            Delayed orders, shortages & cancellations
          </Link>
          <Link
            className='rounded-lg border px-3 py-2 text-sm font-medium'
            href={destination(store, 'inventory', { view: 'Expiry' })}
          >
            Expiry ({d?.near_expiry_lots ?? 'Not available'})
          </Link>
        </div>
      </section>
      <div className='grid gap-4 lg:grid-cols-[240px_minmax(0,1fr)]'>
        <nav
          aria-label='Task queues'
          className='rounded-xl border bg-card p-2 grid gap-1 self-start'
        >
          {sources.map((s) => (
            <Button
              key={s.id}
              className='justify-start whitespace-normal h-auto min-h-10 text-left'
              variant={s.id === id ? 'secondary' : 'ghost'}
              aria-pressed={id === s.id}
              onClick={() => setId(s.id)}
            >
              {s.title}
            </Button>
          ))}
        </nav>
        <Queue
          key={id + store}
          store={store}
          source={sources.find((s) => s.id === id) ?? sources[0]}
        />
      </div>
    </div>
  );
}
