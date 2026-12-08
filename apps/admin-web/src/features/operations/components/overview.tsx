'use client';

import { Button } from '@/components/ui/button';
import { Skeleton } from '@/components/ui/skeleton';
import { operationUrl, operationsRequest, formatValue } from '@/features/operations/api/service';
import { useQuery } from '@tanstack/react-query';
import { IconArrowUpRight } from '@tabler/icons-react';
import Link from 'next/link';
import { useState } from 'react';
import { Bar, BarChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';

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

const workspaceUrl = (route: string, store: string) =>
  '/dashboard/' + route + '?store=' + encodeURIComponent(store);

export function Overview({ store }: { store: string }) {
  const [days, setDays] = useState('7');
  const result = useQuery({
    queryKey: ['overview', store, days],
    queryFn: async ({ signal }) =>
      (await operationsRequest(
        operationUrl('/v1/manager/stores/{store_id}/dashboard', store, { days }),
        { signal }
      )) as OverviewData,
    retry: false
  });
  const data = result.data;
  return (
    <div className='grid gap-5'>
      <div className='bg-card flex flex-wrap items-center justify-between gap-3 rounded-xl border px-4 py-3'>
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
          <Button variant='outline' disabled={result.isFetching} onClick={() => result.refetch()}>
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
          .map(([key, label, route]) => (
            <Link
              key={key}
              href={workspaceUrl(route, store)}
              className='bg-card hover:border-primary focus-visible:ring-ring grid min-h-24 content-between gap-2 rounded-xl border p-4 focus-visible:ring-2'
            >
              <div className='text-muted-foreground flex items-center justify-between gap-2 text-sm'>
                {label}
                <IconArrowUpRight aria-hidden='true' size={16} />
              </div>
              {result.isPending ? (
                <Skeleton className='h-6 w-14' />
              ) : (
                <span className='text-2xl font-semibold tabular-nums'>{data?.[key] ?? '—'}</span>
              )}
            </Link>
          ))}
      </div>
      {data && (
        <div className='grid gap-4 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]'>
          <section className='bg-card min-w-0 rounded-xl border p-4'>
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
                <BarChart
                  data={[
                    { queue: 'Product review', count: data.pending_approvals },
                    { queue: 'Picking', count: data.picking_tasks },
                    { queue: 'Delivery', count: data.delivery_tasks },
                    { queue: 'Support', count: data.support_cases }
                  ]}
                >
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
                  <Bar dataKey='count' name='Records' fill='var(--primary)' radius={[4, 4, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          </section>
          <section className='bg-card rounded-xl border px-4 py-3'>
            <h2 className='mb-2 font-semibold'>Review and exceptions</h2>
            <ul className='divide-y'>
              {metrics
                .filter(([key]) => !headlineMetrics.includes(key))
                .map(([key, label, route]) => (
                  <li key={key}>
                    <Link
                      href={workspaceUrl(route, store)}
                      className='hover:text-primary focus-visible:ring-ring flex min-h-11 items-center justify-between gap-3 rounded px-1 text-sm focus-visible:ring-2'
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
    </div>
  );
}
