'use client';

import { useState } from 'react';
import Link from 'next/link';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Dialog, DialogContent, DialogDescription, DialogTitle } from '@/components/ui/dialog';
import {
  operationUrl,
  operationsRequest,
  rows,
  GatewayError
} from '@/features/operations/api/service';
import { staffOptions } from '@/features/operations/api/workspaces';
import { LookupField } from './lookup-field';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { RecordPageSize } from './record-page-size';

const base = '/v1/fulfilment/stores/{store_id}/pick-tasks';
const tabs = ['Overview', 'Orders', 'Pickers', 'Exceptions', 'Completed'] as const;
type Tab = (typeof tabs)[number];
type Task = { id: string; order_id: string; picker_id: string | null; state: string };
type Line = {
  order_item_id: string;
  name: string;
  ordered: number;
  cancelled: number;
  picked: number;
};
type Scan = {
  id: string;
  product_name?: string;
  quantity: number;
  in_custody: number;
  unpicked: number;
  dispatched: number;
  batch?: string;
  bin_code?: string;
};
type Bag = {
  id: string;
  label_code: string;
  state: string;
  items: { pick_scan_id: string; quantity: number }[];
};
type Work = Task & {
  order_status: string;
  order_reference: string;
  order_revision: number;
  safety_blocked: boolean;
  blocking_reasons?: string[];
  lines: Line[];
  scans: Scan[];
  bags: Bag[];
  allocations: { product_name: string; remaining: number; batch: string; bin_code: string }[];
};
type Shortage = {
  id: string;
  state: string;
  missing: number;
  still_unallocated: number;
  reason?: string;
  product_name?: string;
};
type Item = { task: Task; work?: Work; shortages: Shortage[]; error?: string };
type Pending = {
  title: string;
  description: string;
  path: string;
  params: Record<string, string>;
  body: Record<string, unknown>;
  key: string;
};
const ref = (id: string) => id.slice(0, 8).toUpperCase();
const orderRef = (item: Item) => item.work?.order_reference || ref(item.task.order_id);
const sum = (lines: Line[], key: 'ordered' | 'cancelled' | 'picked') =>
  lines.reduce((n, l) => n + l[key], 0);
const issues = (item: Item) =>
  item.shortages.filter((s) => s.state === 'UNRESOLVED' && s.still_unallocated > 0);
const completed = (item: Item) => ['PACKED', 'CANCELLED'].includes(item.task.state);
const attention = (item: Item) =>
  !!item.error ||
  !!item.work?.safety_blocked ||
  item.work?.order_status === 'CANCEL_REQUESTED' ||
  (!completed(item) && issues(item).length > 0);
const active = (item: Item) => !completed(item);
function status(item: Item) {
  if (item.error) return 'Details unavailable';
  if (item.work?.order_status === 'CANCEL_REQUESTED') return 'Cancellation requested';
  if (item.work?.blocking_reasons?.some((r) => r.startsWith('DELIVERY_WINDOW_')))
    return 'Delivery delay';
  if (item.work?.safety_blocked) return 'Safety hold';
  if (!completed(item) && issues(item).length) return 'Needs attention';
  if (item.task.state === 'QUEUED') return 'Waiting for Picker';
  if (item.task.state === 'ASSIGNED') return 'Assigned';
  if (item.task.state === 'PACKED') return 'Packed';
  if (item.task.state === 'CANCELLED') return 'Cancelled';
  if (
    item.work?.lines?.length &&
    item.work.lines.every((l) => l.picked === l.ordered - l.cancelled)
  )
    return 'Packing';
  return 'Picking';
}
function Pill({ item }: { item: Item }) {
  return (
    <span
      className={
        'rounded-full px-3 py-1 text-xs font-semibold ' +
        (attention(item)
          ? 'bg-muted text-foreground'
          : item.task.state === 'PACKED'
            ? 'bg-accent text-accent-foreground'
            : 'bg-muted text-foreground')
      }
    >
      {status(item)}
    </span>
  );
}
function Progress({ item }: { item: Item }) {
  if (!item.work?.lines)
    return <p className='text-muted-foreground text-sm'>Progress unavailable</p>;
  const total = sum(item.work.lines, 'ordered') - sum(item.work.lines, 'cancelled');
  const picked = sum(item.work.lines, 'picked');
  return (
    <div className='space-y-1.5'>
      <div className='flex justify-between text-sm'>
        <span>
          {picked} of {total} units collected
        </span>
        <span>{total ? Math.min(100, Math.round((picked / total) * 100)) : 0}%</span>
      </div>
      <div className='bg-muted h-2 overflow-hidden rounded-full'>
        <div
          className='h-full rounded-full bg-primary'
          style={{ width: (total ? Math.max(0, Math.min(100, (picked / total) * 100)) : 0) + '%' }}
        />
      </div>
      {sum(item.work.lines, 'cancelled') > 0 && (
        <p className='text-muted-foreground text-xs'>
          {sum(item.work.lines, 'cancelled')} units removed with approval
        </p>
      )}
    </div>
  );
}

