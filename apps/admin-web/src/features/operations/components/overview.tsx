'use client';

import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Skeleton } from '@/components/ui/skeleton';
import { operationUrl, operationsRequest, formatValue } from '@/features/operations/api/service';
import { supplierPath } from './supplier-queue';
import { StatusBadge } from './status-badge';
import {
  ResponsiveContainer,
  AreaChart,
  Area,
  BarChart,
  Bar,
  CartesianGrid,
  XAxis,
  YAxis,
  Tooltip
} from 'recharts';
import type { Store } from '@/features/operations/api/session';
import { useQuery, useQueries } from '@tanstack/react-query';
import Link from 'next/link';
import { useState } from 'react';
import { cn } from '@/lib/utils';

interface DailyPerformance {
  day: string;
  orders: number;
  delivered: number;
  invoiced_paise: number;
  credit_paise: number;
}
interface RecentOrder {
  id: string;
  public_ref: string;
  channel: string;
  status: string;
  payable_paise: number;
  created_at: string;
}
interface OverviewData {
  period_start: string;
  as_of: string;
  timezone: string;
  daily: DailyPerformance[];
  delivered: number;
  invoiced_paise: number;
  credit_paise: number;
  recent_orders: RecentOrder[];
  orders: number;
  pending_approvals: number;
  inventory_exceptions: number;
  near_expiry_lots: number;
  picking_tasks: number;
  delivery_tasks: number;
  payment_exceptions: number;
  refunds: number;
  support_cases: number;
  cash_variances: number;
  availability: string;
}
type Metric =
  | 'inventory_exceptions'
  | 'payment_exceptions'
  | 'cash_variances'
  | 'pending_approvals'
  | 'near_expiry_lots'
  | 'refunds'
  | 'support_cases';
type Destination = { route: string; view?: string; tab?: string };
const url = (store: string, target: Destination) => {
  const params = new URLSearchParams({ store });
  if (target.view) params.set('view', target.view);
  if (target.tab) params.set('tab', target.tab);
  return '/dashboard/' + target.route + '?' + params;
};
const load = (store: string, days: string, signal: AbortSignal) =>
  operationsRequest(operationUrl('/v1/manager/stores/{store_id}/dashboard', store, { days }), {
    signal
  }) as Promise<OverviewData>;

