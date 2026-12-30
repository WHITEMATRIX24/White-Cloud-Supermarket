'use client';
import { useState } from 'react';
import { StatusBadge } from './status-badge';
import { cn } from '@/lib/utils';
import { Icons } from '@/components/icons';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import {
  operationUrl,
  operationsRequest,
  GatewayError,
  formatValue
} from '@/features/operations/api/service';

const path = '/v1/manager/stores/{store_id}/support-cases/{case_id}/return';
type Line = {
  scan_id: string;
  name: string;
  batch: string;
  quantity: number;
  unit_paise: number;
  disposition?: string;
  disposal_request_id?: string;
  disposal_state?: string;
};
type Plan = {
  state: string;
  revision: number;
  mode: string | null;
  lines: Line[];
  bins: { id: string; code: string }[];
  rider_id: string | null;
  refund_cap_paise: number;
  case_state: string;
};
function DisposalRequest({
  store,
  id,
  line,
  onComplete
}: {
  store: string;
  id: string;
  line: Line;
  onComplete: () => void;
}) {
  const [file, setFile] = useState<File | null>(null),
    [reason, setReason] = useState(''),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState('');
  const [pending, setPending] = useState<{ key: string; file: File; reason: string } | null>(null);
  async function save() {
    if (busy || (!pending && (!file || reason.trim().length < 4))) return;
    const request = pending ?? { key: crypto.randomUUID(), file: file!, reason: reason.trim() };
    setPending(request);
    setBusy(true);
    setNotice('');
    const data = new FormData();
    data.set('file', request.file);
    data.set('reason', request.reason);
    try {
      await operationsRequest(
        operationUrl(path + '/disposal/{scan_id}', store, { case_id: id, scan_id: line.scan_id }),
        { method: 'POST', headers: { 'Idempotency-Key': request.key }, body: data }
      );
      setPending(null);
      setFile(null);
      setReason('');
      onComplete();
    } catch (e) {
      setNotice(
        e instanceof GatewayError ? e.message : 'Result uncertain. Retry the same request.'
      );
      if (e instanceof GatewayError && e.status < 500 && e.status !== 429) setPending(null);
    } finally {
      setBusy(false);
    }
  }
  if (line.disposal_state === 'APPROVED')
    return <p className='text-sm'>Disposal approved and stock movement recorded.</p>;
  if (line.disposal_request_id && line.disposal_state !== 'REJECTED')
    return (
      <p className='text-sm'>
        Disposal: {formatValue('state', line.disposal_state)}. A different authorized Manager must
        review it under Inventory / Adjustment and disposal requests.
      </p>
    );
  return (
    <div className='space-y-2 rounded-lg border p-3'>
      <p className='text-sm font-medium'>
        Disposal evidence / {line.name} / {line.quantity} units
      </p>
      <Input
        type='file'
        accept='image/jpeg,image/png'
        disabled={busy || !!pending}
        aria-label='Photo of returned units'
        onChange={(e) => {
          const f = e.target.files?.[0];
          setFile(
            f && f.size <= 8 * 1024 * 1024 && ['image/jpeg', 'image/png'].includes(f.type)
              ? f
              : null
          );
        }}
      />
      <fieldset disabled={busy || !!pending} className='flex flex-wrap gap-2'>
        <legend className='mb-2 text-sm'>Condition of returned item</legend>
        {['Damaged', 'Expired', 'Seal broken', 'Contaminated', 'Other unsafe condition'].map(value => (
          <Button key={value} type='button' size='sm' aria-pressed={reason === value}
            variant={reason === value ? 'default' : 'outline'} onClick={() => setReason(value)}>
            {value}
          </Button>
        ))}
      </fieldset>
      <Button
        disabled={busy || (!pending && (!file || reason.trim().length < 4))}
        onClick={() => void save()}
      >
        {busy
          ? 'Submitting...'
          : pending
            ? 'Retry same request'
            : 'Request independent disposal approval'}
      </Button>
      {notice && (
        <p role='alert' className='text-sm text-destructive'>
          {notice}
        </p>
      )}
    </div>
  );
}

