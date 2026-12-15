'use client';
import Link from 'next/link';
import { useQuery } from '@tanstack/react-query';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { destination } from '@/features/operations/api/admin-navigation';
import {
  operationUrl,
  operationsRequest,
  rows,
  formatValue,
  type RecordRow
} from '@/features/operations/api/service';
import { RecordPresentation } from './record-presentation';
const pick = '/v1/fulfilment/stores/{store_id}/pick-tasks',
  delivery = '/v1/delivery/stores/{store_id}/tasks';
const sources = [
  {
    path: pick,
    title: 'Picking & packing',
    route: 'fulfilment',
    view: 'Pick tasks',
    tab: 'Orders'
  },
  { path: delivery, title: 'Delivery & returns', route: 'delivery', view: 'Delivery tasks' }
] as const;
function Stage({
  store,
  orderId,
  source
}: {
  store: string;
  orderId: string;
  source: (typeof sources)[number];
}) {
  const q = useQuery({
    queryKey: ['operations', store, 'order-connected', orderId, source.path],
    queryFn: async ({ signal }) => {
      const list = rows(
        await operationsRequest(
          operationUrl(source.path, store, { limit: '1', order_id: orderId }),
          { signal }
        )
      );
      const item = list.find((r) => r.order_id === orderId);
      if (!item) return { item: null, limited: false };
      const detail = await operationsRequest(
        operationUrl(source.path + '/{task_id}', store, { task_id: String(item.id) }),
        { signal }
      );
      return { item, detail, limited: false };
    },
    retry: false
  });
  const item = q.data?.item;
  return (
    <div className='rounded-xl border p-3 space-y-2'>
      <h4 className='font-semibold'>{source.title}</h4>
      {q.isError ? (
        <p role='alert' className='text-sm text-destructive'>
          {q.error.message}{' '}
          <Button variant='outline' onClick={() => q.refetch()}>
            Retry
          </Button>
        </p>
      ) : q.isPending ? (
        <p className='text-sm'>Loading current task...</p>
      ) : item ? (
        <>
          <p className='text-sm font-medium'>{formatValue('state', item.state)}</p>
          <details>
            <summary className='cursor-pointer text-sm text-muted-foreground'>
              Current work, progress and related details
            </summary>
            <div className='mt-2'>
              <RecordPresentation data={q.data?.detail} store={store} />
            </div>
          </details>
          <Link
            className='text-sm text-primary font-medium underline'
            href={destination(store, source.route, {
              view: source.view,
              record: String(item.id),
              order_id: orderId,
              ...('tab' in source ? { tab: source.tab } : {})
            })}
          >
            Open this task
          </Link>
        </>
      ) : (
        <p className='text-sm text-muted-foreground'>
          {q.data?.limited
            ? 'Task not found in the first 100 queue records. Open the full workspace.'
            : 'No matching task returned by this queue.'}
        </p>
      )}
      <Link
        href={destination(store, source.route, { view: source.view })}
        className='block text-xs text-muted-foreground underline'
      >
        Full workspace
      </Link>
    </div>
  );
}
export function OrderWorkflow({ store, record }: { store: string; record: RecordRow }) {
  const id = String(record.id ?? '');
  return (
    <section className='rounded-xl border bg-card p-4 space-y-3'>
      <div className='flex gap-2 items-center'>
        <Icons.forms className='size-5 text-primary' />
        <div>
          <h3 className='font-semibold'>Manage this order from start to finish</h3>
          <p className='text-sm text-muted-foreground'>
            Use the linked tasks for assignment, shortages, cancellation and returned bags.
          </p>
        </div>
      </div>
      <div className='grid gap-2 md:grid-cols-2'>
        {sources.map((s) => (
          <Stage key={s.path} store={store} orderId={id} source={s} />
        ))}
      </div>
      <div className='flex flex-wrap gap-2'>
        <Link
          className='rounded-lg border px-3 py-2 text-sm'
          href={destination(store, 'finance', {
            view: 'Order payments',
            record: id,
            q: String(record.public_ref ?? '')
          })}
        >
          Payments & documents
        </Link>
        <Link
          className='rounded-lg border px-3 py-2 text-sm'
          href={destination(store, 'support', { view: 'Support cases', order_id: id })}
        >
          Customer cases
        </Link>
      </div>
    </section>
  );
}