const alerts: {
  key: Metric;
  title: string;
  detail: string;
  action: string;
  target: Destination;
  icon: keyof typeof Icons;
}[] = [
  {
    key: 'inventory_exceptions',
    title: 'Stock issues',
    detail: 'Check stock holds and mismatches before allowing affected items to be sold.',
    action: 'Review stock issues',
    target: { route: 'inventory', view: 'Exceptions' },
    icon: 'warning'
  },
  {
    key: 'payment_exceptions',
    title: 'Payment issues',
    detail: 'Check payment attempts that need reconciliation.',
    action: 'Review payments',
    target: { route: 'reconciliation', view: 'Payment attempts' },
    icon: 'billing'
  },
  {
    key: 'cash_variances',
    title: 'Cash differences',
    detail: 'Compare money collected by Riders against expected amounts.',
    action: 'Review cash',
    target: { route: 'delivery', view: 'Cash settlements' },
    icon: 'billing'
  },
  {
    key: 'pending_approvals',
    title: 'Products to review',
    detail: 'Verify product details and authenticity before publishing.',
    action: 'Review products',
    target: { route: 'catalogue', view: 'Product reviews' },
    icon: 'product'
  },
  {
    key: 'near_expiry_lots',
    title: 'Stock nearing expiry',
    detail: 'Review batches approaching their expiry dates.',
    action: 'Check expiry',
    target: { route: 'inventory', view: 'Expiry' },
    icon: 'calendar'
  },
  {
    key: 'refunds',
    title: 'Refunds in progress',
    detail: 'Check whether customer refunds have settled or need review.',
    action: 'Track refunds',
    target: { route: 'reconciliation', view: 'Refund requests' },
    icon: 'billing'
  },
  {
    key: 'support_cases',
    title: 'Open customer cases',
    detail: 'Read and respond to unresolved customer requests.',
    action: 'Open support',
    target: { route: 'support' },
    icon: 'chat'
  }
];
const guides: {
  title: string;
  detail: string;
  steps: string;
  target: Destination;
  icon: keyof typeof Icons;
  keywords: string;
  superOnly?: boolean;
}[] = [
  {
    title: 'Approve a new supplier',
    detail: 'Receiver supplier requests',
    steps: 'Review supplier information and invoice, then approve or reject.',
    target: { route: 'catalogue', view: 'Supplier requests' },
    icon: 'workspace',
    keywords: 'supplier vendor invoice request onboarding'
  },
  {
    title: 'Approve a product for sale',
    detail: 'New products and receiver submissions',
    steps:
      'Review evidence → approve details → verify authenticity → set price and publish when eligible.',
    target: { route: 'catalogue', view: 'Product reviews' },
    icon: 'product',
    keywords: 'new barcode price publish receiver approval authenticity'
  },
  {
    title: 'Find or assign an order',
    detail: 'Picking, packing and staff assignment',
    steps: 'Choose the order → inspect products → assign an eligible Picker.',
    target: { route: 'fulfilment', tab: 'Orders' },
    icon: 'forms',
    keywords: 'picker pack assign staff team order'
  },
  {
    title: 'Fix a blocked or delayed order',
    detail: 'Shortages, safety holds and missed slots',
    steps:
      'Open the affected order → check the reason → retry stock or agree on a new slot with the customer.',
    target: { route: 'fulfilment', tab: 'Exceptions' },
    icon: 'warning',
    keywords: 'exception delay shortage cancel reschedule safety unpick return to stock'
  },
  {
    title: 'Handle a failed delivery',
    detail: 'Returned bags and delivery attempts',
    steps:
      'Check the Rider task → confirm bag receipt with Receiver → review returned units and payment.',
    target: { route: 'delivery', view: 'Delivery tasks' },
    icon: 'calendar',
    keywords: 'return rider bag failure refused customer delivery'
  },
  {
    title: 'Find stock or check a shelf',
    detail: 'Product batches and quantities',
    steps:
      'Search by product or batch → open batch details → verify sellable, reserved and blocked stock.',
    target: { route: 'inventory', view: 'Stock batches & bins' },
    icon: 'workspace',
    keywords: 'inventory bin expiry count shelf lot batch'
  },
  {
    title: 'Review a stock count',
    detail: 'Counts, adjustments and disposal',
    steps: 'Open the submitted count → check the discrepancy → accept or request recount.',
    target: { route: 'inventory', view: 'Counts' },
    icon: 'forms',
    keywords: 'count adjustment damage wastage disposal approve'
  },
  {
    title: 'Check a customer refund',
    detail: 'Refund tracking and payment reconciliation',
    steps:
      'Find the refund request → review status → use support and finance to resolve discrepancies.',
    target: { route: 'reconciliation', view: 'Refund requests' },
    icon: 'billing',
    keywords: 'payment money refund credit'
  },
  {
    title: 'Help a customer',
    detail: 'Support cases and order issues',
    steps: 'Open the case → review messages and order details → record the decision.',
    target: { route: 'support' },
    icon: 'chat',
    keywords: 'support complaint message'
  },
  {
    title: 'Manage employee access',
    detail: 'Staff accounts, roles and authentication',
    steps: 'Find or create the employee → assign the correct role and store → complete enrollment.',
    target: { route: 'staff' },
    icon: 'teams',
    keywords: 'user account staff role permission mfa password',
    superOnly: true
  },
  {
    title: 'Set up a store',
    detail: 'Stores and delivery coverage',
    steps:
      'Create or review the store → configure service areas and coverage → configure delivery rules.',
    target: { route: 'platform', view: 'Stores' },
    icon: 'settings',
    keywords: 'platform store branch postcode configuration',
    superOnly: true
  },
  {
    title: 'Change delivery hours or capacity',
    detail: 'Schedules, fees and delivery slots',
    steps: 'Review the effective rules → choose the new schedule or capacity → confirm the change.',
    target: { route: 'planning', view: 'Operating schedules' },
    icon: 'calendar',
    keywords: 'timing fee capacity slot schedule',
    superOnly: true
  }
];
const money = (amount: number) => formatValue('amount_paise', amount);
const panel = 'bg-card min-w-0 rounded-2xl border p-5 shadow-sm';
function StoreHealth({
  stores,
  selected,
  days
}: {
  stores: Store[];
  selected: string;
  days: string;
}) {
  const [page, setPage] = useState(0);
  const visible = stores.slice(page * 12, page * 12 + 12);
  const results = useQueries({
    queries: visible.map((s) => ({
      queryKey: ['overview', s.id, days],
      queryFn: ({ signal }: { signal: AbortSignal }) => load(s.id, days, signal),
      retry: false,
      refetchInterval: 30000,
      enabled: s.is_active
    }))
  });
  return (
    <section className={panel}>
      <div className='flex flex-wrap items-center justify-between gap-3 mb-4'>
        <div>
          <p className='text-muted-foreground text-xs font-semibold uppercase tracking-wider'>
            Network overview
          </p>
          <h2 className='text-xl font-semibold'>Your stores</h2>
          <p className='text-sm text-muted-foreground'>
            Choose a branch to manage its work. Counts are store-specific.
          </p>
        </div>
        <Link
          className='text-primary text-sm font-medium hover:underline'
          href={url(selected, { route: 'platform', view: 'Stores' })}
        >
          Manage stores
        </Link>
      </div>
      <div className='grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'>
        {visible.map((s, i) => {
          const q = results[i],
            a = q.data;
          return (
            <Link
              key={s.id}
              href={url(s.id, { route: 'overview' })}
              className={cn(
                'rounded-xl border p-3 hover:border-primary transition-colors',
                s.id === selected && 'border-primary bg-primary/5'
              )}
            >
              <div className='flex items-start gap-3'>
                <span className='rounded-lg bg-muted p-2'>
                  <Icons.workspace className='size-5' />
                </span>
                <div className='min-w-0 flex-1'>
                  <p className='font-semibold'>{s.name}</p>
                  <p className='text-muted-foreground text-xs'>
                    {s.code} · {s.id === selected ? 'Selected store' : 'Open workspace'}
                  </p>
                </div>
                <Icons.chevronRight className='size-4' />
              </div>
              <div className='mt-2 text-sm'>
                {!s.is_active
                  ? 'Inactive store'
                  : q.isError
                    ? 'Status unavailable'
                    : !a
                      ? 'Loading store…'
                      : formatValue('availability', a.availability)}
              </div>
              {a && (
                <div className='mt-2 grid grid-cols-3 gap-2 text-center'>
                  <div className='rounded-lg bg-muted/50 p-2'>
                    <strong className='block text-lg'>{a.orders}</strong>
                    <span className='text-xs text-muted-foreground'>Orders ({days}d)</span>
                  </div>
                  <div className='rounded-lg bg-muted/50 p-2'>
                    <strong className='block text-lg'>{a.picking_tasks + a.delivery_tasks}</strong>
                    <span className='text-xs text-muted-foreground'>Active tasks</span>
                  </div>
                  <div className='rounded-lg bg-muted/50 p-2'>
                    <strong className='block text-lg'>{a.inventory_exceptions}</strong>
                    <span className='text-xs text-muted-foreground'>Stock issues</span>
                  </div>
                </div>
              )}
            </Link>
          );
        })}
      </div>
      {stores.length > 12 && (
        <div className='mt-3 flex justify-end items-center gap-2'>
          <Button variant='outline' disabled={page === 0} onClick={() => setPage((p) => p - 1)}>
            Previous
          </Button>
          <span className='text-xs text-muted-foreground'>
            Page {page + 1} / {Math.ceil(stores.length / 12)}
          </span>
          <Button
            variant='outline'
            disabled={(page + 1) * 12 >= stores.length}
            onClick={() => setPage((p) => p + 1)}
          >
            Next
          </Button>
        </div>
      )}
    </section>
  );
}

