'use client';

import { Button } from '@/components/ui/button';
import { Icons } from '@/components/icons';
import { Skeleton } from '@/components/ui/skeleton';
import {
  operationUrl,
  operationsRequest,
  formatValue,
  rows
} from '@/features/operations/api/service';
import { workspaces } from '@/features/operations/api/workspaces';
import { useQuery } from '@tanstack/react-query';
import { IconArrowUpRight } from '@tabler/icons-react';
import Link from 'next/link';
import { useState } from 'react';
import {
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis
} from 'recharts';

interface OverviewData {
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
const metrics = [
  ['orders', 'Orders', 'orders'],
  ['pending_approvals', 'Pending product reviews', 'catalogue'],
  ['inventory_exceptions', 'Open stock exceptions', 'inventory'],
  ['near_expiry_lots', 'Near-expiry lots', 'inventory'],
  ['picking_tasks', 'Active pick tasks', 'fulfilment'],
  ['delivery_tasks', 'Active delivery tasks', 'delivery'],
  ['payment_exceptions', 'Payment exceptions', 'finance'],
  ['refunds', 'Pending refunds', 'finance'],
  ['support_cases', 'Open support cases', 'support'],
  ['cash_variances', 'Open cash variances', 'delivery']
] as const;
const headlineMetrics = ['orders', 'picking_tasks', 'delivery_tasks', 'payment_exceptions'];
const cards = {
  orders: 'post',
  picking_tasks: 'product',
  delivery_tasks: 'calendar',
  payment_exceptions: 'billing'
} as const;
const queueColors = ['#5145b8', '#13abae', '#8e80e9', '#b2a5fa'];
const panel =
  'bg-card min-w-0 rounded-2xl border border-[#e2def8] p-4 shadow-[0_4px_15px_#28236a0d] dark:border-border';

const workspaceUrl = (route: string, store: string) =>
  '/dashboard/' + route + '?store=' + encodeURIComponent(store);

export function Overview({ store }: { store: string }) {
  const [days, setDays] = useState('30');
  const result = useQuery({
    queryKey: ['overview', store, days],
    queryFn: async ({ signal }) =>
      (await operationsRequest(
        operationUrl('/v1/manager/stores/{store_id}/dashboard', store, { days }),
        { signal }
      )) as OverviewData,
    retry: false
  });
  const recent = useQuery({
    queryKey: ['overview', store, 'recent-orders'],
    queryFn: async ({ signal }) =>
      rows(
        await operationsRequest(
          operationUrl(workspaces.orders.views[0].path, store, { limit: '5' }),
          { signal }
        )
      ),
    retry: false
  });
  const data = result.data;
  const queues = data
    ? [
        { queue: 'Product review', count: data.pending_approvals },
        { queue: 'Picking', count: data.picking_tasks },
        { queue: 'Delivery', count: data.delivery_tasks },
        { queue: 'Support', count: data.support_cases }
      ]
    : [];
  return (
    <div className='grid gap-5'>
      <div className='flex flex-wrap items-center justify-between gap-3'>
        <div>
          <p className='text-muted-foreground text-sm'>Store availability</p>
          <p className='font-semibold'>
            {data ? formatValue('availability', data.availability) : '—'}
          </p>
        </div>
        <div className='flex items-center gap-2'>
          <select
            aria-label='Order date range'
            value={days}
            onChange={(event) => setDays(event.target.value)}
            className='bg-background h-8 rounded-md border px-2 text-sm'
          >
            <option value='1'>Orders · 24 hours</option>
            <option value='7'>Orders · 7 days</option>
            <option value='30'>Orders · 30 days</option>
          </select>
          <Button
            variant='outline'
            disabled={result.isFetching || recent.isFetching}
            onClick={() => {
              void result.refetch();
              void recent.refetch();
            }}
          >
            Refresh
          </Button>
        </div>
      </div>
      {result.isError && (
        <p role='alert' className='text-destructive'>
          {result.error.message}
        </p>
      )}
      <div className='grid gap-3 sm:grid-cols-2 xl:grid-cols-4'>
        {metrics
          .filter(([key]) => headlineMetrics.includes(key))
          .map(([key, label, route]) => {
            const Graphic = Icons[cards[key as keyof typeof cards]];
            return (
              <Link
                key={key}
                href={workspaceUrl(route, store)}
                className='bg-card hover:border-primary focus-visible:ring-ring flex min-h-24 items-center gap-3 rounded-2xl border border-[#e2def8] p-4 shadow-[0_4px_15px_#28236a0d] focus-visible:ring-2 dark:border-border'
              >
                <span className='grid size-12 shrink-0 place-items-center rounded-xl bg-[linear-gradient(140deg,#eeeaff,#d6cdfa)] text-[#45339f]'>
                  <Graphic className='size-6' aria-hidden='true' />
                </span>
                <div className='min-w-0'>
                  <div className='text-muted-foreground flex items-center justify-between gap-2 text-sm'>
                    {label}
                    <IconArrowUpRight aria-hidden='true' size={16} />
                  </div>
                  {result.isPending ? (
                    <Skeleton className='h-6 w-14' />
                  ) : (
                    <span className='text-2xl font-semibold tabular-nums'>
                      {data?.[key] ?? '—'}
                    </span>
                  )}
                </div>
              </Link>
            );
          })}
      </div>
      {data && (
        <div className='grid gap-4 lg:grid-cols-2 xl:grid-cols-[minmax(0,1.55fr)_minmax(0,1fr)_minmax(0,1fr)]'>
          <section className={panel}>
            <h2 className='mb-3 font-semibold'>Active work queues</h2>
            <div
              className='h-64'
              aria-label={
                'Product review ' +
                data.pending_approvals +
                ', picking ' +
                data.picking_tasks +
                ', delivery ' +
                data.delivery_tasks +
                ', support ' +
                data.support_cases
              }
            >
              <ResponsiveContainer width='100%' height='100%'>
                <BarChart data={queues}>
                  <CartesianGrid vertical={false} stroke='var(--border)' />
                  <XAxis
                    dataKey='queue'
                    tick={{ fill: 'var(--muted-foreground)', fontSize: 11 }}
                    interval={0}
                  />
                  <YAxis
                    allowDecimals={false}
                    width={34}
                    tick={{ fill: 'var(--muted-foreground)', fontSize: 11 }}
                  />
                  <Tooltip />
                  <Bar
                    dataKey='count'
                    name='Records'
                    fill='#7768d9'
                    radius={[6, 6, 0, 0]}
                    isAnimationActive={false}
                  />
                </BarChart>
              </ResponsiveContainer>
            </div>
          </section>
          <section className={panel}>
            <h2 className='font-semibold'>Work by queue</h2>
            {queues.some(({ count }) => count > 0) ? (
              <div className='h-40' aria-hidden='true'>
                <ResponsiveContainer width='100%' height='100%'>
                  <PieChart>
                    <Pie
                      data={queues}
                      dataKey='count'
                      nameKey='queue'
                      innerRadius='58%'
                      outerRadius='92%'
                      isAnimationActive={false}
                    >
                      {queues.map(({ queue }, index) => (
                        <Cell key={queue} fill={queueColors[index]} />
                      ))}
                    </Pie>
                    <Tooltip />
                  </PieChart>
                </ResponsiveContainer>
              </div>
            ) : (
              <p className='text-muted-foreground py-4 text-sm'>No active work records.</p>
            )}
            <ul className='grid gap-2 text-sm'>
              {queues.map(({ queue, count }, index) => (
                <li key={queue} className='flex items-center gap-2'>
                  <span
                    className='size-2 rounded-full'
                    style={{ backgroundColor: queueColors[index] }}
                    aria-hidden='true'
                  />
                  <span>{queue}</span>
                  <span className='ml-auto font-semibold'>{count}</span>
                </li>
              ))}
            </ul>
          </section>
          <section className={panel}>
            <h2 className='mb-3 font-semibold'>Alerts and reviews</h2>
            <ul className='grid gap-2'>
              {metrics
                .filter(([key]) => !headlineMetrics.includes(key))
                .map(([key, label, route]) => (
                  <li key={key}>
                    <Link
                      href={workspaceUrl(route, store)}
                      className='hover:text-primary focus-visible:ring-ring flex min-h-10 items-center justify-between gap-3 rounded-lg bg-[#f1edff] px-3 text-sm focus-visible:ring-2 dark:bg-muted'
                    >
                      <span>{label}</span>
                      <span className='font-semibold tabular-nums'>{data[key]}</span>
                    </Link>
                  </li>
                ))}
            </ul>
          </section>
        </div>
      )}
      <section className={panel}>
        <div className='mb-3 flex flex-wrap items-center justify-between gap-2'>
          <h2 className='font-semibold'>Order snapshot</h2>
          <Link
            href={workspaceUrl('orders', store)}
            className='text-primary text-sm font-semibold hover:underline'
          >
            View all orders
          </Link>
        </div>
        {recent.isPending ? (
          <Skeleton className='h-20 motion-reduce:animate-none' />
        ) : recent.isError ? (
          <p className='text-muted-foreground text-sm' role='status'>
            Recent orders could not be loaded.
          </p>
        ) : recent.data.length === 0 ? (
          <p className='text-muted-foreground text-sm'>No orders for this store.</p>
        ) : (
          <div className='overflow-x-auto'>
            <table className='w-full whitespace-nowrap text-left text-sm'>
              <thead className='bg-[#f1edff] dark:bg-muted'>
                <tr>
                  {['Order', 'Channel', 'Total', 'Status'].map((label) => (
                    <th key={label} scope='col' className='px-3 py-2'>
                      {label}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody className='divide-y'>
                {recent.data.map((order, index) => (
                  <tr key={String(order.id ?? index)}>
                    {['public_ref', 'channel', 'payable_paise', 'status'].map((key) => (
                      <td key={key} className='px-3 py-2'>
                        {formatValue(key, order[key])}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
}