export function CustomerReturnPanel({
  superAdmin,
  store,
  id,
  identity
}: {
  store: string;
  id: string;
  identity: string;
  superAdmin: boolean;
}) {
  const cache = useQueryClient();
  const q = useQuery({
    queryKey: ['operations', identity, store, 'customer-return', id],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(path, store, { case_id: id }), { signal }) as Promise<Plan>,
    refetchInterval: 5000,
    retry: false
  });
  const [counts, setCounts] = useState<Record<string, string>>({}),
    [mode, setMode] = useState('PICKUP'),
    [rider, setRider] = useState(''),
    [dispositions, setDispositions] = useState<Record<string, string>>({}),
    [intact, setIntact] = useState(false),
    [exception, setException] = useState(''),
    [confirmed, setConfirmed] = useState(false),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState('');
  const [pending, setPending] = useState<{ body: string; key: string } | null>(null);
  const p = q.data;
  const riders = useQuery({
    queryKey: ['operations', identity, store, 'return-riders'],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl('/v1/manager/stores/{store_id}/staff-options/{kind}', store, {
          kind: 'riders',
          limit: '100'
        }),
        { signal }
      ) as Promise<{ id: string; label: string }[]>,
    enabled: p?.state === 'NOT_STARTED',
    retry: false
  });
  const riderId = rider || p?.rider_id || '';
  const selected =
    p?.lines
      .filter((l) => Number(counts[l.scan_id]) > 0)
      .map((l) => ({ scan_id: l.scan_id, quantity: Number(counts[l.scan_id]) })) ?? [];
  const valid = p?.lines.every(
    (l) =>
      !counts[l.scan_id] ||
      (/^\d+$/.test(counts[l.scan_id]) && Number(counts[l.scan_id]) <= l.quantity)
  );
  const value =
    p?.lines.reduce((sum, l) => sum + (Number(counts[l.scan_id]) || 0) * l.unit_paise, 0) ?? 0;
  const frozen = busy || !!pending;
  async function save(action: string) {
    if (!p || busy || !confirmed || (!pending && !canSubmit)) return;
    const request = pending ?? {
      key: crypto.randomUUID(),
      body: JSON.stringify({
        action,
        expected_revision: p.revision,
        confirmed: true,
        reason: action === 'review' ? 'Return inspection completed'
          : action === 'cancel' ? 'Uncollected return cancelled'
          : mode === 'NO_COLLECTION' ? exception
          : mode === 'PICKUP' ? 'Return pickup approved' : 'Return drop-off approved',
        ...(action === 'approve'
          ? { mode, lines: selected, ...(mode === 'PICKUP' ? { rider_id: riderId } : {}) }
          : action === 'review'
            ? {
                dispositions: Object.fromEntries(
                  p.lines.map((l) => [l.scan_id, dispositions[l.scan_id] ?? 'KEEP_BLOCKED'])
                ),
                intact_packaging: intact
              }
            : {})
      })
    };
    setPending(request);
    setBusy(true);
    setNotice('');
    try {
      await operationsRequest(operationUrl(path, store, { case_id: id }), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': request.key },
        body: request.body
      });
      setPending(null);
      setConfirmed(false);
      setException('');
      setNotice('Return updated.');
      await q.refetch();
      void cache.invalidateQueries({ queryKey: ['operations'] });
    } catch (e) {
      setNotice(
        e instanceof GatewayError ? e.message : 'Result uncertain. Retry the same request.'
      );
      if (e instanceof GatewayError && e.status < 500 && e.status !== 429) setPending(null);
    } finally {
      setBusy(false);
    }
  }
  if (!p)
    return (
      <section className='border rounded-xl p-4'>
        {q.isError ? (
          <p>
            {q.error.message}{' '}
            <Button variant='outline' onClick={() => q.refetch()}>
              Retry
            </Button>
          </p>
        ) : (
          <p>Loading return information...</p>
        )}
      </section>
    );
  const active = ['OPEN', 'UNDER_REVIEW', 'WAITING_CUSTOMER'].includes(p.case_state);
  const action =
    p.state === 'NOT_STARTED'
      ? 'approve'
      : p.state === 'APPROVED'
        ? 'cancel'
        : p.state === 'RECEIVED'
          ? 'review'
          : null;
  const labels: Record<string, string> = {
    approve: 'Approve return',
    cancel: 'Cancel uncollected return',
    review: 'Complete inspection'
  };
  const instructions: Record<string, string> = {
    approve:
      'Confirm customer agreement, eligibility and exact batch quantities. Select an eligible rider. A return pickup task will appear on the Rider App.',
    cancel:
      'Cancel only if the customer withdraws the return and the products have not been collected or handed over.',
    review:
      'Review each returned line. Food and unsafe products cannot be released; disposal requires the existing independent inventory disposal process.'
  };
  const canSubmit =
    active &&
    !!action &&
    confirmed &&
    (action !== 'approve' || mode !== 'NO_COLLECTION' || (superAdmin && !!exception)) &&
    (action === 'approve'
      ? !!valid && selected.length > 0 && (mode !== 'PICKUP' || !!riderId)
      : true);
  return (
    <section className='rounded-xl border p-4 space-y-3 bg-card'>
      <div className='flex items-center justify-between gap-2'>
        <h3 className='font-semibold'>Post-delivery return</h3>
        <StatusBadge value={p.state} />
      </div>
      {p.mode !== 'NO_COLLECTION' &&
        ['NOT_STARTED', 'APPROVED', 'COLLECTED', 'RECEIVED', 'REVIEWED'].includes(p.state) && (
          <div className='grid grid-cols-2 gap-2 sm:grid-cols-4' aria-label='Return workflow'>
            {['APPROVED', 'COLLECTED', 'RECEIVED', 'REVIEWED']
              .filter((step) => p.mode !== 'DROPOFF' || step !== 'COLLECTED')
              .map((step, i) => {
                const order = ['NOT_STARTED', 'APPROVED', 'COLLECTED', 'RECEIVED', 'REVIEWED'];
                const current = p.state === step,
                  complete = order.indexOf(p.state) > order.indexOf(step);
                return (
                  <div
                    key={step}
                    className={cn(
                      'min-w-0 rounded-lg border p-2',
                      current && 'border-primary bg-primary/5'
                    )}
                  >
                    <div className='flex items-center gap-2'>
                      <span
                        className={cn(
                          'grid size-6 shrink-0 place-items-center rounded-full text-xs',
                          complete || current
                            ? 'bg-primary text-primary-foreground'
                            : 'bg-muted text-muted-foreground'
                        )}
                      >
                        {complete ? <Icons.check className='size-3.5' /> : i + 1}
                      </span>
                      <span className='text-xs font-medium'>
                        {
                          (
                            {
                              APPROVED: 'Approved',
                              COLLECTED: 'Collected',
                              RECEIVED: 'Received',
                              REVIEWED: 'Inspected'
                            } as Record<string, string>
                          )[step]
                        }
                      </span>
                    </div>
                    <p className='mt-1 text-xs text-muted-foreground'>
                      {current ? 'Current stage' : complete ? 'Completed' : 'Pending'}
                    </p>
                  </div>
                );
              })}
          </div>
        )}
      {p.state !== 'NOT_STARTED' && (
        <div className='grid gap-2 sm:grid-cols-3'>
          <div className='rounded-lg border p-3'>
            <p className='text-xs text-muted-foreground'>Return lines</p>
            <p className='text-xl font-semibold'>{p.lines.length}</p>
          </div>
          <div className='rounded-lg border p-3'>
            <p className='text-xs text-muted-foreground'>Units</p>
            <p className='text-xl font-semibold'>
              {p.lines.reduce((sum, l) => sum + l.quantity, 0)}
            </p>
          </div>
          <div className='rounded-lg border p-3'>
            <p className='text-xs text-muted-foreground'>Refund limit</p>
            <p className='text-xl font-semibold'>
              {formatValue('amount_paise', p.refund_cap_paise)}
            </p>
          </div>
        </div>
      )}
      {p.state === 'NOT_STARTED' ? (
        <>
          <p className='text-sm text-muted-foreground'>
            Choose only the products and batches the customer is returning.
          </p>
          <label className='grid gap-1 text-sm'>
            Collection method
            <select
              disabled={frozen}
              className='rounded-md border p-2 bg-background'
              value={mode}
              onChange={(e) => {
                setMode(e.target.value);
                setConfirmed(false);
              }}
            >
              <option value='PICKUP'>Rider pickup</option>
              <option value='DROPOFF'>Customer drop-off</option>
              {superAdmin && <option value='NO_COLLECTION'>Refund without pickup</option>}
            </select>
          </label>
          {mode === 'PICKUP' && (
            <label className='grid gap-1 text-sm'>
              Assign rider
              <select
                className='rounded-md border p-2 bg-background'
                disabled={frozen}
                value={riderId}
                onChange={(e) => {
                  setRider(e.target.value);
                  setConfirmed(false);
                }}
              >
                <option value=''>Choose rider</option>
                {p.rider_id && !riders.data?.some((r) => r.id === p.rider_id) && (
                  <option value={p.rider_id}>Original rider</option>
                )}
                {riders.data?.map((r) => (
                  <option key={r.id} value={r.id}>
                    {r.label}
                  </option>
                ))}
              </select>
            </label>
          )}
          {mode === 'NO_COLLECTION' && (
            <fieldset disabled={frozen} className='flex flex-wrap gap-2'>
              <legend className='mb-2 text-sm'>No inventory will be received. Select the exception.</legend>
              {['Collection unsafe', 'Collection unnecessary'].map(value => (
                <Button key={value} type='button' aria-pressed={exception === value}
                  variant={exception === value ? 'default' : 'outline'}
                  onClick={() => { setException(value); setConfirmed(false); }}>
                  {value}
                </Button>
              ))}
            </fieldset>
          )}
          {p.lines.map((l) => (
            <div className='flex gap-3 items-center border rounded-lg p-3' key={l.scan_id}>
              <div className='flex-1'>
                <strong>{l.name}</strong>
                <p className='text-xs text-muted-foreground'>
                  Batch {l.batch} / up to {l.quantity} / {formatValue('amount_paise', l.unit_paise)}
                  /unit
                </p>
              </div>
              <Input
                aria-label={'Return quantity ' + l.name + ' ' + l.batch}
                className='w-24'
                type='number'
                min={0}
                max={l.quantity}
                step={1}
                disabled={frozen}
                value={counts[l.scan_id] ?? ''}
                placeholder='0'
                onChange={(e) => {
                  setCounts((v) => ({ ...v, [l.scan_id]: e.target.value }));
                  setConfirmed(false);
                }}
              />
            </div>
          ))}
          <p className='font-semibold'>
            Maximum merchandise refund: {formatValue('amount_paise', value)}
          </p>
        </>
      ) : (
        <>
          <p className='text-sm'>Collection: {formatValue('mode', p.mode)}</p>
          {p.lines.map((l) => (
            <div className='border rounded-lg p-2 flex justify-between gap-3' key={l.scan_id}>
              <span>
                {l.name} <small className='text-muted-foreground'>Batch {l.batch}</small>
              </span>
              <strong>{l.quantity} units</strong>
              {l.disposition && <StatusBadge field='disposition' value={l.disposition} />}
            </div>
          ))}
          <p className='font-semibold'>
            Maximum merchandise refund: {formatValue('amount_paise', p.refund_cap_paise)}
          </p>
        </>
      )}
      {p.state === 'REVIEWED' && (
        <p className='text-sm'>
          Return reviewed. Use Review refund in the conversation to approve an eligible amount.
          Disposal-required units stay blocked until an inventory disposal is approved and executed.
        </p>
      )}
      {p.state === 'REVIEWED' &&
        p.lines
          .filter((l) => l.disposition === 'DISPOSAL_REQUIRED')
          .map((l) => (
            <DisposalRequest
              key={l.scan_id}
              store={store}
              id={id}
              line={l}
              onComplete={() => {
                void q.refetch();
                void cache.invalidateQueries({ queryKey: ['operations'] });
              }}
            />
          ))}
      {p.state === 'APPROVED' && (
        <div className='rounded-lg border p-3 text-sm'>
          <strong>
            {p.mode === 'PICKUP' ? 'Waiting for assigned rider' : 'Waiting for customer drop-off'}
          </strong>
          <p>
            {p.mode === 'PICKUP'
              ? 'The rider must open Return pickups in the Staff App and confirm collection.'
              : 'The Receiver must open Customer returns and confirm physical receipt.'}
          </p>
        </div>
      )}
      {p.state === 'COLLECTED' && (
        <div className='rounded-lg border p-3 text-sm'>
          <strong>Waiting for Receiver</strong>
          <p>The Receiver must open Customer returns in the Staff App and confirm receipt.</p>
        </div>
      )}
      {action && active && (
        <>
          <p className='text-sm text-muted-foreground'>{instructions[action]}</p>
          {action === 'review' && (
            <div className='space-y-2'>
              {p.lines.map((l) => (
                <label key={l.scan_id} className='grid gap-1 text-sm'>
                  {l.name} / {l.batch}
                  <select
                    className='rounded-md border p-2 bg-background'
                    disabled={frozen}
                    value={dispositions[l.scan_id] ?? 'KEEP_BLOCKED'}
                    onChange={(e) => {
                      setDispositions((v) => ({ ...v, [l.scan_id]: e.target.value }));
                      setConfirmed(false);
                    }}
                  >
                    <option value='KEEP_BLOCKED'>Keep quarantined</option>
                    <option value='SELLABLE'>Restock eligible intact non-food item</option>
                    <option value='DISPOSAL_REQUIRED'>Disposal required (remain blocked)</option>
                  </select>
                </label>
              ))}
              <label className='flex gap-2 text-sm'>
                <input
                  type='checkbox'
                  checked={intact}
                  disabled={frozen}
                  onChange={(e) => {
                    setIntact(e.target.checked);
                    setConfirmed(false);
                  }}
                />
                I verified intact original packaging for all items marked sellable.
              </label>
            </div>
          )}
          <label className='flex gap-2 items-start text-sm'>
            <input
              type='checkbox'
              disabled={frozen}
              checked={confirmed}
              onChange={(e) => setConfirmed(e.target.checked)}
            />
            I confirm the actual customer agreement / physical action for this step.
          </label>
          <div className='flex gap-2 flex-wrap'>
            <Button disabled={busy || (!pending && !canSubmit)} onClick={() => void save(action)}>
              {busy ? 'Saving...' : pending ? 'Retry same request' : labels[action]}
            </Button>
          </div>
        </>
      )}
      {notice && (
        <p role='status' className='text-sm'>
          {notice}
        </p>
      )}
    </section>
  );
}