export function Overview({
  store,
  stores,
  superAdmin,
  name
}: {
  store: string;
  stores: Store[];
  superAdmin: boolean;
  name: string;
}) {
  const [days, setDays] = useState('7');
  const [chart, setChart] = useState<'sales' | 'orders'>('sales');
  const [search, setSearch] = useState('');
  const [showAll, setShowAll] = useState(false);
  const [expanded, setExpanded] = useState(false);
  const result = useQuery({
    queryKey: ['overview', store, days],
    queryFn: ({ signal }) => load(store, days, signal),
    retry: false,
    refetchInterval: 30000
  });
  const supplierAlerts = useQuery({
    queryKey: ['supplier-alert', store],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(supplierPath, store, { status: 'PENDING', limit: '1' }), {
        signal
      }) as Promise<{ pending: number }>,
    retry: false,
    refetchInterval: 30000
  });
  const data = result.data;
  const attention = alerts.filter((a) => data && data[a.key] > 0);
  const terms = search.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const filtered = guides.filter((g) => {
    const searchable = [g.title, g.detail, g.keywords, g.steps].join(' ').toLowerCase();
    return (!g.superOnly || superAdmin) && terms.every((term) => searchable.includes(term));
  });
  const selected = stores.find((s) => s.id === store);
  const period = days === '1' ? 'Today' : 'Last ' + days + ' calendar days';
  const metrics = [
    {
      title: 'Gross invoiced',
      value: data ? money(data.invoiced_paise) : null,
      note: 'Issued invoices / before credits',
      route: 'finance',
      icon: Icons.billing
    },
    {
      title: 'Orders received',
      value: data?.orders,
      note: 'All orders created in period',
      route: 'orders',
      icon: Icons.post
    },
    {
      title: 'Delivered orders',
      value: data?.delivered,
      note: 'Completed successful deliveries',
      route: 'delivery',
      icon: Icons.calendar
    },
    {
      title: 'Credit notes issued',
      value: data ? money(data.credit_paise) : null,
      note: 'Issued credits / not cash refunds',
      route: 'finance',
      icon: Icons.billing
    }
  ];
  const chartData = (data?.daily ?? []).map((row) => ({
    ...row,
    label: new Intl.DateTimeFormat('en-IN', {
      day: 'numeric',
      month: 'short',
      timeZone: 'UTC'
    }).format(new Date(row.day + 'T00:00:00Z')),
    invoiced: row.invoiced_paise / 100,
    credits: row.credit_paise / 100
  }));
  return (
    <div className='wc-overview grid gap-5'>
      <section className='flex flex-wrap items-center justify-between gap-4 rounded-xl border bg-card p-5'>
        <div className='min-w-0'>
          <p className='text-xs font-semibold uppercase tracking-widest text-muted-foreground'>
            {superAdmin ? 'Network workspace' : 'Store workspace'}
          </p>
          <h2 className='mt-1 text-2xl font-semibold tracking-tight'>
            Welcome, {name.split(' ')[0]}
          </h2>
          <p className='mt-1 flex flex-wrap items-center gap-2 text-sm text-muted-foreground'>
            <Icons.workspace className='size-4' /> {selected?.name ?? 'Selected store'}
            {data && <StatusBadge value={data.availability} field='availability' />}
          </p>
        </div>
        <div className='flex flex-wrap items-end gap-3'>
          <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
            Reporting period
            <select
              value={days}
              onChange={(event) => setDays(event.target.value)}
              className='h-9 rounded-lg border bg-background px-3 text-sm text-foreground'
            >
              <option value='1'>Today</option>
              <option value='7'>Last 7 days</option>
              <option value='30'>Last 30 days</option>
            </select>
          </label>
          <Button
            variant='outline'
            disabled={result.isFetching || supplierAlerts.isFetching}
            onClick={() => {
              void result.refetch();
              void supplierAlerts.refetch();
            }}
          >
            {result.isFetching ? 'Refreshing...' : 'Refresh'}
          </Button>
          <p className='basis-full text-right text-xs text-muted-foreground'>
            {data
              ? 'Updated ' +
                new Intl.DateTimeFormat('en-IN', {
                  hour: '2-digit',
                  minute: '2-digit',
                  second: '2-digit',
                  timeZone: data.timezone
                }).format(new Date(data.as_of))
              : 'Live store data'}{' '}
            / every 30 seconds
          </p>
        </div>
      </section>
      <section className='grid gap-3 sm:grid-cols-2 xl:grid-cols-4' aria-label='Store performance'>
        {metrics.map((metric) => (
          <Link
            key={metric.title}
            href={url(store, { route: metric.route })}
            className='wc-record-card min-w-0 rounded-xl border bg-card p-4'
          >
            <div className='flex items-center justify-between gap-2'>
              <p className='text-sm font-medium text-muted-foreground'>{metric.title}</p>
              <span className='grid size-9 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary'>
                <metric.icon className='size-5' />
              </span>
            </div>
            {result.isPending ? (
              <Skeleton className='mt-3 h-8 w-24' />
            ) : (
              <p className='mt-2 break-words text-2xl font-semibold tracking-tight tabular-nums'>
                {metric.value ?? 'Unavailable'}
              </p>
            )}
            <p className='mt-2 text-xs text-muted-foreground'>{metric.note}</p>
            <p className='mt-1 text-xs text-muted-foreground'>{period}</p>
          </Link>
        ))}
      </section>
      <section className='grid gap-4 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]'>
        <div className={panel}>
          <div className='mb-4 flex flex-wrap items-start justify-between gap-3'>
            <div>
              <h2 className='text-lg font-semibold'>Store performance</h2>
              <p className='text-xs text-muted-foreground'>{period} / Store local time</p>
            </div>
            <div role='group' aria-label='Chart type' className='flex rounded-lg border p-1'>
              <Button
                size='sm'
                variant={chart === 'sales' ? 'default' : 'ghost'}
                aria-pressed={chart === 'sales'}
                onClick={() => setChart('sales')}
              >
                Invoices
              </Button>
              <Button
                size='sm'
                variant={chart === 'orders' ? 'default' : 'ghost'}
                aria-pressed={chart === 'orders'}
                onClick={() => setChart('orders')}
              >
                Orders
              </Button>
            </div>
          </div>
          {result.isPending ? (
            <Skeleton className='h-64' />
          ) : result.isError || !data ? (
            <p role='alert' className='rounded-lg border p-4 text-destructive'>
              Performance data unavailable.{' '}
              <Button variant='outline' onClick={() => void result.refetch()}>
                Retry
              </Button>
            </p>
          ) : (
            <>
              <div className='mb-3 flex flex-wrap gap-x-5 gap-y-2 text-xs text-muted-foreground'>
                <span className='flex items-center gap-2'>
                  <span className='size-2.5 rounded-sm bg-primary' />
                  {chart === 'sales' ? 'Gross invoiced' : 'Orders received'}
                </span>
                <span className='flex items-center gap-2'>
                  <span className='size-2.5 rounded-sm bg-chart-2' />
                  {chart === 'sales' ? 'Credit notes' : 'Delivered'}
                </span>
              </div>
              <div className='h-64 w-full min-w-0'>
                <ResponsiveContainer width='100%' height='100%'>
                  {chart === 'sales' && days !== '1' ? (
                    <AreaChart data={chartData} margin={{ top: 8, right: 12, left: 0, bottom: 0 }}>
                      <CartesianGrid
                        vertical={false}
                        stroke='var(--border)'
                        strokeDasharray='3 3'
                      />
                      <XAxis
                        dataKey='label'
                        tick={{ fontSize: 11, fill: 'var(--muted-foreground)' }}
                        tickLine={false}
                        axisLine={false}
                        minTickGap={18}
                      />
                      <YAxis
                        tick={{ fontSize: 11, fill: 'var(--muted-foreground)' }}
                        tickLine={false}
                        axisLine={false}
                        width={65}
                        tickFormatter={(v) =>
                          new Intl.NumberFormat('en-IN', {
                            notation: 'compact',
                            currency: 'INR',
                            style: 'currency'
                          }).format(Number(v))
                        }
                      />
                      <Tooltip
                        contentStyle={{
                          background: 'var(--card)',
                          borderColor: 'var(--border)',
                          color: 'var(--foreground)',
                          borderRadius: 8
                        }}
                        formatter={(v) => money(Number(v) * 100)}
                      />
                      <Area
                        type='linear'
                        dataKey='invoiced'
                        name='Gross invoiced'
                        stroke='var(--primary)'
                        fill='var(--primary)'
                        fillOpacity={0.12}
                        strokeWidth={2}
                        isAnimationActive={false}
                      />
                      <Area
                        type='linear'
                        dataKey='credits'
                        name='Credit notes'
                        stroke='var(--chart-2)'
                        fill='var(--chart-2)'
                        fillOpacity={0.08}
                        strokeWidth={2}
                        isAnimationActive={false}
                      />
                    </AreaChart>
                  ) : (
                    <BarChart data={chartData} margin={{ top: 8, right: 12, left: 0, bottom: 0 }}>
                      <CartesianGrid
                        vertical={false}
                        stroke='var(--border)'
                        strokeDasharray='3 3'
                      />
                      <XAxis
                        dataKey='label'
                        tick={{ fontSize: 11, fill: 'var(--muted-foreground)' }}
                        tickLine={false}
                        axisLine={false}
                        minTickGap={18}
                      />
                      <YAxis
                        allowDecimals={chart === 'sales'}
                        tick={{ fontSize: 11, fill: 'var(--muted-foreground)' }}
                        tickLine={false}
                        axisLine={false}
                        width={65}
                        tickFormatter={(v) =>
                          chart === 'sales'
                            ? new Intl.NumberFormat('en-IN', {
                                notation: 'compact',
                                currency: 'INR',
                                style: 'currency'
                              }).format(Number(v))
                            : String(v)
                        }
                      />
                      <Tooltip
                        contentStyle={{
                          background: 'var(--card)',
                          borderColor: 'var(--border)',
                          color: 'var(--foreground)',
                          borderRadius: 8
                        }}
                        formatter={(v) => (chart === 'sales' ? money(Number(v) * 100) : String(v))}
                      />
                      <Bar
                        dataKey={chart === 'sales' ? 'invoiced' : 'orders'}
                        name={chart === 'sales' ? 'Gross invoiced' : 'Orders received'}
                        fill='var(--primary)'
                        radius={[4, 4, 0, 0]}
                        maxBarSize={32}
                        isAnimationActive={false}
                      />
                      <Bar
                        dataKey={chart === 'sales' ? 'credits' : 'delivered'}
                        name={chart === 'sales' ? 'Credit notes' : 'Delivered'}
                        fill='var(--chart-2)'
                        radius={[4, 4, 0, 0]}
                        maxBarSize={32}
                        isAnimationActive={false}
                      />
                    </BarChart>
                  )}
                </ResponsiveContainer>
              </div>
              <p className='mt-3 text-xs text-muted-foreground'>
                {chart === 'sales'
                  ? 'Invoice and credit note issue dates, including tax. Not net revenue or cash collected.'
                  : 'Orders are grouped by creation date; deliveries by successful completion date. These are independent counts.'}
              </p>
              <details className='mt-3 border-t pt-2 text-xs'>
                <summary className='cursor-pointer font-medium text-primary'>
                  View chart data
                </summary>
                <div className='mt-2 max-h-52 overflow-auto'>
                  <table className='w-full text-left'>
                    <thead>
                      <tr>
                        <th>Date</th>
                        <th>Orders</th>
                        <th>Delivered</th>
                        <th>Invoices</th>
                        <th>Credits</th>
                      </tr>
                    </thead>
                    <tbody>
                      {chartData.map((row) => (
                        <tr key={row.day} className='border-t'>
                          <td className='py-1'>{row.label}</td>
                          <td>{row.orders}</td>
                          <td>{row.delivered}</td>
                          <td>{money(row.invoiced_paise)}</td>
                          <td>{money(row.credit_paise)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </details>
            </>
          )}
        </div>
        <div className={panel}>
          <h2 className='text-lg font-semibold'>Active operations</h2>
          <p className='mb-3 text-xs text-muted-foreground'>
            Current queues / independent of reporting period
          </p>
          {[
            {
              title: 'Picking & packing',
              value: data?.picking_tasks,
              route: 'fulfilment',
              icon: Icons.product
            },
            {
              title: 'Active deliveries',
              value: data?.delivery_tasks,
              route: 'delivery',
              icon: Icons.calendar
            },
            {
              title: 'Supplier requests',
              value: supplierAlerts.data?.pending,
              route: 'catalogue',
              view: 'Supplier requests',
              icon: Icons.workspace
            },
            {
              title: 'Open customer cases',
              value: data?.support_cases,
              route: 'support',
              icon: Icons.chat
            }
          ].map((x) => (
            <Link
              key={x.title}
              href={url(store, { route: x.route, view: x.view })}
              className='flex items-center gap-3 border-b py-3 last:border-0 hover:text-primary'
            >
              <span className='grid size-9 shrink-0 place-items-center rounded-lg bg-muted'>
                <x.icon className='size-5 text-primary' />
              </span>
              <span className='flex-1 text-sm font-medium'>{x.title}</span>
              <strong className='text-lg tabular-nums'>{x.value ?? 'Unavailable'}</strong>
              <Icons.chevronRight className='size-4 shrink-0 text-muted-foreground' />
            </Link>
          ))}
          <Link
            href={url(store, { route: 'fulfilment', tab: 'Exceptions' })}
            className='mt-3 flex items-center justify-between rounded-lg bg-muted/40 p-3 text-sm font-medium'
          >
            Order exceptions
            <Icons.chevronRight className='size-4' />
          </Link>
        </div>
      </section>
      {superAdmin && <StoreHealth stores={stores} selected={store} days={days} />}
      <section className={panel}>
        <div className='flex items-center justify-between gap-3 mb-4'>
          <div>
            <p className='text-muted-foreground text-xs font-semibold uppercase tracking-wider'>
              Decision queue
            </p>
            <h2 className='text-xl font-semibold'>Needs your attention</h2>
            <p className='text-sm text-muted-foreground'>
              Open the relevant workspace directly. Counts are not unique orders.
            </p>
          </div>
          <span className='rounded-lg bg-muted px-3 py-2 text-sm font-medium'>
            {data ? attention.length + ' categories' : 'Checking…'}
          </span>
        </div>
        <Link
          className='mb-3 flex items-center justify-between rounded-xl border border-primary/40 bg-primary/5 p-3 font-medium text-primary'
          href={url(store, { route: 'tasks' })}
        >
          Open Task Centre <Icons.arrowRight className='size-4' />
        </Link>
        {supplierAlerts.data && supplierAlerts.data.pending > 0 && (
          <Link
            href={url(store, { route: 'catalogue', view: 'Supplier requests' })}
            className='mb-3 flex items-center gap-3 rounded-xl border p-3 hover:border-primary'
          >
            <Icons.workspace className='size-5 text-primary' />
            <span className='flex-1'>
              <strong>Supplier requests</strong>
              <span className='block text-sm text-muted-foreground'>
                Review new suppliers and supporting invoices.
              </span>
            </span>
            <strong>{supplierAlerts.data.pending}</strong>
            <Icons.chevronRight className='size-4' />
          </Link>
        )}
        {supplierAlerts.isError && (
          <p className='text-sm text-muted-foreground mb-2'>
            Supplier request count unavailable. Open Products / Supplier requests to retry.
          </p>
        )}
        {result.isError ? (
          <p role='alert' className='rounded-lg border p-4 text-destructive'>
            Unable to load store status. {result.error.message}{' '}
            <Button variant='outline' onClick={() => result.refetch()}>
              Retry
            </Button>
          </p>
        ) : !data ? (
          <Skeleton className='h-24' />
        ) : attention.length === 0 ? (
          <div className='flex gap-3 rounded-xl bg-muted/50 p-4 items-center'>
            <Icons.circleCheck className='size-7 text-primary' />
            <div>
              <p className='font-semibold'>No alerts in the monitored categories</p>
              <p className='text-sm text-muted-foreground'>
                Check picking and delivery queues for active work and order-level exceptions.
              </p>
            </div>
          </div>
        ) : (
          <div className='grid gap-2'>
            {(expanded ? attention : attention.slice(0, 4)).map((a) => {
              const I = Icons[a.icon];
              return (
                <Link
                  href={url(store, a.target)}
                  key={a.key}
                  className='flex flex-wrap items-center gap-3 rounded-xl border p-3 hover:bg-muted/40 hover:border-primary'
                >
                  <span className='grid size-10 place-items-center rounded-xl bg-muted'>
                    <I className='size-5' />
                  </span>
                  <div className='flex-1 min-w-40'>
                    <p className='font-semibold'>
                      {a.title}{' '}
                      <span className='ml-2 rounded-full bg-muted px-2 py-0.5 text-sm tabular-nums'>
                        {data[a.key]}
                      </span>
                    </p>
                    <p className='text-sm text-muted-foreground'>{a.detail}</p>
                  </div>
                  <span className='text-primary font-medium text-sm flex items-center gap-1'>
                    {a.action}
                    <Icons.chevronRight className='size-4' />
                  </span>
                </Link>
              );
            })}
            {attention.length > 4 && (
              <Button variant='ghost' onClick={() => setExpanded((x) => !x)}>
                {expanded ? 'Show fewer alerts' : 'Show all ' + attention.length + ' categories'}
              </Button>
            )}
          </div>
        )}
      </section>
      <section className={panel}>
        <div className='flex items-center justify-between gap-3 mb-3'>
          <h2 className='text-lg font-semibold'>Recent orders</h2>
          <Link
            className='text-primary text-sm font-medium hover:underline'
            href={url(store, { route: 'orders' })}
          >
            All orders
          </Link>
        </div>
        {result.isPending ? (
          <Skeleton className='h-20' />
        ) : result.isError || !data ? (
          <p className='text-sm text-muted-foreground'>Recent orders unavailable.</p>
        ) : data.recent_orders.length === 0 ? (
          <p className='text-sm text-muted-foreground'>No orders for this store.</p>
        ) : (
          <div className='divide-y'>
            {data.recent_orders.map((o) => (
              <Link
                key={o.id}
                href={
                  url(store, { route: 'orders' }) +
                  '&q=' +
                  encodeURIComponent(String(o.public_ref ?? ''))
                }
                className='flex flex-wrap items-center gap-3 py-3 hover:bg-muted/30'
              >
                <Icons.post className='size-5 text-muted-foreground' />
                <div className='flex-1 min-w-40'>
                  <p className='font-medium break-all text-sm'>{String(o.public_ref ?? 'Order')}</p>
                  <p className='text-xs text-muted-foreground'>
                    {formatValue('channel', o.channel)} /{' '}
                    {new Intl.DateTimeFormat('en-IN', {
                      dateStyle: 'medium',
                      timeStyle: 'short',
                      timeZone: data.timezone
                    }).format(new Date(o.created_at))}
                  </p>
                </div>
                <span className='font-medium'>{formatValue('payable_paise', o.payable_paise)}</span>
                <StatusBadge value={o.status} />
                <Icons.chevronRight className='size-4' />
              </Link>
            ))}
          </div>
        )}
      </section>
      <section className={panel}>
        <div className='flex items-center gap-3'>
          <span className='bg-primary/10 text-primary rounded-xl p-3'>
            <Icons.sparkles className='size-6' />
          </span>
          <div>
            <h2 className='text-xl font-semibold'>Quick actions</h2>
            <p className='text-sm text-muted-foreground'>
              Guided shortcuts for everyday store operations.
            </p>
          </div>
        </div>
        <div className='relative mt-4'>
          <Icons.search className='absolute top-3 left-3 size-5 text-muted-foreground' />
          <input
            aria-label='Search help by task'
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder='Try “cancel order”, “refund” or “stock count”'
            className='h-11 w-full rounded-xl border bg-background pl-10 pr-3'
          />
        </div>
        <div className='grid gap-3 mt-4 md:grid-cols-2 xl:grid-cols-3'>
          {(showAll || search ? filtered : filtered.slice(0, 6)).map((g) => {
            const I = Icons[g.icon];
            return (
              <Link
                key={g.title}
                href={url(store, g.target)}
                className='rounded-xl border p-4 hover:border-primary hover:bg-muted/20'
              >
                <div className='flex gap-2 items-center'>
                  <I className='size-5 text-primary shrink-0' />
                  <p className='font-semibold'>{g.title}</p>
                </div>
                <p className='text-sm text-muted-foreground mt-2'>{g.detail}</p>
                <p className='text-xs mt-3 leading-relaxed'>{g.steps}</p>
                <p className='flex items-center gap-1 mt-3 text-sm font-medium text-primary'>
                  Start task <Icons.arrowRight className='size-4' />
                </p>
              </Link>
            );
          })}
        </div>
        {filtered.length === 0 && (
          <p className='text-sm text-muted-foreground mt-4'>
            No matching guide. Try another term or use the navigation menu.
          </p>
        )}
        {!search && filtered.length > 6 && (
          <Button variant='outline' className='mt-4' onClick={() => setShowAll((x) => !x)}>
            {showAll ? 'Show common tasks' : 'View all task guides'}
          </Button>
        )}
      </section>
    </div>
  );
}
