'use client';

import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { operationUrl, operationsRequest, GatewayError } from '@/features/operations/api/service';

const path = '/v1/manager/stores/{store_id}/inventory/damage-reports/{observation_id}/disposal';
type Plan = {
  observation: { quantity: number; reason: string; evidence_id: string };
  product_name: string;
  batch_no: string;
  bin_code: string;
  expected_revision: number;
  blocked_quantity: number;
  request: { id: string; state: string; decision_reason: string | null } | null;
  blocker: string | null;
};

export function DamageDisposalPanel({
  store,
  id,
  identity
}: {
  store: string;
  id: string;
  identity: string;
}) {
  const cache = useQueryClient();
  const url = operationUrl(path, store, { observation_id: id });
  const q = useQuery({
    queryKey: ['operations', identity, store, 'damage-disposal', id],
    queryFn: ({ signal }) => operationsRequest(url, { signal }) as Promise<Plan>,
    refetchInterval: 5000
  });
  const [confirmed, setConfirmed] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [pending, setPending] = useState<{ key: string; revision: number } | null>(null);
  async function submit() {
    if (busy || !q.data || (!pending && (!confirmed || q.data.blocker))) return;
    const command = pending ?? { key: crypto.randomUUID(), revision: q.data.expected_revision };
    setPending(command);
    setBusy(true);
    setNotice('');
    try {
      await operationsRequest(operationUrl(path + '/approve', store, { observation_id: id }), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': command.key },
        body: JSON.stringify({ expected_revision: command.revision, confirmed: true })
      });
      setPending(null);
      setConfirmed(false);
      await q.refetch();
      await cache.invalidateQueries({ queryKey: ['operations'] });
    } catch (e) {
      setNotice(
        e instanceof GatewayError ? e.message : 'Result uncertain. Retry the same request.'
      );
      if (e instanceof GatewayError && e.status < 500 && e.status !== 429) {
        setPending(null);
        setConfirmed(false);
        await q.refetch();
      }
    } finally {
      setBusy(false);
    }
  }
  if (q.isPending)
    return <p className='text-sm text-muted-foreground'>Loading damage and disposal details...</p>;
  if (!q.data)
    return (
      <div role='alert' className='rounded-xl border p-4 text-sm'>
        Unable to load disposal details.{' '}
        <Button variant='outline' onClick={() => void q.refetch()}>
          Retry
        </Button>
      </div>
    );
  const p = q.data;
  const state = p.request?.state;
  return (
    <section className='rounded-xl border bg-card p-4 space-y-4'>
      <div>
        <h3 className='font-semibold'>Damage disposal</h3>
        <p className='text-lg font-semibold mt-2'>{p.product_name}</p>
        <p className='text-sm text-muted-foreground'>
          Batch {p.batch_no} / {p.bin_code}
        </p>
      </div>
      <div className='grid grid-cols-2 gap-3 text-sm'>
        <div className='rounded-lg border p-3'>
          Reported damaged<p className='text-xl font-semibold'>{p.observation.quantity} units</p>
        </div>
        <div className='rounded-lg border p-3'>
          Damaged stock in bin<p className='text-xl font-semibold'>{p.blocked_quantity} units</p>
        </div>
      </div>
      <p className='text-sm whitespace-pre-wrap'>{p.observation.reason}</p>
      <a
        className='text-sm text-primary underline'
        target='_blank'
        rel='noopener noreferrer'
        href={operationUrl('/v1/staff/ingestion/evidence/{evidence_id}', store, {
          evidence_id: p.observation.evidence_id
        })}
      >
        View Receiver photo evidence
      </a>
      {state === 'APPROVED' ? (
        <p className='text-sm font-medium'>Disposal approved. Wastage recorded.</p>
      ) : state === 'PENDING' ? (
        <p className='text-sm font-medium'>
          This is a previously created pending request. A different authorized employee must review
          it under Inventory / Adjustment and disposal requests.
        </p>
      ) : (
        <>
          {state === 'REJECTED' && (
            <p className='text-sm text-muted-foreground'>
              Previous request rejected: {p.request?.decision_reason}. A new request may be approved
              if stock is still eligible.
            </p>
          )}
          {p.blocker ? (
            <p role='alert' className='text-sm text-muted-foreground'>
              {p.blocker}
            </p>
          ) : (
            <>
              <p className='text-sm text-muted-foreground'>
                Reuse the Receiver?s batch, bin, quantity, reason and photo. Stock remains blocked
                until you confirm disposal.
              </p>
              <label className='flex items-start gap-2 text-sm'>
                <input
                  type='checkbox'
                  className='mt-1'
                  checked={confirmed}
                  disabled={busy || !!pending}
                  onChange={(e) => setConfirmed(e.target.checked)}
                />
                I reviewed the evidence and confirm that these damaged units are to be disposed of.
              </label>
              <Button disabled={busy || (!confirmed && !pending)} onClick={() => void submit()}>
                {busy ? 'Submitting...' : pending ? 'Retry same approval' : 'Approve disposal'}
              </Button>
            </>
          )}
        </>
      )}
      {notice && (
        <p role='alert' className='text-sm text-destructive'>
          {notice}
        </p>
      )}
    </section>
  );
}