const slotLabel = (w: { starts_at: string; ends_at: string }) =>
  new Date(w.starts_at).toLocaleString('en-IN', {
    dateStyle: 'medium',
    timeStyle: 'short',
    timeZone: 'Asia/Kolkata'
  }) +
  ' / ' +
  new Date(w.ends_at).toLocaleTimeString('en-IN', {
    hour: 'numeric',
    minute: '2-digit',
    timeZone: 'Asia/Kolkata'
  }) +
  ' IST';
const reasonLabel = (r: string) =>
  (
    {
      DELIVERY_WINDOW_EXPIRED: 'The delivery window has expired.',
      DELIVERY_WINDOW_UNAVAILABLE: 'The delivery window is no longer available.',
      STOCK_INELIGIBLE: 'Stock failed eligibility checks. Do not dispatch.',
      RESERVATION_SHORTAGE: 'Required stock is not fully allocated.',
      RETURN_STOCK_REQUIRED: 'Collected stock must be returned.',
      CAPACITY_RECONCILIATION_REQUIRED: 'Delivery capacity requires reconciliation.',
      RESERVATION_RECONCILIATION_REQUIRED: 'Stock reservation requires reconciliation.'
    } as Record<string, string>
  )[r] ?? r;

export function FulfilmentCentre({
  store,
  identity,
  forms,
  initialTab,
  initialRecord,
  orderId
}: {
  store: string;
  identity: string;
  forms: string[];
  initialTab?: string;
  initialRecord?: string;
  orderId?: string;
}) {
  const cache = useQueryClient();
  const [tab, setTab] = useState<Tab>(() => tabs.find((t) => t === initialTab) ?? 'Overview');
  const [search, setSearch] = useState('');
  const [visibleLimit, setVisibleLimit] = useState(24);
  const [selected, setSelected] = useState<string | null>(initialRecord ?? null);
  const [linkedOrder, setLinkedOrder] = useState(orderId);
  const [picker, setPicker] = useState('');
  const [pending, setPending] = useState<Pending | null>(null);
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState('');
  const [notice, setNotice] = useState('');
  const [slot, setSlot] = useState('');
  const [agreed, setAgreed] = useState(false);
  const [delayReason, setDelayReason] = useState('Delivery window missed');
  const query = useQuery({
    queryKey: ['operations', identity, store, 'fulfilment-centre', linkedOrder],
    queryFn: async ({ signal }) => {
      const tasks = (await operationsRequest(
        operationUrl(base, store, {
          limit: '100',
          ...(linkedOrder ? { order_id: linkedOrder } : {})
        }),
        {
          signal
        }
      )) as Task[];
      const result: Item[] = [];
      for (let i = 0; i < tasks.length; i += 6) {
        const batch = await Promise.all(
          tasks.slice(i, i + 6).map(async (task) => {
            try {
              const [work, shortages] = await Promise.all([
                operationsRequest(operationUrl(base + '/{task_id}', store, { task_id: task.id }), {
                  signal
                }) as Promise<Work>,
                operationsRequest(
                  operationUrl(base + '/{task_id}/short-picks', store, { task_id: task.id }),
                  { signal }
                ) as Promise<Shortage[]>
              ]);
              return { task, work, shortages };
            } catch (e) {
              if (signal.aborted) throw e;
              return { task, shortages: [], error: (e as Error).message };
            }
          })
        );
        result.push(...batch);
      }
      return result;
    },
    refetchInterval: 30000,
    retry: false
  });
  const staff = useQuery({
    queryKey: ['operations', identity, store, 'fulfilment-pickers'],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(staffOptions, store, { kind: 'pickers', limit: '100' }), {
        signal
      }),
    retry: false
  });
  const items = query.data ?? [];
  const staffRows = rows(staff.data);
  const pickerName = (id: string | null) =>
    id
      ? String(
          staffRows.find((r) => r.id === id)?.label ??
            staffRows.find((r) => r.id === id)?.name ??
            'Assigned employee · ' + ref(id)
        )
      : 'Unassigned';
  const waiting = items.filter((i) => i.task.state === 'QUEUED' && !attention(i));
  const inProgress = items.filter((i) => active(i) && !attention(i) && i.task.state !== 'QUEUED');
  const exceptions = items.filter(attention);
  const finished = items.filter((i) => completed(i) && !attention(i));
  const current = items.find((i) => i.task.id === selected);
  const recovery = useQuery({
    queryKey: ['operations', identity, store, 'fulfilment-recovery', selected],
    enabled: !!selected && !!current?.work?.safety_blocked,
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(base + '/{task_id}/recovery', store, { task_id: selected! }), {
        signal
      }) as Promise<{
        reasons: string[];
        current_slot: { starts_at: string; ends_at: string } | null;
        available_slots: { starts_at: string; ends_at: string }[];
        can_reschedule: boolean;
        can_revalidate: boolean;
        can_cancel: boolean;
      }>,
    retry: false
  });
  const list = (
    tab === 'Exceptions'
      ? exceptions
      : tab === 'Completed'
        ? finished
        : tab === 'Orders'
          ? items.filter(active)
          : items
  ).filter((i) =>
    [
      i.task.id,
      i.task.order_id,
      i.work?.order_reference,
      pickerName(i.task.picker_id),
      status(i),
      ...(i.work?.lines ?? []).map((l) => l.name)
    ]
      .join(' ')
      .toLowerCase()
      .includes(search.trim().toLowerCase())
  );
  const visibleTasks =
    tab === 'Overview' && !search
      ? [...exceptions, ...waiting, ...inProgress, ...finished].filter(
          (v, i, a) => a.findIndex((x) => x.task.id === v.task.id) === i
        )
      : list;
  const presentation = useRecordView(
    visibleTasks.map((item) => ({
      item,
      order_reference: orderRef(item),
      picker: pickerName(item.task.picker_id),
      status: status(item),
      ordered_units: item.work
        ? sum(item.work.lines, 'ordered') - sum(item.work.lines, 'cancelled')
        : null,
      picked_units: item.work ? sum(item.work.lines, 'picked') : null,
      unresolved_units: issues(item).reduce((total, issue) => total + issue.still_unallocated, 0)
    })),
    ['order_reference', 'picker', 'status', 'ordered_units', 'picked_units', 'unresolved_units'],
    true
  );
  const pickerPresentation = useRecordView(
    staffRows.map((person) => ({
      person,
      name: pickerName(String(person.id)),
      active_assignments: items.filter((i) => i.task.picker_id === String(person.id) && active(i))
        .length
    })),
    ['name', 'active_assignments'],
    true
  );
  function open(id: string) {
    setSelected(id);
    setSlot('');
    setAgreed(false);
    setDelayReason('Delivery window missed');
    setPicker('');
    setProblem('');
    setNotice('');
  }
  function review(
    title: string,
    description: string,
    path: string,
    params: Record<string, string>,
    body: Record<string, unknown>
  ) {
    setProblem('');
    setNotice('');
    setPending({ title, description, path, params, body, key: crypto.randomUUID() });
  }
  async function submit() {
    if (!pending || busy) return;
    setBusy(true);
    setProblem('');
    try {
      await operationsRequest(operationUrl(pending.path, store, pending.params), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': pending.key },
        body: JSON.stringify(pending.body)
      });
      setPending(null);
      setNotice('Operation completed. The order has been refreshed.');
      await cache.invalidateQueries({
        queryKey: ['operations', identity, store, 'fulfilment-centre']
      });
      void cache.invalidateQueries({ queryKey: ['overview'] });
      void cache.invalidateQueries({
        queryKey: ['operations', identity, store, 'fulfilment-recovery']
      });
    } catch (e) {
      if (e instanceof GatewayError && e.status < 500) {
        setPending(null);
        setProblem(e.message + '. Refresh and review the latest order state.');
        void query.refetch();
      } else
        setProblem(
          'The result is uncertain. Retry the same request to avoid duplicate operations.'
        );
    } finally {
      setBusy(false);
    }
  }
  const cards = [
    ['Waiting for Picker', waiting.length, 'Orders'],
    ['In progress', inProgress.length, 'Orders'],
    ['Needs attention', exceptions.length, 'Exceptions'],
    ['Completed', finished.length, 'Completed']
  ] as const;
  return (
    <section className='space-y-5 min-w-0'>
      {linkedOrder && (
        <div className='rounded-xl border bg-card p-3 flex items-center justify-between gap-2 text-sm'>
          <span>Showing the selected order.</span>
          <Button
            variant='outline'
            size='sm'
            onClick={() => {
              setSelected(null);
              setLinkedOrder(undefined);
            }}
          >
            Show all picking work
          </Button>
        </div>
      )}
      <div className='rounded-2xl border bg-card p-5 flex flex-wrap items-center justify-between gap-4'>
        <div>
          <p className='text-xs font-semibold uppercase tracking-widest text-muted-foreground'>
            Store operations
          </p>
          <h2 className='text-2xl font-bold'>Fulfilment Control Centre</h2>
          <p className='text-sm text-muted-foreground'>
            Assign orders, track progress and resolve picking issues.
          </p>
        </div>
        <Button variant='outline' onClick={() => query.refetch()} disabled={query.isFetching}>
          {query.isFetching ? 'Refreshing...' : 'Refresh'}
        </Button>
      </div>
      <div className='grid grid-cols-2 gap-3 xl:grid-cols-4'>
        {cards.map(([label, n, destination], index) => (
          <button
            type='button'
            key={label}
            onClick={() => {
              setTab(destination);
              setSearch('');
            }}
            className='rounded-xl border bg-card p-4 text-left hover:bg-muted/40 focus-visible:outline-2'
          >
            <div
              className={
                'text-3xl font-bold ' +
                (index === 2 ? 'text-chart-4' : index === 3 ? 'text-chart-3' : '')
              }
            >
              {query.isPending ? '...' : n}
            </div>
            <p className='mt-2 text-sm font-medium'>{label}</p>
          </button>
        ))}
      </div>
      <nav aria-label='Fulfilment sections' className='flex flex-wrap gap-2 border-b pb-3'>
        {tabs.map((t) => (
          <Button
            key={t}
            variant={tab === t ? 'default' : 'ghost'}
            aria-pressed={tab === t}
            onClick={() => {
              setTab(t);
              setSearch('');
            }}
          >
            {t}
            {t === 'Exceptions' && exceptions.length > 0 ? ' (' + exceptions.length + ')' : ''}
          </Button>
        ))}
      </nav>
      {query.isError && (
        <p role='alert' className='rounded-lg border border-destructive p-3 text-destructive'>
          {query.error.message}
        </p>
      )}
      {staff.isError && (
        <p className='text-sm text-muted-foreground'>
          Picker directory unavailable. Assignment requires an eligible employee.
        </p>
      )}
      <p className='text-xs text-muted-foreground'>
        Showing {items.length} tasks from the selected store (queue, up to 100). Counts and
        workloads refer to this loaded set.
      </p>
      {tab === 'Pickers' ? (
        <div className='grid gap-3'>
          <RecordViewControls controls={pickerPresentation} paginated={false} />
          <div
            className={
              pickerPresentation.cardMode
                ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
                : 'grid gap-2'
            }
          >
            {pickerPresentation.records.map(({ person }) => {
              const id = String(person.id);
              const assigned = items.filter((i) => i.task.picker_id === id && active(i));
              return (
                <div key={id} className='min-w-0 rounded-xl border bg-card p-3 space-y-2'>
                  <h3 className='font-semibold'>{pickerName(id)}</h3>
                  <p className='text-sm text-muted-foreground'>
                    {assigned.length} active assignments in loaded queue
                  </p>
                  {assigned.map((i) => (
                    <Button
                      className='h-auto min-h-9 w-full flex-wrap justify-between whitespace-normal break-all text-left'
                      variant='outline'
                      key={i.task.id}
                      onClick={() => open(i.task.id)}
                    >
                      Order {orderRef(i)} <span>{status(i)}</span>
                    </Button>
                  ))}
                </div>
              );
            })}
            {!pickerPresentation.records.length && (
              <p className='text-muted-foreground'>
                {staffRows.length
                  ? 'No matching Pickers.'
                  : 'No eligible Pickers returned by the directory.'}
              </p>
            )}
          </div>
        </div>
      ) : (
        <>
          <Input
            aria-label='Search orders'
            placeholder='Search order reference, product or Picker name...'
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
          <RecordViewControls controls={presentation} paginated={false} />
          <div
            className={
              presentation.cardMode
                ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
                : 'grid gap-2'
            }
          >
            {presentation.records.slice(0, visibleLimit).map(({ item }) => (
              <article
                key={item.task.id}
                className='min-w-0 rounded-xl border bg-card p-3 space-y-2'
              >
                <div className='flex flex-wrap items-center justify-between gap-2'>
                  <div>
                    <h3 className='break-words font-semibold text-sm'>Order {orderRef(item)}</h3>
                    <p className='text-xs text-muted-foreground'>
                      {pickerName(item.task.picker_id)}
                    </p>
                  </div>
                  <Pill item={item} />
                </div>
                <Progress item={item} />
                {issues(item).length > 0 && (
                  <p className='rounded-lg bg-muted p-3 text-sm text-foreground'>
                    {issues(item)
                      .map(
                        (s) =>
                          (s.product_name ?? 'Product') +
                          ' · ' +
                          s.still_unallocated +
                          ' unresolved'
                      )
                      .join('; ')}
                  </p>
                )}
                {item.error && <p className='text-sm text-destructive'>{item.error}</p>}
                <div className='flex justify-end'>
                  <Button
                    variant={
                      attention(item) || item.task.state === 'QUEUED' ? 'default' : 'outline'
                    }
                    onClick={() => open(item.task.id)}
                  >
                    {attention(item)
                      ? 'Review issue'
                      : item.task.state === 'QUEUED'
                        ? 'Assign Picker'
                        : 'View order'}
                  </Button>
                </div>
              </article>
            ))}
          </div>
          <div className='flex flex-wrap items-center gap-2'>
            <RecordPageSize
              size={visibleLimit}
              paginated={false}
              include100
              onChange={setVisibleLimit}
            />
            <span className='text-xs text-muted-foreground'>
              Showing {Math.min(visibleLimit, presentation.records.length)} of{' '}
              {presentation.records.length} matching loaded tasks
            </span>
          </div>
          {!query.isPending && !presentation.records.length && (
            <p className='rounded-xl border border-dashed p-8 text-center text-muted-foreground'>
              No matching orders.
            </p>
          )}
        </>
      )}
      <Dialog
        open={!!selected}
        onOpenChange={(v) => {
          if (!v && !busy && !pending) {
            setSelected(null);
            setProblem('');
            setNotice('');
          }
        }}
      >
        <DialogContent className='max-h-[90vh] overflow-y-auto sm:max-w-2xl'>
          <DialogTitle>{current ? 'Order ' + orderRef(current) : 'Order details'}</DialogTitle>
          <DialogDescription>
            Review the order, assigned employee, products and packing status.
          </DialogDescription>
          {notice && (
            <p role='status' className='rounded-lg bg-accent p-3 text-accent-foreground'>
              {notice}
            </p>
          )}
          {problem && (
            <p
              role='alert'
              className='rounded-lg border border-destructive p-3 text-sm text-destructive'
            >
              {problem}
            </p>
          )}
          {pending ? (
            <div className='rounded-xl border p-4 space-y-3'>
              <h3 className='font-semibold'>{pending.title}</h3>
              <p className='text-sm'>{pending.description}</p>
              <div className='flex justify-end gap-2'>
                <Button
                  variant='outline'
                  disabled={busy || !!problem}
                  onClick={() => setPending(null)}
                >
                  Back
                </Button>
                <Button disabled={busy} onClick={submit}>
                  {busy ? 'Submitting...' : problem ? 'Retry same request' : 'Confirm'}
                </Button>
              </div>
            </div>
          ) : current?.work ? (
            <div className='space-y-4'>
              <div className='flex items-center justify-between gap-2'>
                <span className='text-sm'>{pickerName(current.task.picker_id)}</span>
                <Pill item={current} />
              </div>
              <Progress item={current} />
              {current.work.order_status === 'CONFIRMED' &&
                !current.work?.safety_blocked &&
                forms.includes(base + '/{task_id}/assignment') && (
                  <div className='rounded-xl border p-3 space-y-2'>
                    <h3 className='font-medium'>Assign or change Picker</h3>
                    <LookupField
                      id='fulfilment-picker'
                      field='picker_id'
                      store={store}
                      value={picker}
                      required
                      onChange={setPicker}
                    />
                    <Button
                      disabled={!picker}
                      onClick={() =>
                        review(
                          'Assign Picker',
                          'Assign this order to ' + pickerName(picker) + '.',
                          base + '/{task_id}/assignment',
                          { task_id: current.task.id },
                          { picker_id: picker }
                        )
                      }
                    >
                      Assign
                    </Button>
                  </div>
                )}
              <div className='rounded-xl border divide-y'>
                <h3 className='p-3 font-semibold'>Order checklist</h3>
                {current.work.lines.map((l) => (
                  <div
                    key={l.order_item_id}
                    className='p-3 flex items-center justify-between gap-3'
                  >
                    <div>
                      <p className='font-medium'>{l.name}</p>
                      <p className='text-xs text-muted-foreground'>
                        {l.cancelled ? l.cancelled + ' removed · ' : ''}
                        {l.picked === l.ordered - l.cancelled ? 'Resolved' : 'Still needed'}
                      </p>
                    </div>
                    <span className='tabular-nums text-sm'>
                      {l.picked}/{l.ordered - l.cancelled}
                    </span>
                  </div>
                ))}
              </div>
              {issues(current).map((s) => (
                <div
                  key={s.id}
                  className='rounded-xl border border-chart-4 bg-muted p-4 text-foreground space-y-2'
                >
                  <h3 className='font-semibold'>{s.product_name ?? 'Unavailable product'}</h3>
                  <p className='text-sm'>
                    {s.reason ?? 'Shortage'} · {s.still_unallocated} units unresolved. Packing is
                    blocked until this is resolved.
                  </p>
                  {!current.work?.safety_blocked &&
                    ['CONFIRMED', 'PICKING'].includes(current.work?.order_status ?? '') &&
                    forms.includes(base + '/{task_id}/short-picks/{report_id}/retry') && (
                      <Button
                        variant='outline'
                        onClick={() =>
                          review(
                            'Find replacement stock',
                            'Retry allocating the same product from eligible stock at this store. No substitute product or unsafe batch will be used.',
                            base + '/{task_id}/short-picks/{report_id}/retry',
                            { task_id: current.task.id, report_id: s.id },
                            { expected_revision: current.work!.order_revision }
                          )
                        }
                      >
                        Find replacement stock
                      </Button>
                    )}
                  {forms.includes(base + '/{task_id}/short-picks/{report_id}/cancel') && (
                    <Button
                      variant='destructive'
                      onClick={() =>
                        review(
                          'Remove unavailable quantity',
                          'Remove ' +
                            s.still_unallocated +
                            ' units of ' +
                            (s.product_name ?? 'this product') +
                            '. The backend will adjust COD or request the applicable online refund.',
                          base + '/{task_id}/short-picks/{report_id}/cancel',
                          { task_id: current.task.id, report_id: s.id },
                          { expected_revision: current.work!.order_revision }
                        )
                      }
                    >
                      Remove unavailable product
                    </Button>
                  )}
                </div>
              ))}
              {current.work.safety_blocked && (
                <div className='rounded-xl border border-chart-4 p-4 space-y-3'>
                  <h3 className='font-semibold'>Resolve fulfilment issue</h3>
                  {recovery.isPending && (
                    <p className='text-sm'>Checking stock and delivery availability...</p>
                  )}
                  {recovery.isError && (
                    <p className='text-destructive text-sm'>{recovery.error.message}</p>
                  )}
                  {(recovery.data?.reasons ?? current.work.blocking_reasons ?? []).map((r) => (
                    <p key={r} className='text-sm'>
                      {reasonLabel(r)}
                    </p>
                  ))}
                  {recovery.data?.current_slot && (
                    <p className='text-sm font-medium'>
                      Current delivery: {slotLabel(recovery.data.current_slot)}
                    </p>
                  )}
                  {recovery.data?.can_reschedule &&
                    forms.includes(base + '/{task_id}/reschedule') && (
                      <div className='space-y-2 rounded-lg border p-3'>
                        <h4 className='font-medium'>Reschedule delivery</h4>
                        <label className='text-sm block'>
                          New delivery slot
                          <select
                            className='mt-1 block w-full rounded-md border bg-background p-2'
                            value={slot}
                            onChange={(e) => setSlot(e.target.value)}
                          >
                            <option value=''>Select available slot</option>
                            {recovery.data.available_slots.map((w) => (
                              <option key={w.starts_at} value={w.starts_at}>
                                {slotLabel(w)}
                              </option>
                            ))}
                          </select>
                        </label>
                        <label htmlFor='recovery-reason' className='text-sm block'>
                          Reason
                          <Input
                            id='recovery-reason'
                            value={delayReason}
                            maxLength={240}
                            onChange={(e) => setDelayReason(e.target.value)}
                          />
                        </label>
                        <label className='flex items-start gap-2 text-sm'>
                          <input
                            type='checkbox'
                            checked={agreed}
                            onChange={(e) => setAgreed(e.target.checked)}
                          />
                          Customer has agreed to the new slot.
                        </label>
                        <Button
                          disabled={
                            !slot || !agreed || delayReason.trim().length < 3 || recovery.isFetching
                          }
                          onClick={() =>
                            review(
                              'Reschedule delivery',
                              'Move the existing order to the selected slot without changing its price. The customer receives an in-app notification.',
                              base + '/{task_id}/reschedule',
                              { task_id: current.task.id },
                              {
                                expected_revision: current.work!.order_revision,
                                starts_at: slot,
                                customer_agreed: agreed,
                                reason: delayReason.trim()
                              }
                            )
                          }
                        >
                          Confirm new slot
                        </Button>
                      </div>
                    )}
                  {recovery.data &&
                    !recovery.data.can_reschedule &&
                    recovery.data.reasons.some((r) => r.startsWith('DELIVERY_WINDOW_')) && (
                      <p className='text-sm text-muted-foreground'>
                        No safe replacement slot is currently available. Resolve inventory issues if
                        listed or cancel the order.
                      </p>
                    )}
                  <div className='flex flex-wrap gap-2'>
                    {recovery.data?.can_revalidate &&
                      forms.includes(base + '/{task_id}/revalidate') && (
                        <Button
                          variant='outline'
                          onClick={() =>
                            review(
                              'Revalidate order',
                              'Check stock, reservations and capacity. Only a fully safe order can resume.',
                              base + '/{task_id}/revalidate',
                              { task_id: current.task.id },
                              { expected_revision: current.work!.order_revision }
                            )
                          }
                        >
                          Revalidate order
                        </Button>
                      )}
                    {recovery.data?.can_cancel &&
                      forms.includes(base + '/{task_id}/cancel-delayed') && (
                        <Button
                          variant='destructive'
                          onClick={() =>
                            review(
                              'Cancel delayed order',
                              'Release reserved stock and reconcile payment. If stock has already been picked, a return task is required first.',
                              base + '/{task_id}/cancel-delayed',
                              { task_id: current.task.id },
                              { expected_revision: current.work!.order_revision }
                            )
                          }
                        >
                          Cancel order
                        </Button>
                      )}
                    <Button variant='outline' onClick={() => recovery.refetch()}>
                      Refresh options
                    </Button>
                  </div>
                  <p className='text-xs text-muted-foreground'>
                    Contact the customer through Support before confirming a new slot. Successful
                    rescheduling appears in their app inbox.
                  </p>
                </div>
              )}
              {current.work.order_status === 'CANCEL_REQUESTED' &&
                forms.includes(base + '/{task_id}/cancellation') && (
                  <div className='rounded-xl border p-3 space-y-2'>
                    <h3 className='font-semibold'>
                      {current.work.scans.some((s) => s.in_custody > 0)
                        ? 'Awaiting stock return'
                        : 'Ready for final cancellation'}
                    </h3>
                    <p className='text-sm font-medium'>
                      Responsible:{' '}
                      {current.work.scans.some((s) => s.in_custody > 0)
                        ? pickerName(current.task.picker_id)
                        : 'Manager'}
                    </p>
                    <p className='text-sm'>
                      Units still in Picker custody:{' '}
                      {current.work.scans.reduce((sum, s) => sum + s.in_custody, 0)}
                    </p>
                    <p className='text-sm'>
                      Collected stock must be returned before final cancellation.
                    </p>
                    <Button
                      variant='destructive'
                      disabled={current.work.scans.some((s) => s.in_custody > 0)}
                      onClick={() =>
                        review(
                          'Finalize cancellation',
                          'Cancel this entire order and process the applicable payment adjustment.',
                          base + '/{task_id}/cancellation',
                          { task_id: current.task.id },
                          { expected_revision: current.work!.order_revision }
                        )
                      }
                    >
                      Finalize cancellation
                    </Button>
                  </div>
                )}
              <div className='rounded-xl border p-3 space-y-2'>
                <h3 className='font-semibold'>Shelf allocations</h3>
                {current.work.allocations.map((a, i) => (
                  <p key={i} className='text-sm'>
                    {a.product_name} · {a.remaining} remaining · {a.bin_code} · {a.batch}
                  </p>
                ))}
                {!current.work.allocations.length && (
                  <p className='text-sm text-muted-foreground'>No remaining allocations.</p>
                )}
              </div>
              <div className='rounded-xl border p-3 space-y-2'>
                <h3 className='font-semibold'>Bags and contents</h3>
                {current.work.bags
                  .filter((b) => b.state !== 'VOIDED')
                  .map((b, i) => (
                    <div key={b.id} className='rounded-lg bg-muted/50 p-3'>
                      <p className='font-medium'>
                        Bag {i + 1} · {b.state}
                      </p>
                      <p className='break-all text-xs text-muted-foreground'>{b.label_code}</p>
                      {b.items.map((it) => (
                        <p key={it.pick_scan_id} className='text-sm'>
                          {current.work?.scans.find((s) => s.id === it.pick_scan_id)
                            ?.product_name ?? 'Collected product'}{' '}
                          × {it.quantity}
                        </p>
                      ))}
                    </div>
                  ))}
                {!current.work.bags.some((b) => b.state !== 'VOIDED') && (
                  <p className='text-sm text-muted-foreground'>No active bags.</p>
                )}
              </div>
              <Link
                className='text-sm font-medium underline'
                href={'/dashboard/support?store=' + encodeURIComponent(store)}
              >
                Open customer support workspace
              </Link>
              <details className='text-xs text-muted-foreground'>
                <summary>Technical references</summary>
                <p className='break-all'>Task: {current.task.id}</p>
                <p className='break-all'>Order: {current.task.order_id}</p>
                <p>Revision: {current.work.order_revision}</p>
              </details>
            </div>
          ) : (
            <p>{current?.error ?? 'Details unavailable. Refresh the queue.'}</p>
          )}
        </DialogContent>
      </Dialog>
    </section>
  );
}
